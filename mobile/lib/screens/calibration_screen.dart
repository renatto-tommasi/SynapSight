import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import '../utils/gaze_feature_extractor.dart';
import 'face_landmark_screen.dart'; // For native painter and MethodChannel

class CalibrationScreen extends StatefulWidget {
  final CameraController controller;

  const CalibrationScreen({Key? key, required this.controller}) : super(key: key);

  @override
  _CalibrationScreenState createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  bool _isProcessing = false;

  // MethodChannel for native Mediapipe FaceLandmarker
  static const platform = MethodChannel('com.synapsight.mediapipe/face_mesh');

  // Calibration State
  final List<Offset> _targetPoints = [];
  int _currentTargetIndex = 0;
  
  // Collected Data (X: Features, Y: Target Screen Offsets)
  final List<List<double>> _collectedFeatures = [];
  final List<Offset> _collectedTargets = [];
  
  // Current ephemeral features being looked at
  List<double>? _currentFeatures;

  @override
  void initState() {
    super.initState();
    _startCalibrationStream();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_targetPoints.isEmpty) {
      _generateTargetPoints();
    }
  }

  void _generateTargetPoints() {
    final size = MediaQuery.of(context).size;
    final w = size.width;
    final h = size.height;

    // 9-point calibration grid (with 10% padding from edges)
    final padX = w * 0.1;
    final padY = h * 0.1;

    _targetPoints.addAll([
      Offset(padX, padY),                 // Top-Left
      Offset(w / 2, padY),                // Top-Center
      Offset(w - padX, padY),             // Top-Right
      Offset(padX, h / 2),                // Middle-Left
      Offset(w / 2, h / 2),               // Middle-Center
      Offset(w - padX, h / 2),            // Middle-Right
      Offset(padX, h - padY),             // Bottom-Left
      Offset(w / 2, h - padY),            // Bottom-Center
      Offset(w - padX, h - padY),         // Bottom-Right
    ]);
  }

  void _startCalibrationStream() {
    if (widget.controller.value.isStreamingImages) {
      widget.controller.stopImageStream().then((_) {
         widget.controller.startImageStream(_processCameraImage);
      });
    } else {
       widget.controller.startImageStream(_processCameraImage);
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final bytes = image.planes[0].bytes;

      final result = await platform.invokeMethod('detectFaceMesh', {
        'bytes': bytes,
        'width': image.width,
        'height': image.height,
        'rotation': widget.controller.description.sensorOrientation,
      });

      if (result != null && result is List) {
        final List<FaceMeshPoint> parsedPoints = result.map((p) {
          final map = Map<String, dynamic>.from(p);
          return FaceMeshPoint(
            index: map['index'] as int,
            x: map['x'] as double,
            y: map['y'] as double,
            z: map['z'] as double,
          );
        }).toList();

        final features = GazeFeatureExtractor.extractFeatures(parsedPoints);
        if (mounted) {
          setState(() {
            _currentFeatures = features;
          });
        }
      }
    } catch (e) {
      debugPrint("Native MediaPipe Error: \$e");
    } finally {
      if (mounted) {
        _isProcessing = false;
      }
    }
  }

  void _onTargetTapped() {
    if (_currentFeatures == null) return; // No face detected yet

    // Store 5 identical frames of the user staring at this dot for the regressor
    // Note: In a real app we might average frames over 500ms, but for demo simplicity we just mult
    for (int i=0; i<5; i++) {
        _collectedFeatures.add(_currentFeatures!);
        _collectedTargets.add(_targetPoints[_currentTargetIndex]);
    }

    setState(() {
      _currentTargetIndex++;
    });

    if (_currentTargetIndex >= _targetPoints.length) {
      _finishCalibration();
    }
  }

  void _finishCalibration() {
    widget.controller.stopImageStream();
    
    // Pass the collected data back to the previous screen for the Regression model to train on
    Navigator.pop(context, {
      'features': _collectedFeatures,
      'targets': _collectedTargets,
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isFinished = _currentTargetIndex >= _targetPoints.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Give feedback if face/eyes lost
          if (_currentFeatures == null && !isFinished)
             Center(child: Text("Waiting for face...", style: TextStyle(color: Colors.white54, fontSize: 18))),

          // The Target Dot
          if (!isFinished && _currentFeatures != null)
            Positioned(
              left: _targetPoints[_currentTargetIndex].dx - 30, // center the 60px widget
              top: _targetPoints[_currentTargetIndex].dy - 30,
              child: GestureDetector(
                onTap: _onTargetTapped,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.8),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Colors.red.withOpacity(0.5), blurRadius: 20, spreadRadius: 5)
                    ]
                  ),
                  child: const Center(
                    child: Text("Look &\nTap", textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
             
          // Instructions
          if (!isFinished)
            const Positioned(
              top: 50,
              left: 0, right: 0,
              child: Text(
                "Stare at the red dot while tapping it.\nKeep your head somewhat still.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
        ],
      ),
    );
  }
}
