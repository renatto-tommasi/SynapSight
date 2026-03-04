import 'dart:math';
import '../screens/face_landmark_screen.dart'; // To get FaceMeshPoint

class GazeFeatureExtractor {
  // Gaze Metrics
  // Right Iris
  static const int rightIrisCenter = 468;
  static const int rightEyeInner = 133;
  static const int rightEyeOuter = 33;
  static const int rightEyeTop = 159;
  static const int rightEyeBottom = 145;

  // Left Iris
  static const int leftIrisCenter = 473;
  static const int leftEyeInner = 362;
  static const int leftEyeOuter = 263;
  static const int leftEyeTop = 386;
  static const int leftEyeBottom = 374;

  // Head Pose Anchors
  static const int noseTip = 1;
  static const int chin = 152;
  static const int leftCheek = 234;
  static const int rightCheek = 454;

  static List<double>? extractFeatures(List<FaceMeshPoint> points) {
    if (points.length < 478) return null;

    // Build a map for quick lookup
    final map = <int, FaceMeshPoint>{};
    for (final p in points) {
      map[p.index] = p;
    }

    // Ensure all required points exist
    final requiredPoints = [
      rightIrisCenter, rightEyeInner, rightEyeOuter, rightEyeTop, rightEyeBottom,
      leftIrisCenter, leftEyeInner, leftEyeOuter, leftEyeTop, leftEyeBottom,
      noseTip, chin, leftCheek, rightCheek
    ];
    for (var r in requiredPoints) {
      if (!map.containsKey(r)) return null;
    }

    // 1. Right Eye Gaze (Normalized 0.0 to 1.0)
    double gxRight = _calculateRatio(
      map[rightEyeInner]!, map[rightEyeOuter]!, map[rightIrisCenter]!
    );
    double gyRight = _calculateRatio(
      map[rightEyeTop]!, map[rightEyeBottom]!, map[rightIrisCenter]!
    );

    // 2. Left Eye Gaze 
    double gxLeft = _calculateRatio(
      map[leftEyeOuter]!, map[leftEyeInner]!, map[leftIrisCenter]! // Note swapped inner/outer for left eye symmetry relative to screen
    );
    double gyLeft = _calculateRatio(
      map[leftEyeTop]!, map[leftEyeBottom]!, map[leftIrisCenter]!
    );


    // 3. Head Pose Pseudo-Angles (Using vector ratios from the Nose Tip)
    // Pitch: vertical angle of head
    double noseToChinY = map[chin]!.y - map[noseTip]!.y;
    double faceHeight = map[chin]!.y - map[10]!.y; // 10 is top of forehead
    double pitch = (noseToChinY / faceHeight) - 0.5; // Roughly centered around 0

    // Yaw: horizontal turning
    double noseToLeftCheekX = map[leftCheek]!.x - map[noseTip]!.x;
    double noseToRightCheekX = map[noseTip]!.x - map[rightCheek]!.x;
    double faceWidth = map[leftCheek]!.x - map[rightCheek]!.x;
    double yaw = (noseToLeftCheekX - noseToRightCheekX) / faceWidth;

    // Roll: tilt of the head
    double eyeDeltaY = map[leftEyeOuter]!.y - map[rightEyeOuter]!.y;
    double eyeDeltaX = map[leftEyeOuter]!.x - map[rightEyeOuter]!.x;
    double roll = atan2(eyeDeltaY, eyeDeltaX);

    return [
      gxLeft, gyLeft, 
      gxRight, gyRight, 
      pitch, yaw, roll
    ];
  }

  // Calculate the 1D ratio of P projected onto the line AB
  static double _calculateRatio(FaceMeshPoint a, FaceMeshPoint b, FaceMeshPoint p) {
    double distAB = _dist(a, b);
    double distAP = _dist(a, p);
    if (distAB == 0) return 0.5;
    return distAP / distAB;
  }

  // Calculate 3D euclidean distance
  static double _dist(FaceMeshPoint a, FaceMeshPoint b) {
    return sqrt(pow(b.x - a.x, 2) + pow(b.y - a.y, 2) + pow(b.z - a.z, 2));
  }

  /// Extracts clinical metrics for cognitive decline evaluation.
  /// Returns a Map with EAR (Eye Aspect Ratio for blinks) and raw Pitch/Yaw/Roll.
  static Map<String, double>? extractCognitiveFeatures(List<FaceMeshPoint> points) {
    if (points.length < 478) return null;

    final map = <int, FaceMeshPoint>{};
    for (final p in points) {
      map[p.index] = p;
    }

    // Required points for EAR and head anchors
    final requiredPoints = [
      rightEyeInner, rightEyeOuter, rightEyeTop, rightEyeBottom,
      leftEyeInner, leftEyeOuter, leftEyeTop, leftEyeBottom,
      noseTip, chin, leftCheek, rightCheek
    ];
    for (var r in requiredPoints) {
      if (!map.containsKey(r)) return null;
    }

    // 1. EAR (Eye Aspect Ratio) -> tracks blink rate
    double earRight = _dist(map[rightEyeTop]!, map[rightEyeBottom]!) / _dist(map[rightEyeInner]!, map[rightEyeOuter]!);
    double earLeft = _dist(map[leftEyeTop]!, map[leftEyeBottom]!) / _dist(map[leftEyeInner]!, map[leftEyeOuter]!);
    double avgEar = (earRight + earLeft) / 2.0;

    // 2. Raw Head Posture -> track micro-tremors dynamically over time
    double noseToChinY = map[chin]!.y - map[noseTip]!.y;
    double faceHeight = map[chin]!.y - map[10]!.y; 
    double pitch = (noseToChinY / faceHeight) - 0.5;

    double noseToLeftCheekX = map[leftCheek]!.x - map[noseTip]!.x;
    double noseToRightCheekX = map[noseTip]!.x - map[rightCheek]!.x;
    double faceWidth = map[leftCheek]!.x - map[rightCheek]!.x;
    double yaw = (noseToLeftCheekX - noseToRightCheekX) / faceWidth;

    double eyeDeltaY = map[leftEyeOuter]!.y - map[rightEyeOuter]!.y;
    double eyeDeltaX = map[leftEyeOuter]!.x - map[rightEyeOuter]!.x;
    double roll = atan2(eyeDeltaY, eyeDeltaX);

    return {
      'ear': avgEar,
      'pitch': pitch,
      'yaw': yaw,
      'roll': roll,
    };
  }
}
