import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'models.dart';

class GameScreen extends StatefulWidget {
  final List<Player> players;

  const GameScreen({super.key, required this.players});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  // ─── State ───────────────────────────────────────────────
  late List<Player> _players;
  int _currentPlayerIndex = 0;
  int _roundNumber = 1;

  // ─── Wheel physics ───────────────────────────────────────
  double _wheelAngle = 0.0;
  double _angularVelocity = 0.0;
  bool _isSpinning = false;
  bool _gestureInProgress = false;

  DateTime? _lastPanTime;
  double _lastPanAngle = 0.0;
  double _gestureVelocity = 0.0;

  late Ticker _physicsTicker;
  int _lastTickTime = 0;

  // ─── Animations ──────────────────────────────────────────
  late AnimationController _resultController;
  late AnimationController _bannerController;
  late AnimationController _tickController;
  late AnimationController _glowController;
  late AnimationController _arrowBounceController;

  late Animation<double> _resultSlide;
  late Animation<double> _resultFade;
  late Animation<double> _resultScale;
  late Animation<double> _bannerSlide;
  late Animation<double> _tickPulse;
  late Animation<double> _glowAnim;
  late Animation<double> _arrowBounce;

  // ─── Result ──────────────────────────────────────────────
  WheelSegment? _currentResult;
  ActionItem? _currentAction;
  int _currentDieNumber = 1;
  bool _showingResult = false;

  // ─── Confetti ────────────────────────────────────────────
  final List<_ConfettiParticle> _confetti = [];
  final Random _random = Random();
  late AnimationController _confettiController;

  // ─── Tick marks ──────────────────────────────────────────
  double _lastTickAngle = 0.0;
  // ignore: unused_field
  int _tickCount = 0;

  static const double _friction = 0.965;
  static const double _minVelocity = 0.002;
  static const int _numSegments = 6;

  @override
  void initState() {
    super.initState();
    _players = List.from(widget.players);

    // Result popup animation
    _resultController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _resultSlide = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _resultController, curve: Curves.easeOutCubic),
    );
    _resultFade = CurvedAnimation(
      parent: _resultController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    );
    _resultScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _resultController, curve: Curves.elasticOut),
    );

    // Player banner
    _bannerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _bannerSlide = Tween<double>(begin: -1.0, end: 0.0).animate(
      CurvedAnimation(parent: _bannerController, curve: Curves.elasticOut),
    );

    // Tick pulse
    _tickController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _tickPulse = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _tickController, curve: Curves.elasticInOut),
    );

    // Glow
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _glowAnim = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );

    // Arrow bounce
    _arrowBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _arrowBounce = Tween<double>(begin: 0.0, end: -8.0).animate(
      CurvedAnimation(
          parent: _arrowBounceController, curve: Curves.elasticOut),
    );

    // Confetti
    _confettiController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );

    // Physics ticker
    _physicsTicker = createTicker(_onPhysicsTick);

    _bannerController.forward();
  }

  @override
  void dispose() {
    _resultController.dispose();
    _bannerController.dispose();
    _tickController.dispose();
    _glowController.dispose();
    _arrowBounceController.dispose();
    _confettiController.dispose();
    _physicsTicker.dispose();
    super.dispose();
  }

  // ─── Physics ─────────────────────────────────────────────

  void _onPhysicsTick(Duration elapsed) {
    if (!_isSpinning) return;

    final dt = elapsed.inMilliseconds - _lastTickTime;
    _lastTickTime = elapsed.inMilliseconds;
    if (dt <= 0) return;

    final dtSeconds = dt / 1000.0;
    _wheelAngle += _angularVelocity * dtSeconds * 60;

    // Check for tick (segment boundary crossed)
    final segmentAngle = (2 * pi) / _numSegments;
    final currentTick = (_wheelAngle / segmentAngle).floor();
    if (currentTick != (_lastTickAngle / segmentAngle).floor()) {
      _lastTickAngle = _wheelAngle;
      _tickCount++;
      HapticFeedback.selectionClick();
      if (mounted) {
        _tickController.forward(from: 0).then((_) => _tickController.reverse());
      }
    }

    // Apply friction
    _angularVelocity *= pow(_friction, dtSeconds * 60) as double;

    // Stop condition
    if (_angularVelocity.abs() < _minVelocity) {
      _angularVelocity = 0;
      _isSpinning = false;
      _physicsTicker.stop();
      _showResult();
    }

    if (mounted) setState(() {});
  }

  // ─── Gesture handling ────────────────────────────────────

  void _onPanStart(DragStartDetails details, Offset wheelCenter) {
    if (_isSpinning && _angularVelocity.abs() > 0.5) return;

    _gestureInProgress = true;
    _lastPanTime = DateTime.now();
    _lastPanAngle = _getAngleFromCenter(details.localPosition, wheelCenter);
    _gestureVelocity = 0;

    if (_isSpinning) {
      _physicsTicker.stop();
      _isSpinning = false;
    }
  }

  void _onPanUpdate(DragUpdateDetails details, Offset wheelCenter) {
    if (!_gestureInProgress) return;

    final currentAngle =
        _getAngleFromCenter(details.localPosition, wheelCenter);
    var delta = currentAngle - _lastPanAngle;

    // Handle angle wrapping
    if (delta > pi) delta -= 2 * pi;
    if (delta < -pi) delta += 2 * pi;

    _wheelAngle += delta;

    final now = DateTime.now();
    final dt =
        now.difference(_lastPanTime!).inMilliseconds / 1000.0;
    if (dt > 0) {
      _gestureVelocity = delta / dt;
    }

    _lastPanAngle = currentAngle;
    _lastPanTime = now;

    if (mounted) setState(() {});
  }

  void _onPanEnd(DragEndDetails details, Offset wheelCenter) {
    if (!_gestureInProgress) return;
    _gestureInProgress = false;

    if (_gestureVelocity.abs() > 0.1) {
      _angularVelocity = _gestureVelocity.clamp(-25.0, 25.0);
      _isSpinning = true;
      _lastTickTime = 0;
      _tickCount = 0;
      _physicsTicker.start();
    }
  }

  double _getAngleFromCenter(Offset point, Offset center) {
    final dx = point.dx - center.dx;
    final dy = point.dy - center.dy;
    return atan2(dy, dx);
  }

  // ─── Spin via tap ────────────────────────────────────────

  void _spinWheel() {
    if (_isSpinning) return;
    HapticFeedback.mediumImpact();

    _angularVelocity = (8 + _random.nextDouble() * 12) *
        (_random.nextBool() ? 1 : -1);
    _isSpinning = true;
    _lastTickTime = 0;
    _tickCount = 0;
    _showingResult = false;
    _physicsTicker.start();
  }

  // ─── Result calculation ──────────────────────────────────

  int get _landedSegmentIndex {
    const segmentAngle = (2 * pi) / _numSegments;
    // Pointer is at top (angle = -π/2 from center)
    // Normalize wheel angle to [0, 2π)
    final normalized = ((-_wheelAngle + pi / 2) % (2 * pi) + 2 * pi) % (2 * pi);
    return (normalized / segmentAngle).floor() % _numSegments;
  }

  void _showResult() {
    final segIndex = _landedSegmentIndex;
    final segment = kWheelSegments[segIndex];
    final dieRoll = _random.nextInt(6) + 1;
    final action = segment.actions[dieRoll - 1];

    setState(() {
      _currentResult = segment;
      _currentAction = action;
      _currentDieNumber = dieRoll;
      _showingResult = true;
    });

    // Bounce arrow
    _arrowBounceController.forward(from: 0).then((_) {
      _arrowBounceController.reverse();
    });

    HapticFeedback.heavyImpact();

    // Spawn confetti
    _spawnConfetti(segment.primaryColor);
    _confettiController.forward(from: 0);

    // Show popup
    _resultController.forward(from: 0);
  }

  void _nextTurn() {
    _resultController.reverse().then((_) {
      setState(() {
        _showingResult = false;
        _currentResult = null;
        _currentAction = null;

        // Update player stats
        _players[_currentPlayerIndex].turnsPlayed++;
        _players[_currentPlayerIndex].actionsCompleted++;

        // Next player
        _currentPlayerIndex = (_currentPlayerIndex + 1) % _players.length;
        if (_currentPlayerIndex == 0) _roundNumber++;
      });

      _bannerController.forward(from: 0);
    });
  }

  // ─── Confetti ────────────────────────────────────────────

  void _spawnConfetti(Color baseColor) {
    _confetti.clear();
    for (int i = 0; i < 80; i++) {
      _confetti.add(_ConfettiParticle(
        x: _random.nextDouble(),
        y: -_random.nextDouble() * 0.3,
        vx: (_random.nextDouble() - 0.5) * 0.015,
        vy: _random.nextDouble() * 0.008 + 0.004,
        color: _random.nextInt(3) == 0
            ? baseColor
            : [
                const Color(0xFFFFD700),
                const Color(0xFFFF4136),
                const Color(0xFF00E5FF),
                const Color(0xFFFF69B4),
                Colors.white,
              ][_random.nextInt(5)],
        size: _random.nextDouble() * 8 + 4,
        rotation: _random.nextDouble() * 2 * pi,
        rotationSpeed: (_random.nextDouble() - 0.5) * 0.2,
        shape: _random.nextInt(3),
      ));
    }
  }

  // ─── UI ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final safeTop = MediaQuery.of(context).padding.top;
    final wheelDiameter = min(size.width * 0.88, size.height * 0.5);
    final wheelRadius = wheelDiameter / 2;
    final wheelCenter = Offset(size.width / 2, safeTop + 80 + wheelRadius + 20);

    return Scaffold(
      backgroundColor: const Color(0xFF070712),
      body: Stack(
        children: [
          // Background
          _buildBackground(size),

          // Main content
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                const SizedBox(height: 8),
                _buildPlayerBanner(),
                const SizedBox(height: 12),
                _buildWheelArea(wheelDiameter, wheelRadius, wheelCenter, size),
                const SizedBox(height: 16),
                _buildSpinButton(),
                const SizedBox(height: 12),
                _buildScoreboard(),
              ],
            ),
          ),

          // Result overlay
          if (_showingResult) _buildResultOverlay(size),

          // Confetti
          if (_showingResult)
            AnimatedBuilder(
              animation: _confettiController,
              builder: (context, child) {
                return CustomPaint(
                  size: Size(size.width, size.height),
                  painter: _ConfettiPainter(
                    particles: _confetti,
                    progress: _confettiController.value,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBackground(Size size) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _glowAnim,
        builder: (context, child) {
          return CustomPaint(
            painter: _BackgroundPainter(
              glowIntensity: _glowAnim.value,
              currentSegment: _currentResult,
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _showQuitDialog(),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Icon(Icons.arrow_back_ios_new,
                  color: Colors.white70, size: 16),
            ),
          ),
          const Spacer(),
          Column(
            children: [
              const Text(
                'SPIN & SIN',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                  letterSpacing: 3,
                ),
              ),
              Text(
                'ROUND  $_roundNumber',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.white.withValues(alpha: 0.4),
                  letterSpacing: 3,
                ),
              ),
            ],
          ),
          const Spacer(),
          GestureDetector(
            onTap: _showScoreboardDialog,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Icon(Icons.emoji_events_outlined,
                  color: Color(0xFFFFD700), size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerBanner() {
    final player = _players[_currentPlayerIndex];
    return AnimatedBuilder(
      animation: _bannerSlide,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(
              MediaQuery.of(context).size.width * _bannerSlide.value, 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    player.color.withValues(alpha: 0.15),
                    player.color.withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(40),
                border: Border.all(
                    color: player.color.withValues(alpha: 0.4), width: 1.5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: player.color,
                      boxShadow: [
                        BoxShadow(
                          color: player.color.withValues(alpha: 0.5),
                          blurRadius: 10,
                          spreadRadius: 1,
                        )
                      ],
                    ),
                    child: Center(
                      child: Text(player.emoji,
                          style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.name.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        "IT'S YOUR SPIN! 🎲",
                        style: TextStyle(
                          fontSize: 10,
                          color: player.color,
                          letterSpacing: 1,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildWheelArea(
      double wheelDiameter, double wheelRadius, Offset wheelCenter, Size size) {
    return Expanded(
      child: Center(
        child: SizedBox(
          width: wheelDiameter + 60,
          height: wheelDiameter + 80,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Glow ring under wheel
              AnimatedBuilder(
                animation: _glowAnim,
                builder: (context, child) {
                  return Container(
                    width: wheelDiameter + 20,
                    height: wheelDiameter + 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (_currentResult?.primaryColor ??
                                  const Color(0xFFFFD700))
                              .withValues(alpha: 0.15 * _glowAnim.value),
                          blurRadius: 60,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                  );
                },
              ),

              // The wheel with gesture
              GestureDetector(
                onPanStart: (d) => _onPanStart(
                    d,
                    Offset(wheelDiameter / 2 + 30,
                        wheelDiameter / 2 + 40)),
                onPanUpdate: (d) => _onPanUpdate(
                    d,
                    Offset(wheelDiameter / 2 + 30,
                        wheelDiameter / 2 + 40)),
                onPanEnd: (d) => _onPanEnd(
                    d,
                    Offset(wheelDiameter / 2 + 30,
                        wheelDiameter / 2 + 40)),
                child: AnimatedBuilder(
                  animation: _tickPulse,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _isSpinning ? _tickPulse.value : 1.0,
                      child: CustomPaint(
                        size: Size(wheelDiameter, wheelDiameter),
                        painter: _WheelPainter(
                          angle: _wheelAngle,
                          segments: kWheelSegments,
                          landedIndex:
                              _showingResult ? _landedSegmentIndex : -1,
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Arrow pointer at top
              Positioned(
                top: 0,
                child: AnimatedBuilder(
                  animation: _arrowBounce,
                  builder: (context, child) {
                    return Transform.translate(
                      offset: Offset(0, _arrowBounce.value),
                      child: CustomPaint(
                        size: const Size(30, 45),
                        painter: _ArrowPainter(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpinButton() {
    return GestureDetector(
      onTap: _isSpinning ? null : _spinWheel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding:
            const EdgeInsets.symmetric(horizontal: 40, vertical: 14),
        decoration: BoxDecoration(
          gradient: _isSpinning
              ? LinearGradient(
                  colors: [Colors.grey.shade800, Colors.grey.shade700])
              : const LinearGradient(
                  colors: [Color(0xFFFFD700), Color(0xFFFFA000)]),
          borderRadius: BorderRadius.circular(50),
          boxShadow: _isSpinning
              ? []
              : [
                  BoxShadow(
                    color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                    blurRadius: 20,
                    spreadRadius: 2,
                  )
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isSpinning ? '⏳' : '🎯',
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(width: 10),
            Text(
              _isSpinning ? 'SPINNING...' : 'TAP TO SPIN!',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: _isSpinning ? Colors.white38 : const Color(0xFF1A1000),
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScoreboard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: _players.asMap().entries.map((entry) {
          final i = entry.key;
          final player = entry.value;
          final isCurrent = i == _currentPlayerIndex;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding:
                  EdgeInsets.symmetric(horizontal: isCurrent ? 10 : 6, vertical: 6),
              decoration: BoxDecoration(
                color: isCurrent
                    ? player.color.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isCurrent
                      ? player.color.withValues(alpha: 0.6)
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Text(player.emoji,
                      style: TextStyle(fontSize: isCurrent ? 16 : 12)),
                  if (isCurrent) ...[
                    const SizedBox(width: 4),
                    Text(
                      player.name.split(' ').first,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildResultOverlay(Size size) {
    final result = _currentResult!;
    final action = _currentAction!;
    final player = _players[_currentPlayerIndex];

    return Positioned.fill(
      child: GestureDetector(
        onTap: _nextTurn,
        child: AnimatedBuilder(
          animation: _resultController,
          builder: (context, child) {
            return Stack(
              children: [
                // Backdrop
                Container(
                  color: Colors.black
                      .withValues(alpha: 0.75 * _resultFade.value),
                ),

                // Card
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Transform.translate(
                    offset: Offset(0,
                        size.height * 0.6 * _resultSlide.value),
                    child: ScaleTransition(
                      scale: _resultScale,
                      child: FadeTransition(
                        opacity: _resultFade,
                        child: _ResultCard(
                          player: player,
                          segment: result,
                          action: action,
                          dieNumber: _currentDieNumber,
                          onNext: _nextTurn,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showQuitDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF12122A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('🚪 Leave Game?',
            style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to end this game?',
          style: TextStyle(color: Colors.white60),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('STAY',
                style: TextStyle(color: Color(0xFFFFD700))),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('LEAVE',
                style: TextStyle(color: Color(0xFFFF4136))),
          ),
        ],
      ),
    );
  }

  void _showScoreboardDialog() {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFF12122A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '🏆 SCOREBOARD',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700),
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 16),
              ...(_players.asMap().entries.map((e) {
                final player = e.value;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Text(player.emoji,
                          style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(player.name,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                            Text(
                              '${player.turnsPlayed} turns',
                              style: const TextStyle(
                                  color: Colors.white38, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: player.color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${player.shotsCount} 🥃',
                          style: TextStyle(
                              color: player.color,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                );
              })),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      vertical: 12, horizontal: 30),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFD700), Color(0xFFFFA000)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'CLOSE',
                    style: TextStyle(
                      color: Color(0xFF1A1000),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Result Card ─────────────────────────────────────────────────────────────

class _ResultCard extends StatefulWidget {
  final Player player;
  final WheelSegment segment;
  final ActionItem action;
  final int dieNumber;
  final VoidCallback onNext;

  const _ResultCard({
    required this.player,
    required this.segment,
    required this.action,
    required this.dieNumber,
    required this.onNext,
  });

  @override
  State<_ResultCard> createState() => _ResultCardState();
}

class _ResultCardState extends State<_ResultCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _diceController;
  late Animation<double> _diceRotation;
  late Animation<double> _contentFade;

  @override
  void initState() {
    super.initState();
    _diceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _diceRotation = Tween<double>(begin: 0.0, end: 2 * pi).animate(
      CurvedAnimation(
          parent: _diceController, curve: Curves.easeOutBack),
    );
    _contentFade = CurvedAnimation(
      parent: _diceController,
      curve: const Interval(0.5, 1.0, curve: Curves.easeOut),
    );
    _diceController.forward();
  }

  @override
  void dispose() {
    _diceController.dispose();
    super.dispose();
  }

  static const List<String> _dieFaces = ['⚀', '⚁', '⚂', '⚃', '⚄', '⚅'];

  static const Map<ActionType, String> _typeLabels = {
    ActionType.drink: '🍺 DRINK UP',
    ActionType.dare: '😈 DARE',
    ActionType.social: '🎉 SOCIAL',
    ActionType.physical: '💪 PHYSICAL',
    ActionType.reveal: '🔓 REVEAL',
    ActionType.wildcard: '🃏 WILDCARD',
  };

  @override
  Widget build(BuildContext context) {
    final color = widget.segment.primaryColor;
    return Container(
      margin: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF1A1A35),
              color.withValues(alpha: 0.15),
              const Color(0xFF0D0D1A),
            ],
          ),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: color.withValues(alpha: 0.5), width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.3),
              blurRadius: 40,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),

              // Player info
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.player.color,
                      boxShadow: [
                        BoxShadow(
                          color: widget.player.color.withValues(alpha: 0.5),
                          blurRadius: 12,
                        )
                      ],
                    ),
                    child: Center(
                      child: Text(widget.player.emoji,
                          style: const TextStyle(fontSize: 22)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.player.name.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        'YOUR FATE IS SEALED! 🎯',
                        style: TextStyle(
                          fontSize: 11,
                          color: color,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Color badge + die
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        Text(widget.segment.sectionEmoji,
                            style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 6),
                        Text(
                          widget.segment.colorName,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Die face
                  AnimatedBuilder(
                    animation: _diceRotation,
                    builder: (context, child) {
                      return Transform.rotate(
                        angle: _diceRotation.value,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Text(
                            _dieFaces[widget.dieNumber - 1],
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(width: 12),

                  // Action type
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      _typeLabels[widget.action.type] ?? '🎲',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Main divider
              Container(
                height: 1,
                color: color.withValues(alpha: 0.3),
              ),

              const SizedBox(height: 24),

              // Action emoji
              FadeTransition(
                opacity: _contentFade,
                child: Text(
                  widget.action.emoji,
                  style: const TextStyle(fontSize: 52),
                ),
              ),

              const SizedBox(height: 12),

              // Action text
              FadeTransition(
                opacity: _contentFade,
                child: Text(
                  widget.action.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.3,
                    shadows: [
                      Shadow(
                        color: color.withValues(alpha: 0.5),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // Next button
              GestureDetector(
                onTap: widget.onNext,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color, color.withValues(alpha: 0.7)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 20,
                        spreadRadius: 2,
                      )
                    ],
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'NEXT PLAYER',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 2,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded,
                          color: Colors.white, size: 20),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 8),
              Text(
                'Tap anywhere to dismiss',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.3),
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Wheel Painter ───────────────────────────────────────────────────────────

class _WheelPainter extends CustomPainter {
  final double angle;
  final List<WheelSegment> segments;
  final int landedIndex;

  _WheelPainter({
    required this.angle,
    required this.segments,
    this.landedIndex = -1,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2;
    const segmentAngle = (2 * pi) / 6;

    // Save & rotate
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    // ── Draw outer shadow
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(const Offset(4, 6), radius, shadowPaint);

    // ── Draw each segment
    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final startAngle = i * segmentAngle - pi / 2;
      final isLanded = i == landedIndex;

      // Gradient fill
      final gradientPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            _lighten(seg.primaryColor, 0.25),
            seg.primaryColor,
            _darken(seg.primaryColor, 0.2),
          ],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius))
        ..style = PaintingStyle.fill;

      // Glow for landed segment
      if (isLanded) {
        final glowPaint = Paint()
          ..color = seg.primaryColor.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: radius + 8),
          startAngle,
          segmentAngle,
          true,
          glowPaint,
        );
      }

      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        startAngle,
        segmentAngle,
        true,
        gradientPaint,
      );

      // Highlight edge (top bright line)
      final highlightPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..style = PaintingStyle.fill;
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        startAngle,
        segmentAngle * 0.15,
        true,
        highlightPaint,
      );

      // ── Dividing lines
      final linePaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;

      final lineX = cos(startAngle) * radius;
      final lineY = sin(startAngle) * radius;
      canvas.drawLine(Offset.zero, Offset(lineX, lineY), linePaint);

      // White divider inner glow
      final whiteLine = Paint()
        ..color = Colors.white.withValues(alpha: 0.2)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
      canvas.drawLine(Offset.zero, Offset(lineX, lineY), whiteLine);

      // ── Text & emoji in segment
      final midAngle = startAngle + segmentAngle / 2;
      final textR = radius * 0.62;
      final tx = cos(midAngle) * textR;
      final ty = sin(midAngle) * textR;

      canvas.save();
      canvas.translate(tx, ty);
      canvas.rotate(midAngle + pi / 2);

      // Emoji
      final emojiPainter = TextPainter(
        text: TextSpan(
          text: seg.sectionEmoji,
          style: const TextStyle(fontSize: 16),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      emojiPainter.paint(
          canvas,
          Offset(-emojiPainter.width / 2,
              -emojiPainter.height / 2 - 16));

      // Color name
      final namePainter = TextPainter(
        text: TextSpan(
          text: seg.colorName,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: 0.9),
            letterSpacing: 1.5,
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: 0.8),
                blurRadius: 4,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 60);
      namePainter.paint(
          canvas,
          Offset(-namePainter.width / 2,
              -namePainter.height / 2 + 2));

      canvas.restore();
    }

    // ── Outer rim (metallic gold ring)
    final rimPaint = Paint()
      ..shader = SweepGradient(
        colors: [
          const Color(0xFFFFD700),
          const Color(0xFFFFF9C4),
          const Color(0xFFDAA520),
          const Color(0xFFB8860B),
          const Color(0xFFFFD700),
        ],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawCircle(Offset.zero, radius - 1, rimPaint);

    // Rim inner shadow
    final rimShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(Offset.zero, radius - 6, rimShadow);

    // ── Center hub
    // Hub shadow
    canvas.drawCircle(
      const Offset(2, 3),
      radius * 0.18,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Hub gradient (wood-like)
    final hubPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF8B6914),
          const Color(0xFF5D4037),
          const Color(0xFF3E2723),
        ],
        stops: const [0.0, 0.6, 1.0],
      ).createShader(
          Rect.fromCircle(center: Offset.zero, radius: radius * 0.18));
    canvas.drawCircle(Offset.zero, radius * 0.18, hubPaint);

    // Hub ring
    canvas.drawCircle(
      Offset.zero,
      radius * 0.18,
      Paint()
        ..color = const Color(0xFFFFD700).withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Hub inner ring
    canvas.drawCircle(
      Offset.zero,
      radius * 0.12,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Hub highlight
    canvas.drawCircle(
      const Offset(-3, -3),
      radius * 0.05,
      Paint()..color = Colors.white.withValues(alpha: 0.25),
    );

    canvas.restore();

    // ── Center text (doesn't rotate)
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final centerPainter = TextPainter(
      text: const TextSpan(
        text: 'SPIN\n&\nSIN',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: Color(0xFFFFD700),
          letterSpacing: 1,
          height: 1.3,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: 40);
    centerPainter.paint(
        canvas,
        Offset(-centerPainter.width / 2,
            -centerPainter.height / 2));
    canvas.restore();
  }

  Color _lighten(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }

  Color _darken(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  @override
  bool shouldRepaint(_WheelPainter oldDelegate) =>
      oldDelegate.angle != angle || oldDelegate.landedIndex != landedIndex;
}

// ─── Arrow Painter ───────────────────────────────────────────────────────────

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Drop shadow
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.5)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final shadowPath = Path()
      ..moveTo(size.width / 2 - 12, 4)
      ..lineTo(size.width / 2 + 12, 4)
      ..lineTo(size.width / 2, 38)
      ..close();
    canvas.drawPath(shadowPath, shadow);

    // Arrow body gradient
    final arrowPath = Path()
      ..moveTo(size.width / 2 - 12, 0)
      ..lineTo(size.width / 2 + 12, 0)
      ..lineTo(size.width / 2, 35)
      ..close();

    final arrowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFF6B6B),
          const Color(0xFFD32F2F),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(arrowPath, arrowPaint);

    // Arrow outline
    canvas.drawPath(
      arrowPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Arrow top circle
    final circlePaint = Paint()
      ..shader = RadialGradient(
        colors: [Colors.white.withValues(alpha: 0.8), Colors.transparent],
      ).createShader(
          Rect.fromCircle(center: Offset(size.width / 2, 0), radius: 8));
    canvas.drawCircle(Offset(size.width / 2, 0), 8, circlePaint);

    canvas.drawCircle(
      Offset(size.width / 2, 0),
      8,
      Paint()
        ..color = const Color(0xFF1A1A35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) => false;
}

// ─── Background Painter ──────────────────────────────────────────────────────

class _BackgroundPainter extends CustomPainter {
  final double glowIntensity;
  final WheelSegment? currentSegment;

  _BackgroundPainter({required this.glowIntensity, this.currentSegment});

  @override
  void paint(Canvas canvas, Size size) {
    // Dark base
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = const Color(0xFF070712),
    );

    // Subtle top glow
    final topGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.8),
        radius: 0.8,
        colors: [
          (currentSegment?.glowColor ?? const Color(0xFFFFD700))
              .withValues(alpha: 0.06 * glowIntensity),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height), topGlow);

    // Grid dots
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.025);
    const spacing = 32.0;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.5, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_BackgroundPainter oldDelegate) =>
      oldDelegate.glowIntensity != glowIntensity ||
      oldDelegate.currentSegment != currentSegment;
}

// ─── Confetti ────────────────────────────────────────────────────────────────

class _ConfettiParticle {
  double x, y, vx, vy, size, rotation, rotationSpeed;
  Color color;
  int shape;

  _ConfettiParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.rotation,
    required this.rotationSpeed,
    required this.shape,
  });
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;
  final double progress;

  _ConfettiPainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final x = (p.x + p.vx * progress * 100) * size.width;
      final y = (p.y + p.vy * progress * 100 + 0.5 * 0.001 * progress * progress * 10000) * size.height;

      if (y > size.height + 20) continue;

      final opacity = (1.0 - (progress * 1.5).clamp(0.0, 1.0)).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withValues(alpha: opacity);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + p.rotationSpeed * progress * 20);

      switch (p.shape) {
        case 0: // Rectangle
          canvas.drawRect(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
            paint,
          );
          break;
        case 1: // Circle
          canvas.drawCircle(Offset.zero, p.size * 0.5, paint);
          break;
        case 2: // Triangle
          final path = Path()
            ..moveTo(0, -p.size * 0.5)
            ..lineTo(p.size * 0.5, p.size * 0.5)
            ..lineTo(-p.size * 0.5, p.size * 0.5)
            ..close();
          canvas.drawPath(path, paint);
          break;
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => true;
}