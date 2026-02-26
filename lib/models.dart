import 'package:flutter/material.dart';

class Player {
  final String name;
  final Color color;
  final String emoji;
  int shotsCount;
  int turnsPlayed;
  int actionsCompleted;

  Player({
    required this.name,
    required this.color,
    required this.emoji,
    this.shotsCount = 0,
    this.turnsPlayed = 0,
    this.actionsCompleted = 0,
  });

  String get initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

const List<Color> kPlayerColors = [
  Color(0xFFFF6B6B),
  Color(0xFF4ECDC4),
  Color(0xFFFFE66D),
  Color(0xFFA55EEA),
  Color(0xFFFF9F43),
  Color(0xFF26D0CE),
  Color(0xFFFF4081),
  Color(0xFF69F0AE),
];

const List<String> kPlayerEmojis = [
  '🦅', '🐯', '🦊', '🐺', '🦁', '🦋', '🐲', '🦄',
];

class WheelSegment {
  final String colorName;
  final Color primaryColor;
  final Color glowColor;
  final String sectionEmoji;
  final List<ActionItem> actions;

  const WheelSegment({
    required this.colorName,
    required this.primaryColor,
    required this.glowColor,
    required this.sectionEmoji,
    required this.actions,
  });
}

class ActionItem {
  final String text;
  final String emoji;
  final ActionType type;

  const ActionItem(this.text, this.emoji, [this.type = ActionType.general]);
}

enum ActionType { drink, dare, social, physical, reveal, wildcard, general }

final List<WheelSegment> kWheelSegments = [
  WheelSegment(
    colorName: 'YELLOW',
    primaryColor: const Color(0xFFFFD700),
    glowColor: const Color(0xFFFFD700),
    sectionEmoji: '⭐',
    actions: const [
      ActionItem('Chug!', '🍺', ActionType.drink),
      ActionItem('Dance for 30 seconds!', '🕺', ActionType.physical),
      ActionItem('Ladies take a shot!', '💃', ActionType.drink),
      ActionItem('Serenade someone in the room!', '🎤', ActionType.social),
      ActionItem('Never Have I Ever...', '🤔', ActionType.social),
      ActionItem('Finish the lyrics or drink!', '🎵', ActionType.wildcard),
    ],
  ),
  WheelSegment(
    colorName: 'RED',
    primaryColor: const Color(0xFFE53935),
    glowColor: const Color(0xFFFF5252),
    sectionEmoji: '🔥',
    actions: const [
      ActionItem('Reveal your KINK or drink double!', '🔥', ActionType.reveal),
      ActionItem('Everyone takes a shot!', '🥃', ActionType.drink),
      ActionItem('Hear me out... (share a hot take)', '👂', ActionType.social),
      ActionItem('DM a stranger right now!', '📱', ActionType.dare),
      ActionItem('Describe a wild dream/encounter!', '💭', ActionType.reveal),
      ActionItem('Whisper sweet nothings INTENSELY!', '💋', ActionType.social),
    ],
  ),
  WheelSegment(
    colorName: 'BLUE',
    primaryColor: const Color(0xFF1565C0),
    glowColor: const Color(0xFF42A5F5),
    sectionEmoji: '💎',
    actions: const [
      ActionItem('Dog lovers take a shot!', '🐕', ActionType.drink),
      ActionItem('Reveal a secret or CHUG!', '🤫', ActionType.reveal),
      ActionItem('Swap an outfit item (vote)!', '👗', ActionType.dare),
      ActionItem('Gents take 2 shots!', '👨', ActionType.drink),
      ActionItem('Do an exercise — 20 reps!', '🏋️', ActionType.physical),
      ActionItem('Get a writing on your body!', '✍️', ActionType.dare),
    ],
  ),
  WheelSegment(
    colorName: 'GREEN',
    primaryColor: const Color(0xFF2E7D32),
    glowColor: const Color(0xFF66BB6A),
    sectionEmoji: '🌿',
    actions: const [
      ActionItem('Cuffed? Take a shot!', '💑', ActionType.drink),
      ActionItem('Flirt, Chug, or Vote!', '😏', ActionType.wildcard),
      ActionItem('Whistle a song chorus!', '🎶', ActionType.physical),
      ActionItem('Guilty pleasure confession!', '😈', ActionType.reveal),
      ActionItem('Lightweight takes a shot (vote)!', '🌊', ActionType.drink),
      ActionItem('One leg stand for 30 seconds!', '🦵', ActionType.physical),
    ],
  ),
  WheelSegment(
    colorName: 'BLACK',
    primaryColor: const Color(0xFF263238),
    glowColor: const Color(0xFF90A4AE),
    sectionEmoji: '🖤',
    actions: const [
      ActionItem('Truth / Dare / Chug — your pick!', '🎲', ActionType.wildcard),
      ActionItem('Do a TikTok trend right now!', '📱', ActionType.dare),
      ActionItem('Youngest & oldest take a shot!', '👴👶', ActionType.drink),
      ActionItem('Show your last screenshot!', '📸', ActionType.reveal),
      ActionItem('Cat lovers take a shot!', '🐱', ActionType.drink),
      ActionItem('Last to arrive takes 3 shots!', '⏰', ActionType.drink),
    ],
  ),
  WheelSegment(
    colorName: 'PURPLE',
    primaryColor: const Color(0xFF6A1B9A),
    glowColor: const Color(0xFFCE93D8),
    sectionEmoji: '💜',
    actions: const [
      ActionItem('Sing in your mother tongue!', '🎵', ActionType.physical),
      ActionItem('Singles take 2 shots!', '💔', ActionType.drink),
      ActionItem('Arm wrestle the person next to you!', '💪', ActionType.physical),
      ActionItem('Rock, Paper, Scissors — loser drinks!', '✂️', ActionType.dare),
      ActionItem('Group votes who drinks!', '🗳️', ActionType.social),
      ActionItem('Send a risky text RIGHT NOW!', '📲', ActionType.dare),
    ],
  ),
];