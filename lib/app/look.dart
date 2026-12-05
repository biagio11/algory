import 'package:flutter/material.dart';

/// A colour palette. [hue] is where the main colour sits on the wheel;
/// every themed colour is rotated from the original green to it.
class Palette {
  const Palette(this.id, this.it, this.en, this.hue, {this.mono = false});
  final String id;
  final String it;
  final String en;
  final double hue;
  final bool mono;
}

const double kBaseHue = 139;

const kPalettes = <Palette>[
  Palette('ocean', 'Oceano', 'Ocean', 212),
  Palette('basil', 'Basilico', 'Basil', kBaseHue),
  Palette('mint', 'Menta', 'Mint', 162),
  Palette('cyan', 'Ciano', 'Cyan', 186),
  Palette('violet', 'Viola', 'Violet', 266),
  Palette('magenta', 'Magenta', 'Magenta', 300),
  Palette('amber', 'Ambra', 'Amber', 38),
  Palette('lime', 'Lime', 'Lime', 82),
  Palette('mono', 'Grafite', 'Graphite', kBaseHue, mono: true),
];

/// Everything the user can personalise about how Algory looks.
@immutable
class Look {
  const Look({
    this.palette = 'ocean',
    this.customHue = 200,
    this.pureBlack = false,
    this.corners = 1,
    this.titleFont = 'pixel',
    this.bodyFont = 'sans',
    this.diagramFont = 'sans',
    this.textScale = 1.0,
    this.canvas = 'dots',
    this.blocks = 'classic',
    this.glow = true,
    this.arrow = 'solid',
    this.lineWidth = 'normal',
    this.spacing = 'normal',
    this.blockSize = 'm',
  });

  final String palette; // a Palette id or 'custom'
  final double customHue;
  final bool pureBlack;
  final int corners; // 0 square, 1 soft, 2 round
  final String titleFont; // pixel | term | mono | sans
  final String bodyFont; // mono | sans
  final String diagramFont; // sans | mono | term
  final double textScale;
  final String canvas; // dots | grid | none
  final String blocks; // classic | color | tone
  final bool glow;
  final String arrow; // solid | open | small
  final String lineWidth; // thin | normal | thick
  final String spacing; // compact | normal | wide
  final String blockSize; // s | m | l

  /// Thickness of the connecting lines in the diagram.
  double get lineW => switch (lineWidth) { 'thin' => 1.2, 'thick' => 2.5, _ => 1.7 };

  /// Vertical room between two blocks.
  double get gapY => switch (spacing) { 'compact' => 34.0, 'wide' => 60.0, _ => 46.0 };

  /// Text size in the blocks.
  double get blockText => switch (blockSize) { 's' => 12.5, 'l' => 16.0, _ => 14.0 };

  Palette? get preset {
    for (final p in kPalettes) {
      if (p.id == palette) return p;
    }
    return null;
  }

  double get hue => palette == 'custom' ? customHue : (preset ?? kPalettes.first).hue;
  bool get mono => preset?.mono ?? false;

  /// Moves a colour designed for the base green to the chosen palette.
  Color tone(Color c) {
    if (palette == 'basil') return c;
    final h = HSLColor.fromColor(c);
    if (mono) return h.withSaturation(h.saturation * .08).toColor();
    return h.withHue((h.hue + hue - kBaseHue) % 360).toColor();
  }

  double radius(double r) => switch (corners) {
        0 => 0,
        2 => r * 2.2,
        _ => r,
      };

  BorderRadius br(double r) => BorderRadius.circular(radius(r));

  Look copyWith({
    String? palette,
    double? customHue,
    bool? pureBlack,
    int? corners,
    String? titleFont,
    String? bodyFont,
    String? diagramFont,
    double? textScale,
    String? canvas,
    String? blocks,
    bool? glow,
    String? arrow,
    String? lineWidth,
    String? spacing,
    String? blockSize,
  }) =>
      Look(
        palette: palette ?? this.palette,
        customHue: customHue ?? this.customHue,
        pureBlack: pureBlack ?? this.pureBlack,
        corners: corners ?? this.corners,
        titleFont: titleFont ?? this.titleFont,
        bodyFont: bodyFont ?? this.bodyFont,
        diagramFont: diagramFont ?? this.diagramFont,
        textScale: textScale ?? this.textScale,
        canvas: canvas ?? this.canvas,
        blocks: blocks ?? this.blocks,
        glow: glow ?? this.glow,
        arrow: arrow ?? this.arrow,
        lineWidth: lineWidth ?? this.lineWidth,
        spacing: spacing ?? this.spacing,
        blockSize: blockSize ?? this.blockSize,
      );

  Map<String, Object> toJson() => {
        'p': palette,
        'h': customHue,
        'k': pureBlack,
        'c': corners,
        'tf': titleFont,
        'bf': bodyFont,
        'df': diagramFont,
        'ts': textScale,
        'cv': canvas,
        'bl': blocks,
        'gl': glow,
        'ar': arrow,
        'lw': lineWidth,
        'sp': spacing,
        'bs': blockSize,
      };

  /// Reads saved values, falling back to defaults for anything odd.
  static Look fromJson(Map<String, dynamic> j) {
    const d = Look();
    T pick<T>(String k, T def, bool Function(T v) ok) {
      final v = j[k];
      return (v is T && ok(v)) ? v : def;
    }

    double rd(String k, double def, double lo, double hi) {
      final v = j[k];
      return (v is num && v >= lo && v <= hi) ? v.toDouble() : def;
    }

    final ids = {for (final p in kPalettes) p.id, 'custom'};
    return Look(
      palette: pick<String>('p', d.palette, ids.contains),
      customHue: rd('h', d.customHue, 0, 360),
      pureBlack: pick<bool>('k', d.pureBlack, (_) => true),
      corners: pick<int>('c', d.corners, (v) => v >= 0 && v <= 2),
      titleFont: pick<String>('tf', d.titleFont, const {'pixel', 'term', 'mono', 'sans'}.contains),
      bodyFont: pick<String>('bf', d.bodyFont, const {'mono', 'sans'}.contains),
      diagramFont: pick<String>('df', d.diagramFont, const {'sans', 'mono', 'term'}.contains),
      textScale: rd('ts', d.textScale, .85, 1.35),
      canvas: pick<String>('cv', d.canvas, const {'dots', 'grid', 'none'}.contains),
      blocks: pick<String>('bl', d.blocks, const {'classic', 'color', 'tone'}.contains),
      glow: pick<bool>('gl', d.glow, (_) => true),
      arrow: pick<String>('ar', d.arrow, const {'solid', 'open', 'small'}.contains),
      lineWidth: pick<String>('lw', d.lineWidth, const {'thin', 'normal', 'thick'}.contains),
      spacing: pick<String>('sp', d.spacing, const {'compact', 'normal', 'wide'}.contains),
      blockSize: pick<String>('bs', d.blockSize, const {'s', 'm', 'l'}.contains),
    );
  }

  @override
  bool operator ==(Object other) => other is Look && _mapEq(toJson(), other.toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

bool _mapEq(Map<String, Object> a, Map<String, Object> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

/// The look in use, global like the language so plain helpers can read it.
Look appLook = const Look();
