import 'dart:ui';
import 'package:ml_linalg/linalg.dart';

class RidgeRegressor {
  Matrix? _weightsX;
  Matrix? _weightsY;
  
  final double alpha; // L2 Regularization parameter

  RidgeRegressor({this.alpha = 0.5});

  bool get isTrained => _weightsX != null && _weightsY != null;

  void train(List<List<double>> features, List<Offset> targets) {
    if (features.isEmpty || features.length != targets.length) return;

    // Feature Matrix X (N rows x M features)
    // Add a bias term (1.0) to every feature vector
    final xB = features.map((f) => [1.0, ...f]).toList();
    final xMat = Matrix.fromList(xB);

    // Target Matrices Y (N rows x 1)
    final yTargetX = Matrix.fromList(targets.map((t) => [t.dx]).toList());
    final yTargetY = Matrix.fromList(targets.map((t) => [t.dy]).toList());

    // Ridge Regression Formula: w = (X^T * X + alpha * I)^-1 * X^T * y
    final xTranspose = xMat.transpose();
    final xTx = xTranspose * xMat;
    
    // Add L2 Penalty (alpha * I)
    // We ignore the first element of the identity matrix to avoid penalizing the bias term
    final numFeatures = xB.first.length;
    final identity = Matrix.identity(numFeatures);
    final penalty = identity * alpha;
    
    // Quick manual override to not penalize bias
    final penalizedMat = _addMatrices(xTx, penalty, penalizeBias: false);
    
    final xTxInv = penalizedMat.inverse();
    final xTxInv_xT = xTxInv * xTranspose;

    _weightsX = xTxInv_xT * yTargetX;
    _weightsY = xTxInv_xT * yTargetY;
  }

  Offset predict(List<double> feature) {
    if (!isTrained) return Offset.zero;

    final xMat = Matrix.column([1.0, ...feature]);
    
    // Prediction: y = w^T * x
    final predX = (_weightsX!.transpose() * xMat).getColumn(0).first;
    final predY = (_weightsY!.transpose() * xMat).getColumn(0).first;

    return Offset(predX, predY);
  }

  Matrix _addMatrices(Matrix a, Matrix b, {bool penalizeBias = false}) {
    List<List<double>> res = [];
    for (int r = 0; r < a.rowsNum; r++) {
      List<double> row = [];
      for (int c = 0; c < a.columnsNum; c++) {
        double valA = a[r][c];
        double valB = b[r][c];
        if (!penalizeBias && r == 0 && c == 0) {
          row.add(valA); // Don't add penalty to bias term
        } else {
          row.add(valA + valB);
        }
      }
      res.add(row);
    }
    return Matrix.fromList(res);
  }
}
