import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/settings.dart';
import '../../app/theme.dart';

/// 16×16 pixel-art flowchart: a start block, a decision and two branches.
/// The same grid draws the web icons (tool/make_icons.py).
const List<String> kLogoGrid = [
  '................',
  '....oooooooo....',
  '....owwwwwwo....',
  '....oooooooo....',
  '.......aa.......',
  '......oddo......',
  '.....oldddo.....',
  '....oldddddo....',
  '.aaoddddddddoaa.',
  '.a..oddddddo..a.',
  '.a...oddddo...a.',
  '.a....oddo....a.',
  '.a.....oo.....a.',
  'oooo........oooo',
  'owwo........owwo',
  'oooo........oooo',
];

Map<String, Color> logoPalette(bool dark, [Look? look]) {
  final l = look ?? appLook;
  return {
    'o': l.tone(dark ? const Color(0xFF1C7A3A) : const Color(0xFF0A3C1A)),
    'd': l.tone(const Color(0xFF2EAA4A)),
    'l': l.tone(const Color(0xFF8CFF96)),
    'a': l.tone(dark ? const Color(0xFF8CFF96) : const Color(0xFF1E7832)),
    'w': l.tone(dark ? const Color(0xFFD3F8DA) : const Color(0xFFFFFFFF)),
  };
}

class PixelLogo extends StatelessWidget {
  const PixelLogo({super.key, this.size = 32, this.glow = true});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _LogoPainter(logoPalette(context.isDark),
              glow: glow && context.isDark && appLook.glow, glowColor: context.bc.glow),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.pal, {required this.glow, required this.glowColor});
  final Map<String, Color> pal;
  final bool glow;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final px = size.width / 16;
    if (glow) {
      canvas.drawCircle(
          size.center(Offset.zero),
          size.width * .45,
          Paint()
            ..color = glowColor.withAlpha(46)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, max(4, size.width * .18)));
    }
    for (var y = 0; y < 16; y++) {
      final row = kLogoGrid[y];
      for (var x = 0; x < 16; x++) {
        final c = pal[row[x]];
        if (c == null) continue;
        canvas.drawRect(Rect.fromLTWH(x * px, y * px, px + .3, px + .3), Paint()..color = c);
      }
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.pal.toString() != pal.toString() || old.glow != glow;
}

/// Logo with the name, like in the app bar.
class AlgoryLogo extends StatelessWidget {
  const AlgoryLogo({super.key, this.size = 28, this.showName = true});
  final double size;
  final bool showName;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      PixelLogo(size: size),
      if (showName) ...[
        SizedBox(width: size * .35),
        Text('ALGORY',
            style: pixelStyle(size: size * .6, color: cs.primary).copyWith(
              shadows: context.isDark && appLook.glow
                  ? [Shadow(color: context.bc.glow.withAlpha(120), blurRadius: 12)]
                  : null,
            )),
      ],
    ]);
  }
}
