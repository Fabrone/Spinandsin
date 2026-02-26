import 'dart:math';
import 'package:flutter/material.dart';
import 'player_setup_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _titleController;
  late AnimationController _particleController;
  late AnimationController _glowController;
  late Animation<double> _titleFadeAnim;
  late Animation<Offset> _titleSlideAnim;
  late Animation<double> _subtitleFadeAnim;
  late Animation<double> _glowAnim;
  late Animation<double> _buttonAnim;

  final List<_Particle> _particles = [];
  final Random _random = Random();

  @override
  void initState() {
    super.initState();

    _titleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _titleFadeAnim = CurvedAnimation(
      parent: _titleController,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    );

    _titleSlideAnim = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _titleController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOutCubic),
    ));

    _subtitleFadeAnim = CurvedAnimation(
      parent: _titleController,
      curve: const Interval(0.4, 0.8, curve: Curves.easeOut),
    );

    _glowAnim = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );

    _buttonAnim = CurvedAnimation(
      parent: _titleController,
      curve: const Interval(0.7, 1.0, curve: Curves.elasticOut),
    );

    // Generate particles
    for (int i = 0; i < 60; i++) {
      _particles.add(_Particle(
        x: _random.nextDouble(),
        y: _random.nextDouble(),
        size: _random.nextDouble() * 4 + 1,
        speed: _random.nextDouble() * 0.003 + 0.001,
        opacity: _random.nextDouble() * 0.6 + 0.2,
        color: _random.nextInt(3) == 0
            ? const Color(0xFFFFD700)
            : _random.nextInt(2) == 0
                ? const Color(0xFFFF4136)
                : const Color(0xFF9C27B0),
      ));
    }

    _titleController.forward();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _particleController.dispose();
    _glowController.dispose();
    super.dispose();
  }

  void _goToSetup() {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, _) => const PlayerSetupScreen(),
        transitionsBuilder: (_, animation, _, child) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.05),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: const Color(0xFF070712),
      body: Stack(
        children: [
          // Particle background
          AnimatedBuilder(
            animation: _particleController,
            builder: (context, child) {
              return CustomPaint(
                size: Size(size.width, size.height),
                painter: _ParticlePainter(
                  particles: _particles,
                  progress: _particleController.value,
                ),
              );
            },
          ),

          // Radial gradient overlay
          Container(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -0.2),
                radius: 1.2,
                colors: [
                  Color(0x441A1A3E),
                  Color(0xFF070712),
                ],
              ),
            ),
          ),

          // Glow circle behind title
          AnimatedBuilder(
            animation: _glowAnim,
            builder: (context, child) {
              return Center(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFD700)
                            .withValues(alpha: 0.05 * _glowAnim.value),
                        blurRadius: 120,
                        spreadRadius: 60,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          // Content
          LayoutBuilder(
            builder: (context, constraints) {
              final h = constraints.maxHeight;
              final spacerLg = (h * 0.08).clamp(12.0, 60.0);
              final spacerMd = (h * 0.05).clamp(8.0, 40.0);
              final spacerSm = (h * 0.02).clamp(6.0, 20.0);
              final diceSize = (h * 0.11).clamp(36.0, 70.0);

              return SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: h),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(height: spacerLg),

                        // Dice emoji with bounce
                        AnimatedBuilder(
                          animation: _glowController,
                          builder: (context, child) {
                            return Transform.translate(
                              offset: Offset(0, -6 * _glowAnim.value + 3),
                              child: Text('🎲',
                                  style: TextStyle(fontSize: diceSize)),
                            );
                          },
                        ),

                        SizedBox(height: spacerSm),

                // Main title
                SlideTransition(
                  position: _titleSlideAnim,
                  child: FadeTransition(
                    opacity: _titleFadeAnim,
                    child: ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [
                          Color(0xFFFFD700),
                          Color(0xFFFFF9C4),
                          Color(0xFFFFD700),
                          Color(0xFFFFA000),
                        ],
                        stops: [0.0, 0.3, 0.6, 1.0],
                      ).createShader(bounds),
                      child: const Text(
                        'SPIN & SIN',
                        style: TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 6,
                          fontFamily: 'Georgia',
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // Subtitle
                FadeTransition(
                  opacity: _subtitleFadeAnim,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'A  D I C E Y  A F F A I R',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFFB8860B),
                        letterSpacing: 5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),

                SizedBox(height: spacerSm),

                // Decorative line
                FadeTransition(
                  opacity: _subtitleFadeAnim,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildLineDot(),
                      Container(
                        width: 100,
                        height: 1,
                        color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                      ),
                      _buildLineDot(),
                      const SizedBox(width: 8),
                      const Text(
                        '🍷',
                        style: TextStyle(fontSize: 16),
                      ),
                      const SizedBox(width: 8),
                      _buildLineDot(),
                      Container(
                        width: 100,
                        height: 1,
                        color: const Color(0xFFFFD700).withValues(alpha: 0.4),
                      ),
                      _buildLineDot(),
                    ],
                  ),
                ),

                SizedBox(height: spacerMd),

                // Description
                FadeTransition(
                  opacity: _subtitleFadeAnim,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      'The ultimate party game of spins, dares & liquid courage',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: Colors.white.withValues(alpha: 0.55),
                        height: 1.5,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),

                SizedBox(height: spacerMd),

                // Start button
                ScaleTransition(
                  scale: _buttonAnim,
                  child: GestureDetector(
                    onTap: _goToSetup,
                    child: AnimatedBuilder(
                      animation: _glowAnim,
                      builder: (context, child) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 50, vertical: 18),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFD700), Color(0xFFFFA000)],
                            ),
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFD700)
                                    .withValues(alpha: 0.4 * _glowAnim.value),
                                blurRadius: 30,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Text(
                            'START THE PARTY',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1A1000),
                              letterSpacing: 3,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                SizedBox(height: spacerSm),

                FadeTransition(
                  opacity: _subtitleFadeAnim,
                  child: Text(
                    '18+ • Drink Responsibly',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.25),
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
                  ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLineDot() {
    return Container(
      width: 4,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFFFFD700).withValues(alpha: 0.6),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _Particle {
  double x, y, size, speed, opacity;
  Color color;
  double angle;

  _Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.opacity,
    required this.color,
  }) : angle = Random().nextDouble() * 2 * pi;
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;

  _ParticlePainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final y = (p.y - progress * p.speed * 10) % 1.0;
      final paint = Paint()
        ..color = p.color.withValues(alpha: p.opacity * (0.5 + 0.5 * sin(progress * 2 * pi + p.angle)))
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(p.x * size.width, y * size.height),
        p.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) => true;
}