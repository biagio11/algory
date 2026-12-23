/// The flowchart: layout, painting and the canvas (pan, zoom, taps, moving
/// blocks by holding them).
library;

import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../app/settings.dart';
import '../app/theme.dart';
import '../model/program.dart';
import '../platform/io.dart';

enum ShapeKind { terminal, declare, assign, input, output, decision, loop, hexagon, comment, other }

enum PathKind { normal, loopBack, exit }

class DShape {
  DShape(this.rect, this.kind, this.node, this.painter);
  final Rect rect;
  final ShapeKind kind;
  final Node? node;
  final TextPainter painter;
}

class DLine {
  DLine(this.points, {this.arrow = false, this.kind = PathKind.normal});
  final List<Offset> points;
  final bool arrow;
  final PathKind kind;
}

class DLabel {
  DLabel(this.anchor, this.painter, {this.alignRight = false, this.positive = true});
  final Offset anchor;
  final TextPainter painter;
  final bool alignRight;
  final bool positive; // Vero (true) or Falso (false)
}

/// An arrow with its "+" point: a new block goes at position [index] of
/// [list]. The whole arrow, from [top] to [bottom], can be clicked.
class DHot {
  DHot(this.center, this.list, this.index, {required this.top, required this.bottom, required this.arrow});
  final Offset center;
  final double top, bottom;
  final bool arrow; // has an arrow head at the bottom
  final List<Node> list;
  final int index;
}

class _M {
  _M(this.l, this.r, this.h);
  final double l, r, h;
}

ShapeKind kindOf(Node n) => switch (n) {
      DeclareNode() => ShapeKind.declare,
      AssignNode() => ShapeKind.assign,
      InputNode() => ShapeKind.input,
      OutputNode() => ShapeKind.output,
      IfNode() => ShapeKind.decision,
      WhileNode() || DoNode() => ShapeKind.loop,
      ForNode() => ShapeKind.hexagon,
      CommentNode() => ShapeKind.comment,
      CallNode() || UnknownNode() => ShapeKind.other,
    };

/// Text style of the diagram for the chosen font.
TextStyle diagramStyle(Color color, {double? size}) {
  final f = appLook.diagramFont;
  size ??= appLook.blockText;
  return TextStyle(
    fontFamily: switch (f) { 'mono' => kMono, 'term' => kTerm, _ => kSans },
    fontFamilyFallback: kFallback,
    fontSize: size * (f == 'term' ? 1.35 : (f == 'mono' ? .95 : 1)),
    color: color,
    height: f == 'term' ? 1.0 : 1.25,
    fontFeatures: f == 'mono' ? const [FontFeature.disable('calt'), FontFeature.disable('liga')] : null,
  );
}

class DiagramLayout {
  final shapes = <DShape>[];
  final lines = <DLine>[];
  final labels = <DLabel>[];
  final hots = <DHot>[];
  final dots = <Offset>[]; // junctions where two paths meet
  final rects = Map<Node, Rect>.identity();
  final areas = Map<Node, Rect>.identity(); // blocks with everything inside them
  Size size = Size.zero;

  // Room between blocks, from Personalizza.
  final double gap = appLook.gapY;
  late final double top = gap * .48;
  static const margin = 32.0;

  final Color textColor;
  final Color labelColor;
  final _m = Map<Object, _M>.identity();
  final _dims = Map<Node, (Size, TextPainter, ShapeKind)>.identity();

  DiagramLayout(Program p, {required this.textColor, required this.labelColor}) {
    final start = _terminal(tr('Inizio', 'Start'));
    final end = _terminal(tr('Fine', 'End'));
    final m = _seq(p.body);
    final l = math.max(70.0, m.l), r = math.max(70.0, m.r);
    final cx = margin + l;
    final k = appLook.blockText / 14, tw = 110 * k, th = 40 * k;
    var y = margin;
    shapes.add(DShape(Rect.fromLTWH(cx - tw / 2, y, tw, th), ShapeKind.terminal, null, start));
    y += th;
    _placeSeq(p.body, cx, y, true);
    y += m.h;
    shapes.add(DShape(Rect.fromLTWH(cx - tw / 2, y, tw, th), ShapeKind.terminal, null, end));
    y += th + margin;
    size = Size(l + r + margin * 2, y);
  }

  TextStyle get _style => diagramStyle(textColor);

  TextPainter _tp(InlineSpan span, double maxW, {TextAlign align = TextAlign.center}) =>
      TextPainter(text: span, textAlign: align, textDirection: TextDirection.ltr, maxLines: 6, ellipsis: '…')
        ..layout(maxWidth: maxW);

  TextPainter _terminal(String s) => _tp(TextSpan(text: s, style: _style.copyWith(fontWeight: FontWeight.w700)), 100 * appLook.blockText / 14);

  TextPainter _label(String s, Color c) => _tp(
      TextSpan(text: s, style: diagramStyle(c, size: appLook.blockText * .82).copyWith(fontWeight: FontWeight.w700)), 90);

  TextSpan _kw(String kw, String rest) => TextSpan(style: _style, children: [
        TextSpan(text: kw, style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: rest),
      ]);

  (Size, TextPainter, ShapeKind) _shape(Node n) => _dims.putIfAbsent(n, () {
        const maxW = 240.0;
        final kind = kindOf(n);
        switch (n) {
          case DeclareNode():
            final t = _tp(_kw('${tr('Dichiara', 'Declare')} ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 36), math.max(42, t.height + 20)), t, kind);
          case AssignNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style), maxW);
            return (Size(math.max(120, t.width + 32), math.max(42, t.height + 20)), t, kind);
          case InputNode():
            final t = _tp(_kw('${tr('Leggi', 'Input')} ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 56), math.max(42, t.height + 20)), t, kind);
          case OutputNode():
            final t = _tp(_kw('${tr('Scrivi', 'Output')} ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 56), math.max(42, t.height + 20)), t, kind);
          case CommentNode():
            final t = _tp(TextSpan(text: n.text, style: _style.copyWith(fontStyle: FontStyle.italic, fontSize: appLook.blockText * .93)), 260,
                align: TextAlign.left);
            return (Size(math.max(100, t.width + 26), t.height + 18), t, kind);
          case IfNode() || WhileNode() || DoNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style.copyWith(fontWeight: FontWeight.w600)), 200);
            return (Size(math.max(130, t.width * 1.3 + 64), math.max(58, t.height * 1.6 + 30)), t, kind);
          case ForNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style.copyWith(fontWeight: FontWeight.w600)), 220);
            return (Size(math.max(140, t.width + 60), math.max(46, t.height + 24)), t, kind);
          case CallNode() || UnknownNode():
            final t = _tp(_kw(n is CallNode ? '${tr('Chiama', 'Call')} ' : '', blockText(n)), maxW);
            return (Size(math.max(120, t.width + 32), math.max(42, t.height + 20)), t, kind);
        }
      });

  _M _seq(List<Node> list) => _m.putIfAbsent(list, () {
        var l = 24.0, r = 24.0, h = gap;
        for (final n in list) {
          final m = _node(n);
          l = math.max(l, m.l);
          r = math.max(r, m.r);
          h += m.h + gap;
        }
        return _M(l, r, h);
      });

  _M _node(Node n) => _m.putIfAbsent(n, () {
        final (s, _, _) = _shape(n);
        final hw = s.width / 2;
        switch (n) {
          case IfNode():
            final t = _seq(n.thenBody), e = _seq(n.elseBody);
            final xr = math.max(hw + 30, t.l + 30), xl = math.max(hw + 30, e.r + 30);
            return _M(math.max(hw, xl + e.l), math.max(hw, xr + t.r), s.height / 2 + math.max(t.h, e.h) + 8);
          case WhileNode() || ForNode():
            final b = _seq(childLists(n).first);
            final xl = math.max(hw, b.l) + 30, xr = math.max(hw, b.r) + 30;
            return _M(xl + 6, xr + 6, top + s.height + b.h + 26);
          case DoNode():
            final b = _seq(n.body);
            final xl = math.max(hw, b.l) + 30;
            return _M(xl + 6, math.max(hw, b.r) + 6, top + b.h + s.height);
          default:
            return _M(hw, hw, s.height);
        }
      });

  static bool _arrowIntoTop(Node n) => n is! WhileNode && n is! ForNode && n is! DoNode;

  void _placeSeq(List<Node> list, double cx, double y, bool arrowAtEnd) {
    for (var i = 0; i <= list.length; i++) {
      final arrow = i < list.length ? _arrowIntoTop(list[i]) : arrowAtEnd;
      lines.add(DLine([Offset(cx, y), Offset(cx, y + gap)], arrow: arrow));
      hots.add(DHot(Offset(cx, y + gap / 2 - (arrow ? 3 : 0)), list, i, top: y, bottom: y + gap, arrow: arrow));
      y += gap;
      if (i < list.length) {
        _placeNode(list[i], cx, y);
        final m = _node(list[i]);
        areas[list[i]] = Rect.fromLTRB(cx - m.l, y, cx + m.r, y + m.h);
        y += m.h;
      }
    }
  }

  void _addShape(Node n, Rect r) {
    final (_, tp, kind) = _shape(n);
    shapes.add(DShape(r, kind, n, tp));
    rects[n] = r;
  }

  void _yesNo(Offset yes, Offset no, {bool yesRight = false, bool noRight = false, String? yesText, String? noText}) {
    labels.add(DLabel(yes, _label(yesText ?? tr('Vero', 'True'), labelColor), alignRight: yesRight));
    labels.add(DLabel(no, _label(noText ?? tr('Falso', 'False'), labelColor), alignRight: noRight, positive: false));
  }

  void _placeNode(Node n, double cx, double y) {
    final (s, _, _) = _shape(n);
    final w = s.width, h = s.height, hw = w / 2;
    switch (n) {
      case IfNode():
        _addShape(n, Rect.fromLTWH(cx - hw, y, w, h));
        final t = _seq(n.thenBody), e = _seq(n.elseBody);
        final xr = math.max(hw + 30, t.l + 30), xl = math.max(hw + 30, e.r + 30);
        final vy = y + h / 2;
        final bottom = vy + math.max(t.h, e.h);
        lines.add(DLine([Offset(cx + hw, vy), Offset(cx + xr, vy)]));
        lines.add(DLine([Offset(cx - hw, vy), Offset(cx - xl, vy)]));
        _placeSeq(n.thenBody, cx + xr, vy, false);
        _placeSeq(n.elseBody, cx - xl, vy, false);
        if (t.h < e.h) lines.add(DLine([Offset(cx + xr, vy + t.h), Offset(cx + xr, bottom)]));
        if (e.h < t.h) lines.add(DLine([Offset(cx - xl, vy + e.h), Offset(cx - xl, bottom)]));
        lines.add(DLine([Offset(cx - xl, bottom), Offset(cx, bottom)], arrow: true));
        lines.add(DLine([Offset(cx + xr, bottom), Offset(cx, bottom)], arrow: true));
        lines.add(DLine([Offset(cx, bottom), Offset(cx, bottom + 8)]));
        dots.add(Offset(cx, bottom));
        _yesNo(Offset(cx + hw + 8, vy - 20), Offset(cx - hw - 8, vy - 20), noRight: true);
      case WhileNode() || ForNode():
        final body = childLists(n).first;
        final b = _seq(body);
        final xl = math.max(hw, b.l) + 30, xr = math.max(hw, b.r) + 30;
        final join = y + top / 2;
        lines.add(DLine([Offset(cx, y), Offset(cx, y + top)], arrow: true));
        dots.add(Offset(cx, join));
        _addShape(n, Rect.fromLTWH(cx - hw, y + top, w, h));
        final vy = y + top + h / 2;
        final bodyTop = y + top + h;
        _placeSeq(body, cx, bodyTop, false);
        final bodyEnd = bodyTop + b.h;
        final exitY = bodyEnd + 26;
        // Back to the condition (coloured like the loop, arrows upwards).
        lines.add(DLine([
          Offset(cx, bodyEnd),
          Offset(cx, bodyEnd + 8),
          Offset(cx - xl, bodyEnd + 8),
          Offset(cx - xl, join),
          Offset(cx, join),
        ], arrow: true, kind: PathKind.loopBack));
        // Out of the loop when the condition is false.
        lines.add(DLine(
            [Offset(cx + hw, vy), Offset(cx + xr, vy), Offset(cx + xr, exitY), Offset(cx, exitY)],
            arrow: true, kind: PathKind.exit));
        dots.add(Offset(cx, exitY));
        final isFor = n is ForNode;
        _yesNo(Offset(cx + 10, bodyTop + 3), Offset(cx + hw + 8, vy - 20),
            yesText: isFor ? tr('Ripeti', 'Loop') : null, noText: isFor ? tr('Fine', 'Done') : null);
      case DoNode():
        final b = _seq(n.body);
        final xl = math.max(hw, b.l) + 30;
        final join = y + top / 2;
        lines.add(DLine([Offset(cx, y), Offset(cx, y + top)]));
        dots.add(Offset(cx, join));
        _placeSeq(n.body, cx, y + top, true);
        final dy = y + top + b.h;
        _addShape(n, Rect.fromLTWH(cx - hw, dy, w, h));
        final vy = dy + h / 2;
        lines.add(DLine([
          Offset(cx - hw, vy),
          Offset(cx - xl, vy),
          Offset(cx - xl, join),
          Offset(cx, join),
        ], arrow: true, kind: PathKind.loopBack));
        _yesNo(Offset(cx - hw - 8, vy - 20), Offset(cx + 10, dy + h + 3), yesRight: true);
      default:
        _addShape(n, Rect.fromLTWH(cx - hw, y, w, h));
    }
  }

  DHot? hotAt(Offset p, double radius, {bool Function(DHot h)? where}) {
    DHot? best;
    var bd = radius;
    for (final h in hots) {
      if (where != null && !where(h)) continue;
      var d = (h.center - p).distance;
      // Anywhere along the arrow counts, not only the "+".
      if (p.dy >= h.top && p.dy <= h.bottom) d = math.min(d, (h.center.dx - p.dx).abs());
      if (d < bd) {
        bd = d;
        best = h;
      }
    }
    return best;
  }

  /// The area taken by [nodes], blocks one after the other.
  Rect? areaOf(List<Node> nodes) {
    Rect? r;
    for (final n in nodes) {
      final a = areas[n];
      if (a != null) r = r == null ? a : r.expandToInclude(a);
    }
    return r?.inflate(9);
  }

  Node? nodeAt(Offset p) {
    for (final s in shapes.reversed) {
      if (s.node != null && s.rect.inflate(3).contains(p)) return s.node;
    }
    return null;
  }
}

/// Colours of the blocks: one colour per kind, or the palette's colours.
class BlockColors {
  static const _hues = {
    ShapeKind.terminal: 150.0,
    ShapeKind.declare: 232.0,
    ShapeKind.assign: 32.0,
    ShapeKind.input: 174.0,
    ShapeKind.output: 205.0,
    ShapeKind.decision: 336.0,
    ShapeKind.loop: 280.0,
    ShapeKind.hexagon: 280.0,
  };

  /// "Classic" pastel colours, the ones students know from Flowgorithm.
  static const _classic = {
    ShapeKind.terminal: (Color(0xFFEEE2FF), Color(0xFF8E78AA)),
    ShapeKind.declare: (Color(0xFFFFFFD6), Color(0xFF9A9A60)),
    ShapeKind.assign: (Color(0xFFFFFFD6), Color(0xFF9A9A60)),
    ShapeKind.input: (Color(0xFFD2E8FF), Color(0xFF6E8EB0)),
    ShapeKind.output: (Color(0xFFD9FFD9), Color(0xFF6B9F6B)),
    ShapeKind.decision: (Color(0xFFFFDADA), Color(0xFFA87575)),
    ShapeKind.loop: (Color(0xFFFFE2B5), Color(0xFFA8885A)),
    ShapeKind.hexagon: (Color(0xFFFFF0B3), Color(0xFFA8975A)),
    ShapeKind.comment: (Color(0xFFFFFFFF), Color(0xFF777777)),
    ShapeKind.other: (Color(0xFFEEEEEE), Color(0xFF888888)),
  };

  static bool get classic => appLook.blocks == 'classic';

  /// Text inside the blocks: dark on the pastel colours.
  static Color text(ColorScheme cs) => classic ? const Color(0xFF2B2B2B) : cs.onSurface;

  static Color stroke(ShapeKind k, ColorScheme cs) {
    final dark = cs.brightness == Brightness.dark;
    if (classic) return _classic[k]!.$2;
    if (k == ShapeKind.comment) return cs.onSurfaceVariant;
    if (appLook.blocks == 'tone' || appLook.mono) {
      return switch (k) {
        ShapeKind.decision || ShapeKind.loop || ShapeKind.hexagon => cs.tertiary,
        ShapeKind.input || ShapeKind.output => cs.secondary,
        ShapeKind.other => cs.outline,
        _ => cs.primary,
      };
    }
    final h = _hues[k];
    if (h == null) return cs.outline;
    return HSLColor.fromAHSL(1, h, dark ? .72 : .62, dark ? .64 : .42).toColor();
  }

  static (Color fill, Color stroke) of(ShapeKind k, ColorScheme cs) {
    if (classic) return _classic[k]!;
    final s = stroke(k, cs);
    final dark = cs.brightness == Brightness.dark;
    final fill = dark ? Color.lerp(cs.surface, s, .2)! : Color.lerp(Colors.white, s, .12)!;
    return (fill, s);
  }
}

Path shapePath(ShapeKind k, Rect r, {double corner = 6}) {
  switch (k) {
    case ShapeKind.terminal:
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(appLook.corners == 0 ? 6 : r.height / 2)));
    case ShapeKind.input || ShapeKind.output:
      final s = math.min(14.0, r.height * .34);
      return Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right - s, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..close();
    case ShapeKind.decision || ShapeKind.loop:
      return Path()
        ..moveTo(r.center.dx, r.top)
        ..lineTo(r.right, r.center.dy)
        ..lineTo(r.center.dx, r.bottom)
        ..lineTo(r.left, r.center.dy)
        ..close();
    case ShapeKind.hexagon:
      final s = math.min(16.0, r.height * .36);
      return Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.right - s, r.top)
        ..lineTo(r.right, r.center.dy)
        ..lineTo(r.right - s, r.bottom)
        ..lineTo(r.left + s, r.bottom)
        ..lineTo(r.left, r.center.dy)
        ..close();
    case ShapeKind.declare:
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(appLook.radius(corner * .6))));
    default:
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(appLook.radius(corner))));
  }
}

/// The outline of a comment.
void drawDashed(Canvas c, Path p, Paint paint) {
  for (final m in p.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      c.drawPath(m.extractPath(d, math.min(d + 6, m.length)), paint);
      d += 10;
    }
  }
}

/// Paints the whole diagram, already moved and zoomed by the canvas.
class DiagramPainter extends CustomPainter {
  DiagramPainter({
    required this.layout,
    required this.cs,
    required this.xf,
    required this.showHots,
    this.current,
    this.error,
    this.hoverHot,
    this.activeNode,
    this.selection = const [],
    this.drag = const [],
    this.dragPos,
    this.dropHot,
    required this.pattern,
  }) : super(repaint: xf);

  final DiagramLayout layout;
  final ColorScheme cs;
  final ValueNotifier<(double, Offset)> xf;
  final bool showHots;
  final Node? current;
  final Node? error;
  final DHot? hoverHot;
  final Node? activeNode; // its menu is open
  final List<Node> selection;
  final List<Node> drag; // the blocks being moved
  final Offset? dragPos;
  final DHot? dropHot;
  final String pattern;

  @override
  void paint(Canvas canvas, Size size) {
    final (s, o) = xf.value;
    canvas.clipRect(Offset.zero & size);
    _pattern(canvas, size, s, o);
    canvas.translate(o.dx, o.dy);
    canvas.scale(s);

    final area = layout.areaOf(selection);
    if (area != null) {
      final rr = RRect.fromRectAndRadius(area, Radius.circular(appLook.radius(10)));
      canvas.drawRRect(rr, Paint()..color = cs.primary.withValues(alpha: .13));
      canvas.drawRRect(
          rr,
          Paint()
            ..color = cs.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }

    final lineColor = cs.onSurfaceVariant.withValues(alpha: .85);
    final loopColor = BlockColors.stroke(ShapeKind.loop, cs);
    for (final l in layout.lines) {
      final c = l.kind == PathKind.loopBack ? loopColor : lineColor;
      final lp = Paint()
        ..color = c
        ..strokeWidth = appLook.lineW + (l.kind == PathKind.loopBack ? .5 : 0)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final path = Path()..moveTo(l.points.first.dx, l.points.first.dy);
      for (final p in l.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, lp);
      if (l.arrow && l.points.length >= 2) _arrow(canvas, l.points[l.points.length - 2], l.points.last, c);
      if (l.kind == PathKind.loopBack) {
        // A middle arrow on the longest segment shows which way it goes.
        var best = 0, len = 0.0;
        for (var i = 0; i + 1 < l.points.length; i++) {
          final d = (l.points[i + 1] - l.points[i]).distance;
          if (d > len) {
            len = d;
            best = i;
          }
        }
        if (len > 40) {
          final a = l.points[best], b = l.points[best + 1];
          final mid = Offset.lerp(a, b, .5)!;
          _arrow(canvas, a, mid + (b - a) / (b - a).distance * 5, c);
        }
      }
    }
    final dp = Paint()..color = lineColor;
    for (final d in layout.dots) {
      canvas.drawCircle(d, 2.4 + appLook.lineW * .7, dp);
    }

    for (final sh in layout.shapes) {
      final (fill, stroke) = BlockColors.of(sh.kind, cs);
      final path = shapePath(sh.kind, sh.rect);
      final isErr = sh.node != null && identical(sh.node, error);
      final isCur = sh.node != null && identical(sh.node, current) && !isErr;
      final isDrag = sh.node != null && drag.any((d) => _inside(sh.node!, d));
      final isOpen = sh.node != null && identical(sh.node, activeNode);
      final accent = isErr ? cs.error : cs.primary;
      if ((isCur || isErr) && appLook.glow) {
        canvas.drawPath(
            path,
            Paint()
              ..color = accent.withValues(alpha: .45)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 12
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      }
      final f = isCur ? Color.lerp(fill, cs.primary, .4)! : (isErr ? Color.lerp(fill, cs.error, .3)! : fill);
      canvas.saveLayer(sh.rect.inflate(20), Paint()..color = Colors.white.withValues(alpha: isDrag ? .35 : 1));
      canvas.drawPath(path, Paint()..color = f);
      final sp = Paint()
        ..color = isCur || isErr || isOpen ? accent : stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = isCur || isErr || isOpen ? 3.2 : 1.8;
      if (sh.kind == ShapeKind.comment) {
        drawDashed(canvas, path, sp);
      } else {
        canvas.drawPath(path, sp);
      }
      if (sh.kind == ShapeKind.declare) {
        canvas.drawLine(Offset(sh.rect.left + 8, sh.rect.top + 1), Offset(sh.rect.left + 8, sh.rect.bottom - 1), sp..strokeWidth = 1.4);
      }
      final tp = sh.painter;
      final dx = sh.kind == ShapeKind.comment ? sh.rect.left + 13 : sh.rect.center.dx - tp.width / 2 + (sh.kind == ShapeKind.declare ? 4 : 0);
      tp.paint(canvas, Offset(dx, sh.rect.center.dy - tp.height / 2));
      canvas.restore();
    }

    for (final l in layout.labels) {
      final tp = l.painter;
      final w = tp.width + 12, h = tp.height + 4;
      final left = l.alignRight ? l.anchor.dx - w : l.anchor.dx;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(left, l.anchor.dy, w, h), Radius.circular(appLook.radius(4) + 2));
      final c = l.positive ? const Color(0xFF2EAA5A) : const Color(0xFFD9466A);
      canvas.drawRRect(r, Paint()..color = Color.lerp(cs.surface, c, cs.brightness == Brightness.dark ? .25 : .14)!);
      canvas.drawRRect(
          r,
          Paint()
            ..color = c.withValues(alpha: .7)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
      tp.paint(canvas, Offset(left + 6, l.anchor.dy + 2));
    }

    if (showHots) {
      for (final h in layout.hots) {
        final drop = identical(h, dropHot);
        final hover = identical(h, hoverHot) || drop;
        final r = drop ? 13.0 : (hover ? 11.0 : 8.5);
        if (drag.isNotEmpty && !drop) {
          canvas.drawCircle(h.center, 5, Paint()..color = cs.primary.withValues(alpha: .5));
          continue;
        }
        if (hover) {
          // The whole arrow lights up: that is where the block goes.
          final a = Offset(h.center.dx, h.top + 1), b = Offset(h.center.dx, h.bottom);
          canvas.drawLine(
              a,
              b - Offset(0, h.arrow ? 5 : 1),
              Paint()
                ..color = cs.primary
                ..strokeWidth = appLook.lineW + 1.6
                ..strokeCap = StrokeCap.round);
          if (h.arrow) _arrow(canvas, a, b, cs.primary);
        }
        if (drop) {
          canvas.drawCircle(
              h.center,
              r + 6,
              Paint()
                ..color = cs.primary.withValues(alpha: .35)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
        }
        canvas.drawCircle(h.center, r, Paint()..color = hover ? cs.primary : cs.primary.withValues(alpha: .8));
        final pp = Paint()
          ..color = cs.onPrimary
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        final a = r * .48;
        canvas.drawLine(h.center - Offset(a, 0), h.center + Offset(a, 0), pp);
        canvas.drawLine(h.center - Offset(0, a), h.center + Offset(0, a), pp);
      }
    }

    // The blocks being moved follow the finger: the first one, with how many
    // there are.
    final dn = drag.firstOrNull, dpos = dragPos;
    if (dn != null && dpos != null) {
      final r = layout.rects[dn];
      if (r != null) {
        final kind = kindOf(dn);
        final (fill, stroke) = BlockColors.of(kind, cs);
        final moved = r.shift(dpos - r.center);
        final path = shapePath(kind, moved);
        if (drag.length > 1) {
          final under = path.shift(const Offset(7, 7));
          canvas.drawPath(under, Paint()..color = fill);
          canvas.drawPath(
              under,
              Paint()
                ..color = stroke
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.8);
        }
        canvas.drawShadow(path, Colors.black, 8, false);
        canvas.drawPath(path, Paint()..color = fill);
        canvas.drawPath(
            path,
            Paint()
              ..color = stroke
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.4);
        final sh = layout.shapes.firstWhere((x) => identical(x.node, dn));
        sh.painter.paint(canvas, moved.center - Offset(sh.painter.width / 2, sh.painter.height / 2));
        if (drag.length > 1) {
          final tp = TextPainter(
            text: TextSpan(
                text: '${drag.length}',
                style: TextStyle(fontFamily: kSans, fontSize: 13, fontWeight: FontWeight.w700, color: cs.onPrimary)),
            textDirection: TextDirection.ltr,
          )..layout();
          canvas.drawCircle(moved.topRight, 12, Paint()..color = cs.primary);
          tp.paint(canvas, moved.topRight - Offset(tp.width / 2, tp.height / 2));
        }
      }
    }
  }

  void _pattern(Canvas canvas, Size size, double s, Offset o) {
    if (pattern == 'none') return;
    var step = 24.0;
    while (step * s < 14) {
      step *= 2;
    }
    final c = cs.onSurfaceVariant.withValues(alpha: cs.brightness == Brightness.dark ? .13 : .16);
    final p = Paint()
      ..color = c
      ..strokeWidth = 1;
    final sx = (-o.dx / s / step).floor() * step, sy = (-o.dy / s / step).floor() * step;
    final ex = (size.width - o.dx) / s, ey = (size.height - o.dy) / s;
    if (pattern == 'grid') {
      for (var x = sx; x <= ex; x += step) {
        final px = x * s + o.dx;
        canvas.drawLine(Offset(px, 0), Offset(px, size.height), p);
      }
      for (var y = sy; y <= ey; y += step) {
        final py = y * s + o.dy;
        canvas.drawLine(Offset(0, py), Offset(size.width, py), p);
      }
    } else {
      final pts = <Offset>[];
      for (var x = sx; x <= ex; x += step) {
        for (var y = sy; y <= ey; y += step) {
          pts.add(Offset(x * s + o.dx, y * s + o.dy));
        }
      }
      canvas.drawPoints(
          PointMode.points,
          pts,
          p
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round);
    }
  }

  /// The arrow head at [b], pointing from [a]. Its style and size follow
  /// Personalizza; the tip stops just short of the block border.
  void _arrow(Canvas canvas, Offset a, Offset b, Color c) {
    final d = b - a;
    if (d.distance == 0) return;
    final dir = d / d.distance;
    final n = Offset(-dir.dy, dir.dx);
    final w = appLook.lineW;
    final tip = b - dir * (w * .5);
    final (len, half) = switch (appLook.arrow) {
      'small' => (5.5 + w * 1.5, 2.8 + w * .8),
      'open' => (6.5 + w * 1.8, 4.0 + w),
      _ => (7.5 + w * 1.8, 3.6 + w),
    };
    final l = tip - dir * len + n * half, r = tip - dir * len - n * half;
    if (appLook.arrow == 'open') {
      canvas.drawPath(
          Path()
            ..moveTo(l.dx, l.dy)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(r.dx, r.dy),
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = w + .3
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round);
      return;
    }
    // A slightly swept back head, filled and with rounded corners.
    final back = tip - dir * (len * .78);
    final head = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(l.dx, l.dy)
      ..lineTo(back.dx, back.dy)
      ..lineTo(r.dx, r.dy)
      ..close();
    canvas.drawPath(head, Paint()..color = c);
    canvas.drawPath(
        head,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(DiagramPainter old) =>
      old.layout != layout ||
      old.current != current ||
      old.error != error ||
      old.showHots != showHots ||
      old.hoverHot != hoverHot ||
      old.activeNode != activeNode ||
      !listEquals(old.selection, selection) ||
      old.drag != drag ||
      old.dragPos != dragPos ||
      old.dropHot != dropHot ||
      old.cs != cs ||
      old.pattern != pattern;
}

/// True if [n] is [root] or inside it.
bool _inside(Node n, Node root) {
  if (identical(n, root)) return true;
  for (final l in childLists(root)) {
    for (final c in l) {
      if (_inside(n, c)) return true;
    }
  }
  return false;
}

/// True if [list] belongs to [root] or to a block inside it.
bool listInside(List<Node> list, Node root) {
  for (final l in childLists(root)) {
    if (identical(l, list)) return true;
    for (final c in l) {
      if (listInside(list, c)) return true;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------

/// The canvas: drag to move, pinch or Ctrl + wheel to zoom, wheel to scroll.
/// Movement stops at the edges of the diagram, so it never gets lost.
class DiagramView extends StatefulWidget {
  const DiagramView({
    super.key,
    required this.program,
    required this.version,
    required this.viewKey,
    required this.editable,
    required this.onTapHot,
    required this.onTapNode,
    required this.onMove,
    required this.onTapEmpty,
    required this.onHold,
    this.selection = const [],
    this.current,
    this.error,
  });

  final Program program;
  final int version;
  final int viewKey;
  final bool editable;

  /// Taps on an arrow or a block, with its place on the screen: it stays
  /// highlighted until the future ends (the menu is closed).
  final Future<void> Function(DHot hot, Rect at) onTapHot;
  final Future<void> Function(Node node, Rect at) onTapNode;
  final void Function(List<Node> nodes, DHot hot) onMove;
  final VoidCallback onTapEmpty;
  final void Function(Node node) onHold; // held and let go without moving it

  /// Blocks chosen together. While there are any, the "+" are hidden.
  final List<Node> selection;
  final Node? current;
  final Node? error;

  @override
  State<DiagramView> createState() => DiagramViewState();
}

class DiagramViewState extends State<DiagramView> with TickerProviderStateMixin {
  static const minScale = .35, maxScale = 2.5, edge = 48.0;

  final _xf = ValueNotifier<(double, Offset)>((1, Offset.zero));
  double get _s => _xf.value.$1;
  Offset get _o => _xf.value.$2;

  DiagramLayout? _layout;
  Object? _key;
  Size _vp = Size.zero;
  int? _lastViewKey;
  Node? _followed;

  // gestures
  double _s0 = 1;
  Offset _o0 = Offset.zero, _f0 = Offset.zero;
  Ticker? _fling;
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  (double, Offset)? _from, _to;

  DHot? _hoverHot;
  bool _hoverAny = false;
  DHot? _openHot;
  Node? _openNode;
  List<Node> _drag = const [];
  Offset? _dragPos;
  Offset _down = Offset.zero, _dragFrom = Offset.zero;
  bool _dragMoved = false;
  DHot? _dropHot;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final f = _from, t = _to;
      if (f == null || t == null) return;
      final k = Curves.easeOutCubic.transform(_anim.value);
      final s = f.$1 + (t.$1 - f.$1) * k;
      _xf.value = (s, Offset.lerp(f.$2, t.$2, k)!);
    });
  }

  @override
  void dispose() {
    blockBrowserMenu(false);
    _fling?.dispose();
    _anim.dispose();
    _xf.dispose();
    super.dispose();
  }

  DiagramLayout _get(ColorScheme cs) {
    final key = (widget.version, cs, appLook, AppSettings.instance.lang);
    if (_layout == null || _key != key) {
      _layout = DiagramLayout(widget.program, textColor: BlockColors.text(cs), labelColor: cs.onSurface);
      _key = key;
    }
    return _layout!;
  }

  Offset _clamp(Offset o, double s) {
    final l = _layout;
    if (l == null || _vp.isEmpty) return o;
    final w = l.size.width * s, h = l.size.height * s;
    double axis(double v, double content, double view, {required bool center}) {
      final lo = view - content - edge, hi = edge;
      if (content + edge * 2 <= view || lo > hi) return center ? (view - content) / 2 : 0;
      return v.clamp(lo, hi);
    }

    return Offset(axis(o.dx, w, _vp.width, center: true), axis(o.dy, h, _vp.height, center: false));
  }

  void _set(double s, Offset o) => _xf.value = (s, _clamp(o, s));

  void _stopMotion() {
    _fling?.stop();
    _anim.stop();
  }

  void _animateTo(double s, Offset o) {
    _stopMotion();
    _from = _xf.value;
    _to = (s, _clamp(o, s));
    _anim.forward(from: 0);
  }

  /// Zooms around the middle of the view (or [at]).
  void zoom(double factor, {Offset? at, bool animate = true}) {
    final c = at ?? Offset(_vp.width / 2, _vp.height / 2);
    final s = (_s * factor).clamp(minScale, maxScale);
    final scene = (c - _o) / _s;
    final o = c - scene * s;
    animate ? _animateTo(s, o) : _set(s, o);
  }

  double _fitScale() {
    final l = _layout;
    if (l == null || _vp.isEmpty) return 1;
    return math.min(1.0, (_vp.width - 16) / l.size.width).clamp(.6, 1.0).toDouble();
  }

  /// The whole width of the diagram in view (not smaller than 60%).
  void fit() => _animateTo(_fitScale(), _start(_fitScale()));

  /// Start position: the middle column in the middle, the top in view.
  Offset _start(double s) => Offset((_vp.width - (_layout?.size.width ?? 0) * s) / 2, 0);

  void _follow(Rect r) {
    // The block stays in the upper part, above the question card and the
    // panels at the bottom.
    final view = Rect.fromLTRB(24, 24, _vp.width - 24, _vp.height * .62);
    final onScreen = Rect.fromPoints(r.topLeft * _s + _o, r.bottomRight * _s + _o);
    if (view.contains(onScreen.topLeft) && view.contains(onScreen.bottomRight)) return;
    final target = Offset(_vp.width / 2, _vp.height * .3) - r.center * _s;
    _animateTo(_s, target);
  }

  Offset _scene(Offset local) => (local - _o) / _s;

  void _onScaleStart(ScaleStartDetails d) {
    _stopMotion();
    _s0 = _s;
    _o0 = _o;
    _f0 = d.localFocalPoint;
    // With the mouse a block is dragged right away, without holding it.
    // The block is the one under the button press: a quick movement may
    // already be far from it.
    if (d.kind == PointerDeviceKind.mouse && d.pointerCount == 1 && _dragStart(_down)) _dragUpdate(d.localFocalPoint);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (_drag.isNotEmpty) {
      _dragUpdate(d.localFocalPoint);
      return;
    }
    final s = (_s0 * d.scale).clamp(minScale, maxScale);
    final scene = (_f0 - _o0) / _s0;
    _set(s, d.localFocalPoint - scene * s);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_drag.isNotEmpty) {
      _dragEnd();
      return;
    }
    final v = d.velocity.pixelsPerSecond;
    if (d.pointerCount > 1 || v.distance < 120) return;
    final sx = FrictionSimulation(.08, _o.dx, v.dx), sy = FrictionSimulation(.08, _o.dy, v.dy);
    final s = _s;
    _fling?.dispose();
    _fling = createTicker((elapsed) {
      final t = elapsed.inMicroseconds / 1e6;
      final before = _o;
      _set(s, Offset(sx.x(t), sy.x(t)));
      if ((sx.isDone(t) && sy.isDone(t)) || (t > .05 && (_o - before).distance < .05)) _fling?.stop();
    })
      ..start();
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (ev) {
      final se = ev as PointerScrollEvent;
      _stopMotion();
      if (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) {
        zoom(math.exp(-se.scrollDelta.dy / 400), at: se.localPosition, animate: false);
      } else {
        final d = HardwareKeyboard.instance.isShiftPressed ? Offset(se.scrollDelta.dy, se.scrollDelta.dx) : se.scrollDelta;
        _set(_s, _o - d);
      }
    });
  }

  double get _hotRadius => math.max(16, 26 / _s);

  bool get _hotsOn => widget.editable && widget.selection.isEmpty;

  /// What is at [p]: a block, or else the arrow near it. The arrows are easy
  /// to hit even when the diagram is small, but never take taps from a block.
  (DHot?, Node?) _hit(Offset p) {
    final n = _layout!.nodeAt(p);
    if (n != null || !_hotsOn) return (null, n);
    return (_layout!.hotAt(p, _hotRadius), null);
  }

  /// The place on the screen of [r], a rectangle of the diagram, without the
  /// parts scrolled out of view.
  Rect _onScreen(Rect r) {
    final box = context.findRenderObject()! as RenderBox;
    final v = Rect.fromPoints(r.topLeft * _s + _o, r.bottomRight * _s + _o);
    double x(double a) => a.clamp(0.0, _vp.width);
    double y(double a) => a.clamp(0.0, _vp.height);
    return Rect.fromLTRB(x(v.left), y(v.top), x(v.right), y(v.bottom)).shift(box.localToGlobal(Offset.zero));
  }

  Future<void> _tap(Offset local) async {
    final l = _layout!;
    final (h, n) = _hit(_scene(local));
    if (h == null && n == null) {
      widget.onTapEmpty();
      return;
    }
    setState(() {
      _openHot = h;
      _openNode = widget.editable && widget.selection.isEmpty ? n : null;
    });
    try {
      if (h != null) {
        await widget.onTapHot(h, _onScreen(Rect.fromCircle(center: h.center, radius: 11)));
      } else {
        await widget.onTapNode(n!, _onScreen(l.rects[n]!));
      }
    } finally {
      if (mounted) {
        setState(() {
          _openHot = null;
          _openNode = null;
        });
      }
    }
  }

  // Moving blocks: hold one (or just drag it, with the mouse) and let it go
  // on a "+". From the selected area all the selected blocks move together.
  bool _dragStart(Offset local) {
    if (!widget.editable) return false;
    final l = _layout!;
    final p = _scene(local);
    final sel = widget.selection;
    final n = l.nodeAt(p);
    final nodes = (l.areaOf(sel)?.contains(p) ?? false) ? sel : [?n];
    if (nodes.isEmpty) return false;
    _stopMotion();
    setState(() {
      _drag = nodes;
      _dragPos = p;
      _dragFrom = local;
      _dragMoved = false;
    });
    return true;
  }

  void _dragEnd({bool held = false}) {
    final nodes = _drag, h = _dropHot;
    final still = !_dragMoved;
    setState(() {
      _drag = const [];
      _dragPos = null;
      _dropHot = null;
    });
    if (still) {
      final n = held ? _layout!.nodeAt(_scene(_dragFrom)) : null;
      // Without holding, it was a click with a hand that trembles.
      n != null ? widget.onHold(n) : _tap(_dragFrom);
    } else if (h != null) {
      widget.onMove(nodes, h);
    }
  }

  bool _canDrop(DHot h) {
    if (_drag.isEmpty || _drag.any((n) => listInside(h.list, n))) return false;
    final i = h.list.indexWhere((x) => identical(x, _drag.first));
    return !(i >= 0 && h.index >= i && h.index <= i + _drag.length);
  }

  void _dragUpdate(Offset local) {
    if (!_dragMoved && (local - _dragFrom).distance < 6) return;
    _dragMoved = true;
    final l = _layout!;
    final p = _scene(local);
    setState(() {
      _dragPos = p;
      _dropHot = l.hotAt(p, math.max(40, 60 / _s), where: _canDrop);
    });
    // Scroll when the finger is near the edge.
    const m = 40.0;
    var d = Offset.zero;
    if (local.dy < m) d += const Offset(0, 12);
    if (local.dy > _vp.height - m) d += const Offset(0, -12);
    if (local.dx < m) d += const Offset(12, 0);
    if (local.dx > _vp.width - m) d += const Offset(-12, 0);
    if (d != Offset.zero) _set(_s, _o + d);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, c) {
      _vp = c.biggest;
      final layout = _get(cs);
      if (_lastViewKey != widget.viewKey) {
        _lastViewKey = widget.viewKey;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _set(_fitScale(), _start(_fitScale())) : null);
      } else {
        // Keep the view inside the diagram after edits or resizes.
        final clamped = _clamp(_o, _s);
        if (clamped != _o && !_anim.isAnimating && !(_fling?.isActive ?? false)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _set(_s, _o) : null);
        }
      }
      final cur = widget.current;
      if (cur != null && !identical(cur, _followed)) {
        _followed = cur;
        final r = layout.rects[cur];
        if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _follow(r) : null);
      } else if (cur == null) {
        _followed = null;
      }
      return Listener(
        onPointerSignal: _onSignal,
        onPointerDown: (e) {
          _down = e.localPosition;
          _stopMotion();
        },
        child: MouseRegion(
          cursor: _drag.isNotEmpty
              ? SystemMouseCursors.grabbing
              : (_hoverAny ? SystemMouseCursors.click : SystemMouseCursors.grab),
          onHover: (e) {
            final p = _scene(e.localPosition);
            final (h, n) = _hit(p);
            final any = h != null || n != null;
            if (!identical(h, _hoverHot) || any != _hoverAny) {
              setState(() {
                _hoverHot = h;
                _hoverAny = any;
              });
            }
          },
          // The right click opens our menus, not the browser's, but only
          // here: text fields keep theirs.
          onEnter: (_) => blockBrowserMenu(true),
          onExit: (_) {
            blockBrowserMenu(false);
            setState(() {
              _hoverHot = null;
              _hoverAny = false;
            });
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            onTapUp: (d) => _tap(d.localPosition),
            onSecondaryTapUp: (d) => _tap(d.localPosition),
            onLongPressStart: (d) {
              if (_dragStart(d.localPosition)) HapticFeedback.mediumImpact();
            },
            onLongPressMoveUpdate: (d) {
              if (_drag.isNotEmpty) _dragUpdate(d.localPosition);
            },
            onLongPressEnd: (_) {
              if (_drag.isNotEmpty) _dragEnd(held: true);
            },
            child: CustomPaint(
              size: c.biggest,
              painter: DiagramPainter(
                layout: layout,
                cs: cs,
                xf: _xf,
                showHots: _hotsOn || _drag.isNotEmpty,
                current: widget.current,
                error: widget.error,
                hoverHot: _openHot ?? _hoverHot,
                activeNode: _openNode,
                selection: widget.selection,
                drag: _drag,
                dragPos: _dragPos,
                dropHot: _dropHot,
                pattern: appLook.canvas,
              ),
            ),
          ),
        ),
      );
    });
  }
}
