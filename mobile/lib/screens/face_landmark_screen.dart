import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/gaze_feature_extractor.dart';
import '../utils/ridge_regressor.dart';
import '../utils/one_euro_filter.dart';
import 'calibration_screen.dart';

class FaceMeshPoint {
  final int index;
  final double x;
  final double y;
  final double z;

  FaceMeshPoint({required this.index, required this.x, required this.y, required this.z});
}

class FaceLandmarkScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const FaceLandmarkScreen({super.key, required this.cameras});

  @override
  State<FaceLandmarkScreen> createState() => _FaceLandmarkScreenState();
}

class _FaceLandmarkScreenState extends State<FaceLandmarkScreen> {
  static const platform = MethodChannel('com.synapsight.mediapipe/face_mesh');

  CameraController? _controller;
  bool _isProcessing = false;
  
  List<FaceMeshPoint>? _detectedPoints;
  Set<int> _selectedIndices = {};
  Size? _imageSize;
  int _rotation = 0;

  // Gaze Tracking State
  final RidgeRegressor _regressor = RidgeRegressor(alpha: 0.1); // high regularization for small sample
  final PointOneEuroFilter _cursorFilter = PointOneEuroFilter(minCutoff: 0.1, beta: 5.0); // aggressive low-pass
  
  // Real-time inference results
  Offset? _smoothedGazeCursor;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    if (widget.cameras.isEmpty) return;
    
    final camera = widget.cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => widget.cameras.first,
    );

    _controller = CameraController(
      camera,
      ResolutionPreset.low, // Lower resolution for faster frame extraction to native
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21, // Force NV21 for Android MediaPipe
    );

    try {
      await _controller?.initialize();
      if (!mounted) return;

      _controller?.startImageStream(_processCameraImage);
      setState(() {});
    } catch (e) {
      debugPrint('Camera initialization error: $e');
    }
  }

  Future<void> _startCalibration() async {
    // Stop local camera stream before jumping to calibration
    if (_controller != null && _controller!.value.isStreamingImages) {
      await _controller!.stopImageStream();
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CalibrationScreen(controller: _controller!)),
    );

    if (result != null && result is Map) {
      final features = result['features'] as List<List<double>>;
      final targets = result['targets'] as List<Offset>;
      
      if (features.isNotEmpty) {
        _regressor.train(features, targets);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gaze Tracking Calibrated!'))
        );
      }
    }

    // Restart the camera feed for inference tracking
    if (_controller != null && !_controller!.value.isStreamingImages) {
       _controller!.startImageStream(_processCameraImage);
    }
  }

  void _processCameraImage(CameraImage image) async {
    if (_isProcessing) return;
    if (Platform.isIOS) return; // Currently only Android implemented in MainActivity

    _isProcessing = true;

    try {
      _rotation = _controller!.description.sensorOrientation;
      int rotationCompensation = (_rotation) % 360;

      // Extract raw NV21 bytes
      final bytes = image.planes[0].bytes;
      
      final result = await platform.invokeMethod('detectFaceMesh', {
        'bytes': bytes,
        'width': image.width,
        'height': image.height,
        'rotation': rotationCompensation,
      });

      if (result != null && result is List) {
        final parsedPoints = result.map((p) {
          final map = Map<String, dynamic>.from(p);
          return FaceMeshPoint(
            index: map['index'] as int,
            x: (map['x'] as num).toDouble(),
            y: (map['y'] as num).toDouble(),
            z: (map['z'] as num).toDouble(),
          );
        }).toList();

        if (mounted) {
          setState(() {
            _detectedPoints = parsedPoints;
            // The image size is swapped if rotated 90 or 270 degrees
            bool swapAxes = (rotationCompensation == 90 || rotationCompensation == 270);
            _imageSize = swapAxes 
              ? Size(image.height.toDouble(), image.width.toDouble())
              : Size(image.width.toDouble(), image.height.toDouble());

            // Perform Gaze Inference if calibrated
            if (_regressor.isTrained) {
               final features = GazeFeatureExtractor.extractFeatures(parsedPoints);
               if (features != null) {
                  // 1. Predict Raw Screen Coordinates
                  final rawPrediction = _regressor.predict(features);

                  // 2. Smooth via 1 Euro Filter
                  final nowTimeMs = DateTime.now().millisecondsSinceEpoch / 1000.0;
                  final smoothed = _cursorFilter.filter(rawPrediction.dx, rawPrediction.dy, nowTimeMs);
                  
                  _smoothedGazeCursor = Offset(smoothed[0], smoothed[1]);
               }
            }
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _detectedPoints = null;
            _smoothedGazeCursor = null;
          });
        }
      }
    } catch (e) {
      debugPrint('Face detection error: $e');
    } finally {
      if (mounted) {
        _isProcessing = false;
      }
    }
  }

  void _handleTap(TapUpDetails details, BoxConstraints constraints) {
    if (_detectedPoints == null || _detectedPoints!.isEmpty || _imageSize == null) return;

    final localPosition = details.localPosition;
    bool isFrontCamera = _controller?.description.lensDirection == CameraLensDirection.front;

    double minDistance = double.infinity;
    FaceMeshPoint? closestPoint;

    for (final point in _detectedPoints!) {
      double x = _translateX(point.x, constraints.maxWidth, _imageSize!, isFrontCamera);
      double y = _translateY(point.y, constraints.maxHeight, _imageSize!);

      double distance = sqrt(pow(x - localPosition.dx, 2) + pow(y - localPosition.dy, 2));

      if (distance < minDistance) {
        minDistance = distance;
        closestPoint = point;
      }
    }

    if (minDistance < 40 && closestPoint != null) {
      setState(() {
        if (_selectedIndices.contains(closestPoint!.index)) {
          _selectedIndices.remove(closestPoint!.index);
        } else {
          _selectedIndices.add(closestPoint!.index);
        }
      });
    }
  }

  double _translateX(double normalizedX, double canvasWidth, Size imageSize, bool isFrontCamera) {
    // In MediaPipe, x and y are already normalized between 0.0 and 1.0!
    double translatedX = normalizedX * canvasWidth;
    
    if (isFrontCamera) {
      translatedX = canvasWidth - translatedX;
    }
    return translatedX;
  }

  double _translateY(double normalizedY, double canvasHeight, Size imageSize) {
    return normalizedY * canvasHeight;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isFrontCamera = _controller?.description.lensDirection == CameraLensDirection.front;

    return Scaffold(
      appBar: AppBar(title: const Text('Face Mesh Detector')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final cameraValue = _controller!.value;
          final aspectRatio = cameraValue.aspectRatio;

          return GestureDetector(
            onTapUp: (details) => _handleTap(details, constraints),
            child: SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: AspectRatio(
                aspectRatio: aspectRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CameraPreview(_controller!),
                    if (_imageSize != null && _detectedPoints != null && _detectedPoints!.isNotEmpty)
                      CustomPaint(
                        painter: NativeFacePainter(
                          points: _detectedPoints!,
                          selectedIndices: _selectedIndices,
                          imageSize: _imageSize!,
                          isFrontCamera: isFrontCamera,
                        ),
                      ),

                    if (_smoothedGazeCursor != null)
                      Positioned(
                        left: _smoothedGazeCursor!.dx - 15,
                        top: _smoothedGazeCursor!.dy - 15,
                        child: Container(
                          width: 30, height: 30,
                          decoration: BoxDecoration(
                            color: Colors.greenAccent.withOpacity(0.8),
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: Colors.green, blurRadius: 10)]
                          ),
                        ),
                      ),

                    // Tools / Header
                    Positioned(
                      top: 40,
                      left: 16,
                      right: 16,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.white, size: 30),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          ElevatedButton.icon(
                            onPressed: _startCalibration,
                            icon: const Icon(Icons.tune),
                            label: const Text("Calibrate Gaze"),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blueAccent,
                              foregroundColor: Colors.white,
                            ),
                          )
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class NativeFacePainter extends CustomPainter {
  final List<FaceMeshPoint> points;
  final Set<int> selectedIndices;
  final Size imageSize;
  final bool isFrontCamera;

  NativeFacePainter({
    required this.points,
    required this.selectedIndices,
    required this.imageSize,
    required this.isFrontCamera,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintObj = Paint()
      ..style = PaintingStyle.fill
      ..strokeWidth = 1.0
      ..color = Colors.white.withOpacity(0.5);

    final selectedPaint = Paint()
      ..style = PaintingStyle.fill
      ..strokeWidth = 3.0
      ..color = Colors.red;

    for (final point in points) {
      double x = point.x * size.width;
      double y = point.y * size.height;

      if (isFrontCamera) {
        x = size.width - x;
      }

      if (selectedIndices.contains(point.index)) {
        canvas.drawCircle(Offset(x, y), 6.0, selectedPaint);
      } else {
        canvas.drawCircle(Offset(x, y), 1.5, paintObj);
      }
    }
  }

  @override
  bool shouldRepaint(NativeFacePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.selectedIndices != selectedIndices;
  }
}
