import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models.dart';

class GameScreen extends StatefulWidget {
  final List<Player> players;
  const GameScreen({super.key, required this.players});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  // ─── Game state ──────────────────────────────────────────
  late List<Player> _players;
  int _currentPlayerIndex = 0;
  int _roundNumber = 1;
  int _lastSegmentIndex = -1;

  // ─── Wheel ───────────────────────────────────────────────
  double _wheelAngle = 0.0;
  bool _isSpinning = false;
  bool _showingResult = false;
  bool _nextTurnInProgress = false;

  // ─── Predetermined result ─────────────────────────────── 
  int _targetSegmentIndex = 0;
  WheelSegment? _currentResult;
  ActionItem? _currentAction;
  int _currentDieNumber = 1;

  // ─── Spin animation ──────────────────────────────────────
  late AnimationController _spinController;
  Animation<double>? _spinAnimation;

  // ─── Gesture ─────────────────────────────────────────────
  bool _gestureActive = false;
  double _lastGestureAngle = 0.0;
  double _gestureVelocity = 0.0;
  DateTime? _lastGestureTime;

  // ─── UI animations ───────────────────────────────────────
  late AnimationController _resultController;
  late AnimationController _bannerController;
  late AnimationController _glowController;
  late AnimationController _arrowBounceController;
  late AnimationController _tickController;
  late AnimationController _confettiController;

  late Animation<double> _resultSlide;
  late Animation<double> _resultFade;
  late Animation<double> _resultScale;
  late Animation<double> _bannerSlide;
  late Animation<double> _glowAnim;
  late Animation<double> _arrowBounce;
  late Animation<double> _tickPulse;

  final List<_ConfettiParticle> _confetti = [];
  final Random _random = Random();

  static const int _numSegments = 6;
  static const double _segAngle = (2 * pi) / _numSegments;

  @override
  void initState() {
    super.initState();
    _players = List.from(widget.players);

    _spinController = AnimationController(vsync: this, duration: const Duration(seconds: 6));

    _resultController = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
    _resultSlide = Tween<double>(begin: 1.0, end: 0.0).animate(
        CurvedAnimation(parent: _resultController, curve: Curves.easeOutCubic));
    _resultFade = CurvedAnimation(parent: _resultController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut));
    _resultScale = Tween<double>(begin: 0.88, end: 1.0).animate(
        CurvedAnimation(parent: _resultController, curve: Curves.elasticOut));

    _bannerController = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
    _bannerSlide = Tween<double>(begin: -1.0, end: 0.0).animate(
        CurvedAnimation(parent: _bannerController, curve: Curves.elasticOut));

    _glowController = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))
      ..repeat(reverse: true);
    _glowAnim = Tween<double>(begin: 0.4, end: 1.0).animate(
        CurvedAnimation(parent: _glowController, curve: Curves.easeInOut));

    _arrowBounceController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _arrowBounce = Tween<double>(begin: 0.0, end: -10.0).animate(
        CurvedAnimation(parent: _arrowBounceController, curve: Curves.elasticOut));

    _tickController = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
    _tickPulse = Tween<double>(begin: 1.0, end: 1.06).animate(
        CurvedAnimation(parent: _tickController, curve: Curves.easeOut));

    _confettiController = AnimationController(vsync: this, duration: const Duration(seconds: 3));

    _bannerController.forward();
  }

  @override
  void dispose() {
    _spinController.dispose();
    _resultController.dispose();
    _bannerController.dispose();
    _glowController.dispose();
    _arrowBounceController.dispose();
    _tickController.dispose();
    _confettiController.dispose();
    super.dispose();
  }

  // ─── Pick random segment (avoid repeat) ──────────────────

  int _pickNextSegment() {
    final candidates = List<int>.generate(_numSegments, (i) => i)
        .where((i) => i != _lastSegmentIndex)
        .toList()..shuffle(_random);
    return candidates.first;
  }

  // ─── Spin logic ──────────────────────────────────────────

  void _spinWheel({bool fromGesture = false}) {
    if (_isSpinning || _showingResult) return;
    HapticFeedback.mediumImpact();

    // 1. Choose target BEFORE animation
    _targetSegmentIndex = _pickNextSegment();
    final die = _random.nextInt(6) + 1;
    final seg = kWheelSegments[_targetSegmentIndex];
    final action = seg.actions[die - 1];

    // 2. Compute exact final angle
    //    After rotating by wheelAngle, segment i center is at:
    //    i*segAngle - pi/2 + segAngle/2 + wheelAngle
    //    We want that = -pi/2  =>  wheelAngle = -(i+0.5)*segAngle
    final rawTarget = -(_targetSegmentIndex + 0.5) * _segAngle;
    final currentMod = _wheelAngle % (2 * pi);
    final targetMod = ((rawTarget % (2 * pi)) + 2 * pi) % (2 * pi);
    var forwardDelta = (targetMod - currentMod + 2 * pi) % (2 * pi);
    if (forwardDelta < 0.4) forwardDelta += 2 * pi;
    final numSpins = 5 + _random.nextInt(4);
    final finalAngle = _wheelAngle + numSpins * 2 * pi + forwardDelta;

    // 3. Duration
    final ms = fromGesture ? (4200 + _random.nextInt(1400)) : (5400 + _random.nextInt(1800));
    _spinController.duration = Duration(milliseconds: ms);

    // 4. Animate
    _spinAnimation = Tween<double>(begin: _wheelAngle, end: finalAngle).animate(
        CurvedAnimation(parent: _spinController, curve: Curves.easeOutQuart));

    _spinController.removeListener(_onSpinTick);
    _spinController.removeStatusListener(_onSpinStatus);
    _spinController.addListener(_onSpinTick);
    _spinController.addStatusListener(_onSpinStatus);

    setState(() {
      _isSpinning = true;
      _showingResult = false;
      _nextTurnInProgress = false;
      _currentResult = seg;
      _currentAction = action;
      _currentDieNumber = die;
    });

    _spinController.forward(from: 0.0);
  }

  double _prevAngleForTick = 0.0;

  void _onSpinTick() {
    if (!mounted) return;
    final anim = _spinAnimation;
    if (anim == null) return;
    final newAngle = anim.value;

    // Haptic on each segment boundary
    final prevSeg = ((-_prevAngleForTick / _segAngle) % _numSegments + _numSegments) % _numSegments;
    final newSeg = ((-newAngle / _segAngle) % _numSegments + _numSegments) % _numSegments;
    if (prevSeg.floor() != newSeg.floor()) {
      HapticFeedback.selectionClick();
      _tickController.forward(from: 0).then((_) {
        if (mounted) _tickController.reverse();
      });
    }
    _prevAngleForTick = newAngle;
    setState(() => _wheelAngle = newAngle);
  }

  void _onSpinStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _spinController.removeListener(_onSpinTick);
      _spinController.removeStatusListener(_onSpinStatus);
      if (mounted) {
        setState(() => _isSpinning = false);
        _showResultPanel();
      }
    }
  }

  void _showResultPanel() {
    HapticFeedback.heavyImpact();
    _lastSegmentIndex = _targetSegmentIndex;
    _spawnConfetti(_currentResult!.primaryColor);
    _confettiController.forward(from: 0);
    _arrowBounceController.forward(from: 0).then((_) {
      if (mounted) _arrowBounceController.reverse();
    });
    setState(() => _showingResult = true);
    _resultController.forward(from: 0);
  }

  // ─── Gesture spin ─────────────────────────────────────────

  void _onPanStart(DragStartDetails d, Offset center) {
    if (_isSpinning) return;
    _gestureActive = true;
    _gestureVelocity = 0;
    _lastGestureAngle = _angleFrom(d.localPosition, center);
    _lastGestureTime = DateTime.now();
  }

  void _onPanUpdate(DragUpdateDetails d, Offset center) {
    if (!_gestureActive) return;
    final angle = _angleFrom(d.localPosition, center);
    var delta = angle - _lastGestureAngle;
    if (delta > pi) delta -= 2 * pi;
    if (delta < -pi) delta += 2 * pi;
    final now = DateTime.now();
    final dt = now.difference(_lastGestureTime!).inMilliseconds / 1000.0;
    if (dt > 0) _gestureVelocity = delta / dt;
    setState(() => _wheelAngle += delta);
    _lastGestureAngle = angle;
    _lastGestureTime = now;
  }

  void _onPanEnd(DragEndDetails _, Offset center) {
    if (!_gestureActive) return;
    _gestureActive = false;
    if (_gestureVelocity.abs() > 2.0) _spinWheel(fromGesture: true);
  }

  double _angleFrom(Offset p, Offset c) => atan2(p.dy - c.dy, p.dx - c.dx);

  // ─── Turn management ─────────────────────────────────────

  void _nextTurn() {
    if (_nextTurnInProgress || !_showingResult) return;
    _nextTurnInProgress = true;
    HapticFeedback.lightImpact();

    _resultController.reverse().whenCompleteOrCancel(() {
      if (!mounted) return;
      _players[_currentPlayerIndex].turnsPlayed++;
      _players[_currentPlayerIndex].actionsCompleted++;
      final nextIdx = (_currentPlayerIndex + 1) % _players.length;
      final nextRound = nextIdx == 0 ? _roundNumber + 1 : _roundNumber;
      setState(() {
        _showingResult = false;
        _currentResult = null;
        _currentAction = null;
        _nextTurnInProgress = false;
        _currentPlayerIndex = nextIdx;
        _roundNumber = nextRound;
      });
      _bannerController.forward(from: 0);
    });
  }

  // ─── Confetti ─────────────────────────────────────────────

  void _spawnConfetti(Color base) {
    _confetti.clear();
    final accents = [const Color(0xFFFFD700), const Color(0xFFFF4136),
        const Color(0xFF00E5FF), const Color(0xFFFF69B4), Colors.white];
    for (int i = 0; i < 80; i++) {
      _confetti.add(_ConfettiParticle(
        x: _random.nextDouble(), y: -_random.nextDouble() * 0.2,
        vx: (_random.nextDouble() - 0.5) * 0.014,
        vy: _random.nextDouble() * 0.007 + 0.003,
        size: _random.nextDouble() * 8 + 4,
        color: _random.nextInt(3) == 0 ? base : accents[_random.nextInt(accents.length)],
        rotation: _random.nextDouble() * 2 * pi,
        rotationSpeed: (_random.nextDouble() - 0.5) * 0.2,
        shape: _random.nextInt(3),
      ));
    }
  }

  // ─── BUILD ───────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF070712),
      body: Stack(children: [
        // Background
        AnimatedBuilder(animation: _glowAnim, builder: (_, _) =>
            CustomPaint(painter: _BackgroundPainter(
                glowIntensity: _glowAnim.value, currentSegment: _currentResult),
              child: Container())),

        // Main UI
        SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth;
            final h = box.maxHeight;
            final wheelD = min(w * 0.84, h * 0.46).clamp(160.0, 400.0);
            return Column(children: [
              _buildTopBar(w),
              SizedBox(height: h * 0.008),
              _buildBanner(w),
              SizedBox(height: h * 0.008),
              Expanded(child: _buildWheelSection(w, h, wheelD)),
              SizedBox(height: h * 0.012),
              _buildSpinButton(),
              SizedBox(height: h * 0.012),
              _buildDots(),
              SizedBox(height: h * 0.016),
            ]);
          }),
        ),

        // Result overlay
        if (_showingResult) _buildResultOverlay(mq.size.width, mq.size.height),

        // Confetti
        if (_showingResult)
          AnimatedBuilder(animation: _confettiController,
              builder: (_, _) => CustomPaint(
                  size: mq.size,
                  painter: _ConfettiPainter(
                      particles: _confetti, progress: _confettiController.value))),
      ]),
    );
  }

  Widget _buildTopBar(double w) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: 6),
      child: Row(children: [
        _IconBtn(icon: Icons.arrow_back_ios_new_rounded, onTap: _showQuitDialog),
        const Spacer(),
        Column(children: [
          const Text('SPIN & SIN',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                  color: Color(0xFFFFD700), letterSpacing: 3)),
          Text('ROUND  $_roundNumber',
              style: TextStyle(fontSize: 10,
                  color: Colors.white.withValues(alpha: 0.4), letterSpacing: 3)),
        ]),
        const Spacer(),
        _IconBtn(icon: Icons.emoji_events_outlined,
            color: const Color(0xFFFFD700), onTap: _showScoreboardDialog),
      ]),
    );
  }

  Widget _buildBanner(double w) {
    final p = _players[_currentPlayerIndex];
    return AnimatedBuilder(
      animation: _bannerSlide,
      builder: (_, _) => Transform.translate(
        offset: Offset(w * _bannerSlide.value, 0),
        child: Center(child: IntrinsicWidth(child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              p.color.withValues(alpha: 0.16), p.color.withValues(alpha: 0.05)]),
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: p.color.withValues(alpha: 0.45), width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _PlayerAvatar(player: p, size: 32),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min, children: [
              Text(p.name.toUpperCase(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900,
                      color: Colors.white, letterSpacing: 1.5)),
              Text("IT'S YOUR SPIN! 🎲",
                  style: TextStyle(fontSize: 10, color: p.color,
                      letterSpacing: 1, fontWeight: FontWeight.w600)),
            ]),
          ]),
        ))),
      ),
    );
  }

  Widget _buildWheelSection(double w, double h, double wheelD) {
    final wheelR = wheelD / 2;
    final center = Offset(wheelD / 2, wheelD / 2);
    return Stack(alignment: Alignment.center, children: [
      // Glow behind wheel
      AnimatedBuilder(animation: _glowAnim, builder: (_, _) =>
          Container(width: wheelD + 28, height: wheelD + 28,
            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
              BoxShadow(
                color: (_currentResult?.primaryColor ?? const Color(0xFFFFD700))
                    .withValues(alpha: 0.11 * _glowAnim.value),
                blurRadius: 65, spreadRadius: 14),
            ]))),

      // Wheel
      Center(child: GestureDetector(
        onPanStart: (d) => _onPanStart(d, center),
        onPanUpdate: (d) => _onPanUpdate(d, center),
        onPanEnd: (d) => _onPanEnd(d, center),
        child: AnimatedBuilder(animation: _tickPulse,
          builder: (_, _) => Transform.scale(
            scale: _isSpinning ? _tickPulse.value : 1.0,
            child: CustomPaint(size: Size(wheelD, wheelD),
              painter: _WheelPainter(angle: _wheelAngle,
                  segments: kWheelSegments,
                  highlightIndex: _showingResult ? _targetSegmentIndex : -1)),
          )),
      )),

      // Arrow at top of wheel
      Positioned(top: (h / 2 - wheelR - 36).clamp(0.0, h),
        child: AnimatedBuilder(animation: _arrowBounce,
          builder: (_, _) => Transform.translate(
            offset: Offset(0, _arrowBounce.value),
            child: CustomPaint(size: const Size(32, 48), painter: _ArrowPainter()),
          )),
      ),
    ]);
  }

  Widget _buildSpinButton() {
    final canSpin = !_isSpinning && !_showingResult;
    return Center(child: GestureDetector(
      onTap: canSpin ? _spinWheel : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 13),
        decoration: BoxDecoration(
          gradient: canSpin
              ? const LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFFFA000)])
              : LinearGradient(colors: [Colors.grey.shade800, Colors.grey.shade700]),
          borderRadius: BorderRadius.circular(50),
          boxShadow: canSpin ? [BoxShadow(
              color: const Color(0xFFFFD700).withValues(alpha: 0.36),
              blurRadius: 20, spreadRadius: 2)] : [],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_isSpinning ? '⏳' : '🎯', style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Text(
            _isSpinning ? 'SPINNING...' : _showingResult ? 'RESULT SHOWN ↓' : 'TAP TO SPIN!',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900,
                color: canSpin ? const Color(0xFF1A1000) : Colors.white38,
                letterSpacing: 2),
          ),
        ]),
      ),
    ));
  }

  Widget _buildDots() {
    return Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6,
      children: _players.asMap().entries.map((e) {
        final isCurrent = e.key == _currentPlayerIndex;
        final p = e.value;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          padding: EdgeInsets.symmetric(horizontal: isCurrent ? 10 : 6, vertical: 5),
          decoration: BoxDecoration(
            color: isCurrent ? p.color.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: isCurrent ? p.color.withValues(alpha: 0.65) : Colors.transparent, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(p.emoji, style: TextStyle(fontSize: isCurrent ? 15 : 12)),
            if (isCurrent) ...[const SizedBox(width: 4),
              Text(p.name.split(' ').first,
                  style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w700))],
          ]),
        );
      }).toList(),
    );
  }

  Widget _buildResultOverlay(double sw, double sh) {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _resultController,
        builder: (_, _) => Stack(children: [
          GestureDetector(onTap: _nextTurn,
              child: Container(color: Colors.black.withValues(alpha: 0.72 * _resultFade.value))),
          Align(alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: Offset(0, sh * 0.55 * _resultSlide.value),
              child: ScaleTransition(scale: _resultScale,
                child: FadeTransition(opacity: _resultFade,
                  child: _ResultCard(
                    player: _players[_currentPlayerIndex],
                    segment: _currentResult!,
                    action: _currentAction!,
                    dieNumber: _currentDieNumber,
                    onNext: _nextTurn,
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _showQuitDialog() {
    showDialog(context: context, barrierColor: Colors.black87,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF12122A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('🚪 Leave Game?', style: TextStyle(color: Colors.white)),
          content: const Text('End this game session?', style: TextStyle(color: Colors.white60)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context),
                child: const Text('STAY', style: TextStyle(color: Color(0xFFFFD700)))),
            TextButton(onPressed: () { Navigator.pop(context); Navigator.pop(context); },
                child: const Text('LEAVE', style: TextStyle(color: Color(0xFFFF4136)))),
          ],
        ));
  }

  void _showScoreboardDialog() {
    showDialog(context: context, barrierColor: Colors.black87,
        builder: (_) => Dialog(
          backgroundColor: const Color(0xFF12122A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🏆 SCOREBOARD', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900,
                color: Color(0xFFFFD700), letterSpacing: 3)),
            const SizedBox(height: 16),
            ..._players.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Text(p.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  Text('${p.turnsPlayed} turns', style: const TextStyle(color: Colors.white38, fontSize: 12)),
                ])),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: p.color.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
                  child: Text('${p.shotsCount} 🥃', style: TextStyle(color: p.color, fontWeight: FontWeight.w700))),
              ]))),
            const SizedBox(height: 20),
            GestureDetector(onTap: () => Navigator.pop(context),
              child: Container(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 32),
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFFD700), Color(0xFFFFA000)]),
                    borderRadius: BorderRadius.circular(12)),
                child: const Text('CLOSE', style: TextStyle(color: Color(0xFF1A1000),
                    fontWeight: FontWeight.w900, letterSpacing: 2)))),
          ])),
        ));
  }
}

// ─── Result Card ─────────────────────────────────────────────────────────────

class _ResultCard extends StatefulWidget {
  final Player player;
  final WheelSegment segment;
  final ActionItem action;
  final int dieNumber;
  final VoidCallback onNext;

  const _ResultCard({required this.player, required this.segment,
    required this.action, required this.dieNumber, required this.onNext});

  @override
  State<_ResultCard> createState() => _ResultCardState();
}

class _ResultCardState extends State<_ResultCard> with SingleTickerProviderStateMixin {
  late AnimationController _diceCtrl;
  late Animation<double> _diceRot;
  late Animation<double> _contentFade;

  static const _dieFaces = ['⚀', '⚁', '⚂', '⚃', '⚄', '⚅'];
  static const _typeLabels = {
    ActionType.drink: '🍺 DRINK', ActionType.dare: '😈 DARE',
    ActionType.social: '🎉 SOCIAL', ActionType.physical: '💪 PHYSICAL',
    ActionType.reveal: '🔓 REVEAL', ActionType.wildcard: '🃏 WILDCARD',
    ActionType.general: '🎲 ACTION',
  };

  @override
  void initState() {
    super.initState();
    _diceCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    _diceRot = Tween<double>(begin: 0, end: 2 * pi).animate(
        CurvedAnimation(parent: _diceCtrl, curve: Curves.easeOutBack));
    _contentFade = CurvedAnimation(parent: _diceCtrl,
        curve: const Interval(0.45, 1.0, curve: Curves.easeOut));
    _diceCtrl.forward();
  }

  @override
  void dispose() { _diceCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final color = widget.segment.primaryColor;
    final sw = MediaQuery.of(context).size.width;
    final cardW = min(sw - 24.0, 520.0);

    return SizedBox(
      width: cardW,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [const Color(0xFF1C1C38), color.withValues(alpha: 0.14), const Color(0xFF0E0E1E)]),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: color.withValues(alpha: 0.55), width: 2),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 44, spreadRadius: 4)],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Handle
            Container(width: 38, height: 4, decoration: BoxDecoration(
                color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),

            // Player
            Row(children: [
              _PlayerAvatar(player: widget.player, size: 42),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.player.name.toUpperCase(),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900,
                        color: Colors.white, letterSpacing: 1)),
                Text('YOUR FATE IS SEALED! 🎯',
                    style: TextStyle(fontSize: 10, color: color, letterSpacing: 1.5,
                        fontWeight: FontWeight.w700)),
              ])),
            ]),
            const SizedBox(height: 14),

            // Badges
            Wrap(spacing: 8, runSpacing: 6, alignment: WrapAlignment.center, children: [
              _Tag(label: '${widget.segment.sectionEmoji} ${widget.segment.colorName}',
                  color: color, filled: true),
              AnimatedBuilder(animation: _diceRot,
                  builder: (_, _) => Transform.rotate(angle: _diceRot.value,
                      child: _Tag(label: _dieFaces[widget.dieNumber - 1],
                          color: Colors.white30, filled: false))),
              _Tag(label: _typeLabels[widget.action.type] ?? '🎲',
                  color: Colors.white30, filled: false),
            ]),
            const SizedBox(height: 16),
            Container(height: 1, color: color.withValues(alpha: 0.3)),
            const SizedBox(height: 18),

            // Action
            FadeTransition(opacity: _contentFade, child: Column(children: [
              Text(widget.action.emoji, style: const TextStyle(fontSize: 48)),
              const SizedBox(height: 10),
              Text(widget.action.text, textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                      color: Colors.white, height: 1.35,
                      shadows: [Shadow(color: color.withValues(alpha: 0.5), blurRadius: 18)])),
            ])),
            const SizedBox(height: 24),

            // Next button — content width only
            GestureDetector(
              onTap: widget.onNext,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.75)]),
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: [BoxShadow(color: color.withValues(alpha: 0.42), blurRadius: 22, spreadRadius: 2)],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: const [
                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 8),
                  Text('NEXT PLAYER', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                      color: Colors.white, letterSpacing: 2)),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            Text('or tap anywhere to continue',
                style: TextStyle(fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.28), letterSpacing: 0.8)),
          ]),
        ),
      ),
    );
  }
}

// ─── Shared small widgets ────────────────────────────────────────────────────

class _PlayerAvatar extends StatelessWidget {
  final Player player;
  final double size;
  const _PlayerAvatar({required this.player, required this.size});

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(shape: BoxShape.circle,
      gradient: RadialGradient(colors: [player.color, player.color.withValues(alpha: 0.6)]),
      boxShadow: [BoxShadow(color: player.color.withValues(alpha: 0.45), blurRadius: 10, spreadRadius: 1)]),
    child: Center(child: Text(player.emoji, style: TextStyle(fontSize: size * 0.48))),
  );
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  final bool filled;
  const _Tag({required this.label, required this.color, required this.filled});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: filled ? color.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: filled ? color : Colors.white24, width: 1),
    ),
    child: Text(label, style: TextStyle(fontSize: 12,
        color: filled ? color : Colors.white70,
        fontWeight: FontWeight.w700, letterSpacing: 0.8)),
  );
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _IconBtn({required this.icon, this.color = Colors.white70, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Icon(icon, color: color, size: 18),
    ),
  );
}

// ─── Wheel Painter ───────────────────────────────────────────────────────────

class _WheelPainter extends CustomPainter {
  final double angle;
  final List<WheelSegment> segments;
  final int highlightIndex;

  _WheelPainter({required this.angle, required this.segments, this.highlightIndex = -1});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2;
    const segAngle = (2 * pi) / 6;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    // Drop shadow
    canvas.drawCircle(const Offset(5, 7), radius,
        Paint()..color = Colors.black.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));

    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final startAngle = i * segAngle - pi / 2;
      final isHighlighted = i == highlightIndex;

      if (isHighlighted) {
        canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: radius + 10),
            startAngle - 0.05, segAngle + 0.1, true,
            Paint()..color = seg.primaryColor.withValues(alpha: 0.55)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
      }

      // Fill
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: radius),
          startAngle, segAngle, true,
          Paint()..shader = RadialGradient(colors: [
            _lighten(seg.primaryColor, 0.22), seg.primaryColor, _darken(seg.primaryColor, 0.18)
          ], stops: const [0.0, 0.55, 1.0])
              .createShader(Rect.fromCircle(center: Offset.zero, radius: radius)));

      // Edge highlight
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: radius),
          startAngle, segAngle * 0.14, true,
          Paint()..color = Colors.white.withValues(alpha: 0.14));

      // Divider
      final lx = cos(startAngle) * radius;
      final ly = sin(startAngle) * radius;
      canvas.drawLine(Offset.zero, Offset(lx, ly),
          Paint()..color = Colors.black.withValues(alpha: 0.45)..strokeWidth = 2.5);
      canvas.drawLine(Offset.zero, Offset(lx, ly),
          Paint()..color = Colors.white.withValues(alpha: 0.18)..strokeWidth = 1.0);

      // Label
      final mid = startAngle + segAngle / 2;
      final tr = radius * 0.62;
      canvas.save();
      canvas.translate(cos(mid) * tr, sin(mid) * tr);
      canvas.rotate(mid + pi / 2);
      _txt(canvas, seg.sectionEmoji, 16, Colors.white, Offset(0, -16));
      _txt(canvas, seg.colorName, 10, Colors.white.withValues(alpha: 0.9), Offset.zero,
          bold: true, shadow: true);
      canvas.restore();
    }

    // Gold rim
    canvas.drawCircle(Offset.zero, radius - 1,
        Paint()..shader = SweepGradient(colors: [
          const Color(0xFFFFD700), const Color(0xFFFFF9C4),
          const Color(0xFFDAA520), const Color(0xFFB8860B), const Color(0xFFFFD700)])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: radius))
          ..style = PaintingStyle.stroke..strokeWidth = 10);
    canvas.drawCircle(Offset.zero, radius - 6,
        Paint()..color = Colors.black.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke..strokeWidth = 3);

    // Hub
    canvas.drawCircle(const Offset(2, 3), radius * 0.18,
        Paint()..color = Colors.black.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawCircle(Offset.zero, radius * 0.18,
        Paint()..shader = RadialGradient(colors: [
          const Color(0xFF8B6914), const Color(0xFF5D4037), const Color(0xFF3E2723)
        ], stops: const [0.0, 0.6, 1.0])
            .createShader(Rect.fromCircle(center: Offset.zero, radius: radius * 0.18)));
    canvas.drawCircle(Offset.zero, radius * 0.18,
        Paint()..color = const Color(0xFFFFD700).withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawCircle(const Offset(-3, -3), radius * 0.055,
        Paint()..color = Colors.white.withValues(alpha: 0.22));

    canvas.restore();

    // Center label (non-rotating)
    canvas.save();
    canvas.translate(center.dx, center.dy);
    _txt(canvas, 'SPIN\n&\nSIN', 8, const Color(0xFFFFD700), Offset.zero,
        bold: true, center: true, maxW: 36, lineH: 1.2);
    canvas.restore();
  }

  void _txt(Canvas canvas, String text, double size, Color color, Offset offset,
      {bool bold = false, bool shadow = false, bool center = false,
        double? maxW, double lineH = 1.0}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(
        fontSize: size, fontWeight: bold ? FontWeight.w900 : FontWeight.normal,
        color: color, letterSpacing: bold ? 1.2 : 0, height: lineH,
        shadows: shadow ? [Shadow(color: Colors.black.withValues(alpha: 0.8), blurRadius: 4)] : null,
      )),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: maxW ?? 80);
    final origin = center
        ? Offset(offset.dx - tp.width / 2, offset.dy - tp.height / 2)
        : offset;
    tp.paint(canvas, origin);
  }

  Color _lighten(Color c, double a) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + a).clamp(0.0, 1.0)).toColor();
  }

  Color _darken(Color c, double a) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness - a).clamp(0.0, 1.0)).toColor();
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.angle != angle || old.highlightIndex != highlightIndex;
}

// ─── Arrow Painter ───────────────────────────────────────────────────────────

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    canvas.drawPath(Path()..moveTo(cx - 12, 4)..lineTo(cx + 12, 4)..lineTo(cx, 40)..close(),
        Paint()..color = Colors.black.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    final body = Path()..moveTo(cx - 12, 0)..lineTo(cx + 12, 0)..lineTo(cx, 36)..close();
    canvas.drawPath(body, Paint()..shader = LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [const Color(0xFFFF6B6B), const Color(0xFFD32F2F)],
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)));
    canvas.drawPath(body, Paint()..color = Colors.white.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke..strokeWidth = 1.5);
    canvas.drawCircle(Offset(cx, 0), 8, Paint()..shader = RadialGradient(
        colors: [Colors.white.withValues(alpha: 0.8), Colors.transparent])
        .createShader(Rect.fromCircle(center: Offset(cx, 0), radius: 8)));
    canvas.drawCircle(Offset(cx, 0), 8, Paint()..color = const Color(0xFF1A1A35)
        ..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_ArrowPainter _) => false;
}

// ─── Background Painter ──────────────────────────────────────────────────────

class _BackgroundPainter extends CustomPainter {
  final double glowIntensity;
  final WheelSegment? currentSegment;
  _BackgroundPainter({required this.glowIntensity, this.currentSegment});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = const Color(0xFF070712));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..shader = RadialGradient(center: const Alignment(0, -0.7), radius: 0.9,
          colors: [(currentSegment?.glowColor ?? const Color(0xFFFFD700))
              .withValues(alpha: 0.055 * glowIntensity), Colors.transparent],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)));
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.022);
    for (double x = 0; x < size.width; x += 32)
      // ignore: curly_braces_in_flow_control_structures
      for (double y = 0; y < size.height; y += 32) {
        canvas.drawCircle(Offset(x, y), 1.5, dot);
      }
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) =>
      old.glowIntensity != glowIntensity || old.currentSegment != currentSegment;
}

// ─── Confetti ────────────────────────────────────────────────────────────────

class _ConfettiParticle {
  double x, y, vx, vy, size, rotation, rotationSpeed;
  Color color;
  int shape;
  _ConfettiParticle({required this.x, required this.y, required this.vx,
    required this.vy, required this.size, required this.color,
    required this.rotation, required this.rotationSpeed, required this.shape});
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
      final opacity = (1.0 - (progress * 1.4).clamp(0.0, 1.0)).clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + p.rotationSpeed * progress * 20);
      switch (p.shape) {
        case 0: canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), paint); break;
        case 1: canvas.drawCircle(Offset.zero, p.size * 0.5, paint); break;
        default: canvas.drawPath(Path()..moveTo(0, -p.size * 0.5)..lineTo(p.size * 0.5, p.size * 0.5)..lineTo(-p.size * 0.5, p.size * 0.5)..close(), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter _) => true;
}