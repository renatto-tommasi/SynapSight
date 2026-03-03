import 'dart:math';

/// A 1€ Filter (One Euro Filter) implementation for adaptive low-pass smoothing.
/// It effectively removes jitter at low speeds (like looking at a button)
/// while maintaining responsiveness at high speeds (like looking across the screen).
class OneEuroFilter {
  final double minCutoff;
  final double beta;
  final double dCutoff;

  // Internal state
  double? _xPrev;
  double? _dxPrev;
  double? _tPrev;

  OneEuroFilter({
    this.minCutoff = 1.0, // Minimum cutoff frequency
    this.beta = 0.05,     // Cutoff slope (speed coefficient)
    this.dCutoff = 1.0,   // Cutoff frequency for derivative
  });

  /// Applies the filter to a noisy signal `x` at time `t` (in seconds or ms).
  double filter(double x, double t) {
    if (_tPrev == null || _xPrev == null || _dxPrev == null) {
      _xPrev = x;
      _dxPrev = 0.0;
      _tPrev = t;
      return x;
    }

    // Time difference
    double te = t - _tPrev!;
    if (te <= 0.0) te = 0.0001; // Avoid division by zero

    // Filter derivative (velocity)
    double alphaD = _alpha(te, dCutoff);
    double dx = (x - _xPrev!) / te;
    double dxFiltered = _lowpass(dx, _dxPrev!, alphaD);

    // Filter signal (position)
    double cutoff = minCutoff + beta * dxFiltered.abs();
    double alpha = _alpha(te, cutoff);
    double xFiltered = _lowpass(x, _xPrev!, alpha);

    // Save previous state
    _xPrev = xFiltered;
    _dxPrev = dxFiltered;
    _tPrev = t;

    return xFiltered;
  }

  double _alpha(double t, double cutoff) {
    double tau = 1.0 / (2.0 * pi * cutoff);
    return 1.0 / (1.0 + tau / t);
  }

  double _lowpass(double x, double xPrev, double alpha) {
    return xPrev + alpha * (x - xPrev);
  }
}

/// A wrapper to easily apply the 1 Euro filter to an (X, Y) 2D point like an Offset.
class PointOneEuroFilter {
  final OneEuroFilter _filterX;
  final OneEuroFilter _filterY;

  PointOneEuroFilter({double minCutoff = 1.0, double beta = 0.05})
      : _filterX = OneEuroFilter(minCutoff: minCutoff, beta: beta),
        _filterY = OneEuroFilter(minCutoff: minCutoff, beta: beta);

  List<double> filter(double x, double y, double t) {
    return [_filterX.filter(x, t), _filterY.filter(y, t)];
  }
}
