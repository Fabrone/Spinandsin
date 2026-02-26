import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';  // Added for correct TextStyle import

class SpinWheelGame extends FlameGame with TapCallbacks {
  late WheelComponent wheel;
  late TextComponent actionText;
  late ArrowComponent arrow;
  bool isSpinning = false;

  final List<String> colorOrder = ['yellow', 'red', 'purple', 'blue', 'green', 'black'];
  final Map<String, Color> colorMap = {
    'yellow': Colors.yellow,
    'red': Colors.red,
    'purple': Colors.purple,
    'blue': Colors.blue,
    'green': Colors.green,
    'black': Colors.black,
  };

  final Map<String, List<String>> actions = {
    'yellow': [
      'Chug',
      'Dance',
      'Ladies take a shot',
      'Serenade someone',
      'Never have I ever',
      'Finish lyrics',
    ],
    'red': [
      'Kink?',
      'Everyone takes a shot',
      'Hear me out',
      'Dm a stranger',
      'Describe a wild dream',
      'Whisper Sweet Nothings Intensely',
    ],
    'purple': [
      'Sing (mother tongue)',
      'Singles take a shot',
      'Arm Wrestle',
      'Rock Paper Scissors',
      'Vote who Drinks',
      'Send a Risky Text',
    ],
    'blue': [
      'Truth/Dare/Chug',
      'TikTok Trend',
      'Youngest & Oldest take a shot',
      'Show Last Pic or Screenshot',
      'Catlovers take a shot',
      'Last to arrive take a shot',
    ],
    'green': [
      'Cuffed? Take a shot',
      'Flirt/Chug/Vote',
      'Whistle a song Chorus',
      'Guilty Pleasure?',
      'Lightweight takes a shot',
      'One leg stand (30sec)',
    ],
    'black': [
      'Dog lovers take a shot',
      'Reveal a secret/Chug',
      'Swap Outfit',
      'Gents take a shot',
      'Do an exercise',
      'Cut a writing on your body',  // Updated based on image clarity
    ],
  };

  @override
  Future<void> onLoad() async {
    final center = size / 2;
    final wheelSize = min(size.x, size.y) * 0.8;

    wheel = WheelComponent(
      colors: colorOrder.map((color) => colorMap[color]!).toList(),
      radius: wheelSize / 2,
    )
      ..anchor = Anchor.center
      ..position = center;

    add(wheel);

    // Fixed arrow pointing down to the wheel (at top of wheel)
    arrow = ArrowComponent()
      ..anchor = Anchor.topCenter
      ..position = center - Vector2(0, wheelSize / 2 + 20);

    add(arrow);

    // Center text (does not rotate with wheel)
    add(TextComponent(
      text: 'Spin & Sin',
      position: center,
      anchor: Anchor.center,
      textRenderer: TextPaint(style: TextStyle(color: Colors.white, fontSize: 20)),
    ));

    actionText = TextComponent(
      text: 'Tap to spin!',
      position: Vector2(center.x, size.y - 100),
      anchor: Anchor.center,
      textRenderer: TextPaint(style: TextStyle(color: Colors.black, fontSize: 24)),
    );
    add(actionText);
  }

  @override
  void onTapDown(TapDownEvent event) {
    if (!isSpinning) {
      spin();
    }
  }

  void spin() {
    isSpinning = true;
    actionText.text = 'Spinning...';

    final random = Random();
    final targetIndex = random.nextInt(6);
    final selectedColor = colorOrder[targetIndex].toUpperCase();
    final die = random.nextInt(6) + 1;
    final action = actions[colorOrder[targetIndex]]![die - 1];

    const sectionAngle = 2 * pi / 6;
    final targetAngle = -(targetIndex * sectionAngle + sectionAngle / 2);  // Negative for clockwise rotation alignment
    final fullRotations = random.nextInt(3) + 5;  // 5-7 full spins for excitement
    final totalDelta = -(fullRotations * 2 * pi + targetAngle);  // Clockwise

    wheel.add(
      RotateEffect.by(
        totalDelta,
        EffectController(
          duration: 5 + random.nextDouble() * 3,  // 5-8 seconds
          curve: Curves.easeOutQuart,  // Smooth deceleration
        ),
        onComplete: () {
          isSpinning = false;
          actionText.text = '$selectedColor #$die: $action';
        },
      ),
    );
  }
}

class WheelComponent extends PositionComponent {
  final List<Color> colors;
  final double radius;

  WheelComponent({required this.colors, required this.radius});

  @override
  void render(Canvas canvas) {
    final center = Offset.zero;
    const sectionAngle = 2 * pi / 6;

    for (int i = 0; i < colors.length; i++) {
      final paint = Paint()..color = colors[i];
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * sectionAngle,
        sectionAngle,
        true,
        paint,
      );
    }

    // Inner circle
    canvas.drawCircle(center, radius * 0.2, Paint()..color = Colors.brown);
  }
}

class ArrowComponent extends PositionComponent {
  @override
  void render(Canvas canvas) {
    final paint = Paint()..color = Colors.red;
    final path = Path()
      ..moveTo(-20, 0)
      ..lineTo(20, 0)
      ..lineTo(0, 40)  // Point down
      ..close();
    canvas.drawPath(path, paint);
  }
}