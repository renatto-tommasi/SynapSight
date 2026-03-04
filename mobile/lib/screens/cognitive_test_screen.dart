import 'dart:io';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'face_landmark_screen.dart'; // For FaceMeshPoint
import '../utils/gaze_feature_extractor.dart';
import '../utils/ridge_regressor.dart';
import '../utils/one_euro_filter.dart';
import '../widgets/symbol_digit_task.dart';
import 'calibration_screen.dart';

class CognitiveTestScreen extends StatefulWidget {
  final int patientId;
  final List<CameraDescription> cameras;

  const CognitiveTestScreen({Key? key, required this.patientId, required this.cameras}) : super(key: key);

  @override
  _CognitiveTestScreenState createState() => _CognitiveTestScreenState();
}

class _CognitiveTestScreenState extends State<CognitiveTestScreen> {
  CameraController? _controller;
  bool _isProcessing = false;
  bool _isCalibrated = false;
  bool _isTestDone = false;
  
  // Method Channel for native MediaPipe integration
  static const platform = MethodChannel('com.synapsight.mediapipe/face_mesh');

  // Gaze Tracking State
  final RidgeRegressor _regressor = RidgeRegressor(alpha: 0.1);
  final PointOneEuroFilter _cursorFilter = PointOneEuroFilter(minCutoff: 0.1, beta: 5.0);
  
  // Real-time inference output
  Offset? _smoothedGazeCursor;

  // Clinical Metrics Aggregation
  final List<double> _earHistory = [];
  final List<double> _pitchHistory = [];
  final List<double> _yawHistory = [];

  @override
  void initState() {
    super.initState();
    _initializeCameraAndCalibrate();
  }

  Future<void> _initializeCameraAndCalibrate() async {
    if (widget.cameras.isEmpty) return;

    final camera = widget.cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => widget.cameras.first,
    );

    _controller = CameraController(
      camera,
      ResolutionPreset.low,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    await _controller!.initialize();
    if (!mounted) return;

    // Immediately push calibration before the test starts
    _startCalibration();
  }

  Future<void> _startCalibration() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CalibrationScreen(controller: _controller!),
        fullscreenDialog: true,
      ),
    );

    if (result != null && result is Map) {
      final features = result['features'] as List<List<double>>;
      final targets = result['targets'] as List<Offset>;
      
      if (features.isNotEmpty) {
        _regressor.train(features, targets);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Calibration Complete. Starting Test!')),
        );
        setState(() {
          _isCalibrated = true;
        });

        // Restart hidden background camera stream for continuous passive gaze inference
        if (!_controller!.value.isStreamingImages) {
          _controller!.startImageStream(_processCameraImage);
        }
      } else {
        // Did not calibrate properly
        Navigator.pop(context);
      }
    } else {
      // User cancelled calibration
      Navigator.pop(context);
    }
  }

  void _processCameraImage(CameraImage image) async {
    if (_isProcessing || !_isCalibrated || _isTestDone) return;
    if (Platform.isIOS) return;

    _isProcessing = true;

    try {
      final bytes = image.planes[0].bytes;
      final rotation = _controller!.description.sensorOrientation % 360;

      final result = await platform.invokeMethod('detectFaceMesh', {
        'bytes': bytes,
        'width': image.width,
        'height': image.height,
        'rotation': rotation,
      });

      if (result != null && result is List) {
        final List<FaceMeshPoint> parsedPoints = result.map((p) {
          final map = Map<String, dynamic>.from(p);
          return FaceMeshPoint(
            index: map['index'] as int,
            x: (map['x'] as num).toDouble(),
            y: (map['y'] as num).toDouble(),
            z: (map['z'] as num).toDouble(),
          );
        }).toList();

        final features = GazeFeatureExtractor.extractFeatures(parsedPoints);
        final cognitiveFeatures = GazeFeatureExtractor.extractCognitiveFeatures(parsedPoints);

        if (mounted) {
          setState(() {
            // Predict and Smooth the on-screen gaze target
            if (features != null && _regressor.isTrained) {
               final rawPrediction = _regressor.predict(features);
               final nowTimeMs = DateTime.now().millisecondsSinceEpoch / 1000.0;
               final smoothed = _cursorFilter.filter(rawPrediction.dx, rawPrediction.dy, nowTimeMs);
               _smoothedGazeCursor = Offset(smoothed[0], smoothed[1]);
            }

            // Collect Clinical Data over the duration of the test
            if (cognitiveFeatures != null) {
               _earHistory.add(cognitiveFeatures['ear']!);
               _pitchHistory.add(cognitiveFeatures['pitch']!);
               _yawHistory.add(cognitiveFeatures['yaw']!);
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Background Medpipe error: \$e');
    } finally {
      if (mounted) _isProcessing = false;
    }
  }

  // Calculate standard deviation to measure tremor/jitter
  double _calculateStdDev(List<double> values) {
    if (values.isEmpty) return 0.0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance = values.map((x) => pow(x - mean, 2)).reduce((a, b) => a + b) / values.length;
    return sqrt(variance);
  }

  void _handleTestComplete(SdstResult testResult) async {
    setState(() {
      _isTestDone = true;
      _smoothedGazeCursor = null; // Hide cursor
    });
    await _controller?.stopImageStream();

    // 1. Calculate Aggregate Clinical Features
    final avgEar = _earHistory.isNotEmpty ? _earHistory.reduce((a, b) => a + b) / _earHistory.length : 0.0;
    final pitchTremor = _calculateStdDev(_pitchHistory);
    final yawTremor = _calculateStdDev(_yawHistory);
    final compositeTremor = sqrt(pow(pitchTremor, 2) + pow(yawTremor, 2));

    // 2. We will implement the POST to backend here in the next step
    // using widget.patientId, testResult, avgEar, compositeTremor...

    try {
      final headers = await AuthService.getAuthHeaders();
      headers['Content-Type'] = 'application/json';

      final body = json.encode({
        'accuracy': testResult.accuracy,
        'avgResponseMs': testResult.avgResponseMs,
        'correctCount': testResult.correctCount,
        'totalAttempted': testResult.totalAttempted,
        'avgEar': avgEar,
        'compositeTremor': compositeTremor,
        'pitchTremor': pitchTremor,
        'yawTremor': yawTremor,
      });

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/clinician/patient/${widget.patientId}/cognitive-test'),
        headers: headers,
        body: body,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Test results saved successfully!')));
           Navigator.pop(context, true); // Return true to refresh patient details
        }
      } else {
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save. Status code: ${response.statusCode}')));
        }
      }
    } catch (e) {
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving results: $e')));
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isCalibrated) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Fully Native Test UI (No Camera feed background)
          SymbolDigitTask(onComplete: _handleTestComplete),

          // 2. Real-time invisible tracked gaze cursor hovering over the UI
          if (_smoothedGazeCursor != null && !_isTestDone)
             Positioned(
               left: _smoothedGazeCursor!.dx - 15,
               top: _smoothedGazeCursor!.dy - 15,
               child: IgnorePointer( // Don't block button clicks underneath!
                 child: Container(
                   width: 30, height: 30,
                   decoration: BoxDecoration(
                     color: Colors.greenAccent.withAlpha(150),
                     shape: BoxShape.circle,
                     boxShadow: [BoxShadow(color: Colors.green, blurRadius: 10)]
                   ),
                 ),
               ),
             ),

          // Utility exit button
          Positioned(
            top: 40,
            left: 16,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}
