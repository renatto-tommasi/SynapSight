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
    double distAB = sqrt(pow(b.x - a.x, 2) + pow(b.y - a.y, 2) + pow(b.z - a.z, 2));
    double distAP = sqrt(pow(p.x - a.x, 2) + pow(p.y - a.y, 2) + pow(p.z - a.z, 2));
    if (distAB == 0) return 0.5;
    return distAP / distAB;
  }
}
