import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

class SdstResult {
  final int correctCount;
  final int totalAttempted;
  final int accuracy;
  final int avgResponseMs;
  final List<Map<String, dynamic>> trials;

  SdstResult({
    required this.correctCount,
    required this.totalAttempted,
    required this.accuracy,
    required this.avgResponseMs,
    required this.trials,
  });
}

class SymbolDigitTask extends StatefulWidget {
  final Function(SdstResult) onComplete;

  const SymbolDigitTask({Key? key, required this.onComplete}) : super(key: key);

  @override
  _SymbolDigitTaskState createState() => _SymbolDigitTaskState();
}

class _SymbolDigitTaskState extends State<SymbolDigitTask> {
  static const int taskDurationMs = 45000;
  static const List<Map<String, dynamic>> symbolMap = [
    {'symbol': '\u2605', 'digit': 1}, // ★
    {'symbol': '\u25CF', 'digit': 2}, // ●
    {'symbol': '\u25B2', 'digit': 3}, // ▲
    {'symbol': '\u25A0', 'digit': 4}, // ■
    {'symbol': '\u25C6', 'digit': 5}, // ◆
    {'symbol': '\u2665', 'digit': 6}, // ♥
    {'symbol': '\u271A', 'digit': 7}, // ✚
    {'symbol': '\u263D', 'digit': 8}, // ☽
    {'symbol': '\u2B1F', 'digit': 9}, // ⬟
  ];

  String _taskPhase = 'countdown'; // countdown | running | done
  int _countdown = 3;
  late Map<String, dynamic> _currentSymbol;
  String? _feedback; // null | 'correct' | 'incorrect'
  int _timeLeft = taskDurationMs;

  int _trialNum = 1;
  final List<Map<String, dynamic>> _responseLog = [];
  int? _trialStartMs;
  int? _taskStartMs;
  Timer? _countdownTimer;
  Timer? _taskTimer;
  Timer? _feedbackTimer;

  @override
  void initState() {
    super.initState();
    _currentSymbol = _pickRandomSymbol();
    _startInitialCountdown();
  }

  Map<String, dynamic> _pickRandomSymbol() {
    final random = Random();
    return symbolMap[random.nextInt(symbolMap.length)];
  }

  void _startInitialCountdown() {
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _countdown--;
        if (_countdown <= 0) {
          _countdownTimer?.cancel();
          final now = DateTime.now().millisecondsSinceEpoch;
          _taskStartMs = now;
          _trialStartMs = now;
          _taskPhase = 'running';
          _startTaskTimer();
        }
      });
    });
  }

  void _startTaskTimer() {
    _taskTimer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      if (!mounted) return;
      final elapsed = DateTime.now().millisecondsSinceEpoch - _taskStartMs!;
      final remaining = max(0, taskDurationMs - elapsed);
      
      setState(() {
        _timeLeft = remaining;
        if (remaining <= 0) {
          _taskTimer?.cancel();
          _taskPhase = 'done';
        }
      });
    });
  }

  void _handleDigitPress(int digit) {
    if (_taskPhase != 'running') return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final responseTimeMs = now - _trialStartMs!;
    final correct = digit == _currentSymbol['digit'];

    final trialData = {
      'trialNum': _trialNum,
      'symbol': _currentSymbol['symbol'],
      'correctDigit': _currentSymbol['digit'],
      'userDigit': digit,
      'correct': correct,
      'responseTimeMs': responseTimeMs,
    };

    _responseLog.add(trialData);

    setState(() {
      _feedback = correct ? 'correct' : 'incorrect';
    });

    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _feedback = null);
    });

    setState(() {
      _trialNum++;
      _trialStartMs = DateTime.now().millisecondsSinceEpoch;
      _currentSymbol = _pickRandomSymbol();
    });
  }

  void _handleComplete() {
    final correctTrials = _responseLog.where((t) => t['correct'] == true).toList();
    final correctCount = correctTrials.length;
    final totalAttempted = _responseLog.length;
    final accuracy = totalAttempted > 0 ? ((correctCount / totalAttempted) * 100).round() : 0;
    
    final sumResponseMs = correctTrials.fold<int>(0, (sum, t) => sum + (t['responseTimeMs'] as int));
    final avgResponseMs = correctTrials.isNotEmpty ? (sumResponseMs / correctTrials.length).round() : 0;

    widget.onComplete(SdstResult(
      correctCount: correctCount,
      totalAttempted: totalAttempted,
      accuracy: accuracy,
      avgResponseMs: avgResponseMs,
      trials: _responseLog,
    ));
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _taskTimer?.cancel();
    _feedbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_taskPhase == 'done') {
      final correctTrials = _responseLog.where((t) => t['correct'] == true).toList();
      final correctCount = correctTrials.length;
      final totalAttempted = _responseLog.length;
      final accuracy = totalAttempted > 0 ? ((correctCount / totalAttempted) * 100).round() : 0;
      final sumResponseMs = correctTrials.fold<int>(0, (sum, t) => sum + (t['responseTimeMs'] as int));
      final avgResponseMs = correctTrials.isNotEmpty ? (sumResponseMs / correctTrials.length).round() : 0;

      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Symbol-Digit Task Complete', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 16),
            Text('$correctCount correct out of $totalAttempted attempted ($accuracy%)', style: const TextStyle(fontSize: 18, color: Colors.white70)),
            Text('Avg response time: ${avgResponseMs}ms', style: const TextStyle(fontSize: 18, color: Colors.white70)),
            const SizedBox(height: 32),
            ElevatedButton(
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16)),
              onPressed: _handleComplete,
              child: const Text('Proceed', style: TextStyle(fontSize: 18)),
            )
          ],
        ),
      );
    }

    if (_taskPhase == 'countdown') {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$_countdown', style: const TextStyle(fontSize: 80, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 16),
            const Text('Match each symbol to its digit using the keypad', style: TextStyle(fontSize: 18, color: Colors.white70)),
          ],
        ),
      );
    }

    // Running Phase
    final timeLeftSec = (_timeLeft / 1000).ceil();
    final progress = 1.0 - (_timeLeft / taskDurationMs);
    final correctCount = _responseLog.where((t) => t['correct'] == true).length;

    return SafeArea(
      child: Column(
        children: [
          // Reference Bar
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.grey[900],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: symbolMap.map((pair) {
                return Column(
                  children: [
                    Text(pair['symbol'], style: const TextStyle(fontSize: 32, color: Colors.white)),
                    const SizedBox(height: 8),
                    Text(pair['digit'].toString(), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                  ],
                );
              }).toList(),
            ),
          ),
          
          // Timer Bar
          LinearProgressIndicator(value: 1.0 - progress, minHeight: 8, backgroundColor: Colors.grey[800], color: Colors.blueAccent),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text('${timeLeftSec}s', style: const TextStyle(fontSize: 18, color: Colors.white54)),
          ),

          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Current Symbol
                  Container(
                    width: 150, height: 150,
                    decoration: BoxDecoration(
                      color: _feedback == 'correct' ? Colors.green.withValues(alpha: 0.3) : _feedback == 'incorrect' ? Colors.red.withValues(alpha: 0.3) : Colors.transparent,
                      border: Border.all(color: Colors.white24, width: 2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Center(
                      child: Text(_currentSymbol['symbol'], style: const TextStyle(fontSize: 80, color: Colors.white)),
                    ),
                  ),
                  const SizedBox(height: 40),

                  // Keypad
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 1.5,
                      physics: const NeverScrollableScrollPhysics(),
                      children: List.generate(9, (index) {
                        final digit = index + 1;
                        return ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.grey[850],
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => _handleDigitPress(digit),
                          child: Text(digit.toString(), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // HUD
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Correct: $correctCount', style: const TextStyle(fontSize: 16, color: Colors.white70)),
                const Text('SDST', style: TextStyle(fontSize: 16, color: Colors.white54, fontWeight: FontWeight.bold)),
              ],
            ),
          )
        ],
      ),
    );
  }
}
