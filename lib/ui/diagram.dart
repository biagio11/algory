/// The flowchart: layout, painting, taps on blocks and on the "+" points.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/program.dart';

enum ShapeKind { terminal, declare, assign, input, output, decision, loop, hexagon, comment, other }

class DShape {
  DShape(this.rect, this.kind, this.node, this.painter);
  final Rect rect;
  final ShapeKind kind;
  final Node? node;
  final TextPainter painter;
}

class DLine {
  DLine(this.points, {this.arrow = false});
  final List<Offset> points;
  final bool arrow;
}

class DLabel {
  DLabel(this.pos, this.painter, {this.alignRight = false});
  final Offset pos;
  final TextPainter painter;
  final bool alignRight;
}

/// A "+" point on an arrow: inserting there puts the new block at
/// position [index] of [list].
class DHot {
  DHot(this.center, this.list, this.index);
  final Offset center;
  final List<Node> list;
  final int index;
}

class _M {
  _M(this.l, this.r, this.h);
  final double l, r, h;
}

class DiagramLayout {
  final shapes = <DShape>[];
  final lines = <DLine>[];
  final labels = <DLabel>[];
  final hots = <DHot>[];
  final rects = Map<Node, Rect>.identity();
  Size size = Size.zero;
  double cx = 0; // x of the main column

  static const gap = 46.0; // length of an arrow between two blocks
  static const top = 18.0; // space above a loop's diamond for the return arrow
  static const margin = 28.0;

  final Color textColor;
  final Color labelColor;
  final _m = Map<Object, _M>.identity();
  final _dims = Map<Node, (Size, TextPainter, ShapeKind)>.identity();

  DiagramLayout(Program p, {required this.textColor, required this.labelColor, double minWidth = 0}) {
    final start = _terminal('Inizio');
    final end = _terminal('Fine');
    final m = _seq(p.body);
    final half = math.max(start.width / 2 + 10, 70.0);
    final l = math.max(half, m.l), r = math.max(half, m.r);
    var width = l + r + margin * 2;
    var cx = margin + l;
    if (minWidth > width) {
      cx += (minWidth - width) / 2;
      width = minWidth;
    }
    this.cx = cx;
    var y = margin;
    final sr = Rect.fromLTWH(cx - 55, y, 110, 40);
    shapes.add(DShape(sr, ShapeKind.terminal, null, start));
    y += 40;
    _placeSeq(p.body, cx, y, true);
    y += m.h;
    shapes.add(DShape(Rect.fromLTWH(cx - 55, y, 110, 40), ShapeKind.terminal, null, end));
    y += 40 + margin;
    size = Size(width, y);
  }

  TextPainter _tp(InlineSpan span, double maxW, {TextAlign align = TextAlign.center}) =>
      TextPainter(text: span, textAlign: align, textDirection: TextDirection.ltr, maxLines: 6, ellipsis: '…')
        ..layout(maxWidth: maxW);

  TextStyle get _style => TextStyle(fontFamily: 'Roboto', fontSize: 14, color: textColor, height: 1.25);

  TextPainter _terminal(String s) =>
      _tp(TextSpan(text: s, style: _style.copyWith(fontWeight: FontWeight.w700)), 100);

  TextPainter _label(String s) =>
      _tp(TextSpan(text: s, style: TextStyle(fontFamily: 'Roboto', fontSize: 12, color: labelColor, fontWeight: FontWeight.w600)), 80);

  TextSpan _kw(String kw, String rest) => TextSpan(style: _style, children: [
        TextSpan(text: kw, style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: rest),
      ]);

  (Size, TextPainter, ShapeKind) _shape(Node n) => _dims.putIfAbsent(n, () {
        const maxW = 240.0;
        switch (n) {
          case DeclareNode():
            final t = _tp(_kw('Dichiara ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 34), math.max(42, t.height + 20)), t, ShapeKind.declare);
          case AssignNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style), maxW);
            return (Size(math.max(120, t.width + 32), math.max(42, t.height + 20)), t, ShapeKind.assign);
          case InputNode():
            final t = _tp(_kw('Leggi ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 56), math.max(42, t.height + 20)), t, ShapeKind.input);
          case OutputNode():
            final t = _tp(_kw('Scrivi ', blockText(n)), maxW);
            return (Size(math.max(130, t.width + 56), math.max(42, t.height + 20)), t, ShapeKind.output);
          case CommentNode():
            final t = _tp(TextSpan(text: n.text, style: _style.copyWith(fontStyle: FontStyle.italic, fontSize: 13)), 260,
                align: TextAlign.left);
            return (Size(math.max(100, t.width + 26), t.height + 18), t, ShapeKind.comment);
          case IfNode() || WhileNode() || DoNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style.copyWith(fontWeight: FontWeight.w600)), 200);
            return (
              Size(math.max(130, t.width * 1.3 + 64), math.max(58, t.height * 1.6 + 30)),
              t,
              n is IfNode ? ShapeKind.decision : ShapeKind.loop
            );
          case ForNode():
            final t = _tp(TextSpan(text: blockText(n), style: _style.copyWith(fontWeight: FontWeight.w600)), 220);
            return (Size(math.max(140, t.width + 60), math.max(46, t.height + 24)), t, ShapeKind.hexagon);
          case CallNode() || UnknownNode():
            final t = _tp(_kw(n is CallNode ? 'Chiama ' : '', blockText(n)), maxW);
            return (Size(math.max(120, t.width + 32), math.max(42, t.height + 20)), t, ShapeKind.other);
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
            final xr = math.max(hw + 28, t.l + 28), xl = math.max(hw + 28, e.r + 28);
            return _M(math.max(hw, xl + e.l), math.max(hw, xr + t.r), s.height / 2 + math.max(t.h, e.h));
          case WhileNode() || ForNode():
            final b = _seq(childLists(n).first);
            final xl = math.max(hw, b.l) + 26, xr = math.max(hw, b.r) + 26;
            return _M(xl + 4, xr + 4, top + s.height + b.h + 22);
          case DoNode():
            final b = _seq(n.body);
            final xl = math.max(hw, b.l) + 26;
            return _M(xl + 4, math.max(hw, b.r) + 4, top + b.h + s.height);
          default:
            return _M(hw, hw, s.height);
        }
      });

  static bool _arrowIntoTop(Node n) => n is! WhileNode && n is! ForNode && n is! DoNode;

  void _placeSeq(List<Node> list, double cx, double y, bool arrowAtEnd) {
    for (var i = 0; i <= list.length; i++) {
      final arrow = i < list.length ? _arrowIntoTop(list[i]) : arrowAtEnd;
      lines.add(DLine([Offset(cx, y), Offset(cx, y + gap)], arrow: arrow));
      hots.add(DHot(Offset(cx, y + gap / 2 - (arrow ? 3 : 0)), list, i));
      y += gap;
      if (i < list.length) {
        _placeNode(list[i], cx, y);
        y += _node(list[i]).h;
      }
    }
  }

  void _addShape(Node n, Rect r) {
    final (_, tp, kind) = _shape(n);
    shapes.add(DShape(r, kind, n, tp));
    rects[n] = r;
  }

  void _placeNode(Node n, double cx, double y) {
    final (s, _, _) = _shape(n);
    final w = s.width, h = s.height, hw = w / 2;
    switch (n) {
      case IfNode():
        _addShape(n, Rect.fromLTWH(cx - hw, y, w, h));
        final t = _seq(n.thenBody), e = _seq(n.elseBody);
        final xr = math.max(hw + 28, t.l + 28), xl = math.max(hw + 28, e.r + 28);
        final vy = y + h / 2;
        final bottom = vy + math.max(t.h, e.h);
        lines.add(DLine([Offset(cx + hw, vy), Offset(cx + xr, vy)]));
        lines.add(DLine([Offset(cx - hw, vy), Offset(cx - xl, vy)]));
        _placeSeq(n.thenBody, cx + xr, vy, false);
        _placeSeq(n.elseBody, cx - xl, vy, false);
        if (t.h < e.h) lines.add(DLine([Offset(cx + xr, vy + t.h), Offset(cx + xr, bottom)]));
        if (e.h < t.h) lines.add(DLine([Offset(cx - xl, vy + e.h), Offset(cx - xl, bottom)]));
        lines.add(DLine([Offset(cx - xl, bottom), Offset(cx + xr, bottom)]));
        labels.add(DLabel(Offset(cx + hw + 6, vy - 18), _label('Vero')));
        labels.add(DLabel(Offset(cx - hw - 6, vy - 18), _label('Falso'), alignRight: true));
      case WhileNode() || ForNode():
        final body = childLists(n).first;
        final b = _seq(body);
        final xl = math.max(hw, b.l) + 26, xr = math.max(hw, b.r) + 26;
        lines.add(DLine([Offset(cx, y), Offset(cx, y + top)], arrow: true));
        _addShape(n, Rect.fromLTWH(cx - hw, y + top, w, h));
        final vy = y + top + h / 2;
        final bodyTop = y + top + h;
        _placeSeq(body, cx, bodyTop, false);
        final bodyEnd = bodyTop + b.h;
        final exitY = bodyEnd + 22;
        lines.add(DLine([
          Offset(cx, bodyEnd),
          Offset(cx - xl, bodyEnd),
          Offset(cx - xl, y + top / 2),
          Offset(cx, y + top / 2),
        ], arrow: true));
        lines.add(DLine([Offset(cx + hw, vy), Offset(cx + xr, vy), Offset(cx + xr, exitY), Offset(cx, exitY)]));
        final isFor = n is ForNode;
        labels.add(DLabel(Offset(cx + 8, bodyTop + 2), _label(isFor ? 'Ripeti' : 'Vero')));
        labels.add(DLabel(Offset(cx + hw + 6, vy - 18), _label(isFor ? 'Fine' : 'Falso')));
      case DoNode():
        final b = _seq(n.body);
        final xl = math.max(hw, b.l) + 26;
        lines.add(DLine([Offset(cx, y), Offset(cx, y + top)]));
        _placeSeq(n.body, cx, y + top, true);
        final dy = y + top + b.h;
        _addShape(n, Rect.fromLTWH(cx - hw, dy, w, h));
        final vy = dy + h / 2;
        lines.add(DLine([
          Offset(cx - hw, vy),
          Offset(cx - xl, vy),
          Offset(cx - xl, y + top / 2),
          Offset(cx, y + top / 2),
        ], arrow: true));
        labels.add(DLabel(Offset(cx - hw - 6, vy - 18), _label('Vero'), alignRight: true));
        labels.add(DLabel(Offset(cx + 8, dy + h + 2), _label('Falso')));
      default:
        _addShape(n, Rect.fromLTWH(cx - hw, y, w, h));
    }
  }

  DHot? hotAt(Offset p) {
    DHot? best;
    var bd = 24.0;
    for (final h in hots) {
      final d = (h.center - p).distance;
      if (d < bd) {
        bd = d;
        best = h;
      }
    }
    return best;
  }

  Node? nodeAt(Offset p) {
    for (final s in shapes.reversed) {
      if (s.node != null && s.rect.inflate(2).contains(p)) return s.node;
    }
    return null;
  }
}

/// Colours of the blocks: own palette, readable in light and dark mode.
class BlockColors {
  static (Color fill, Color stroke) of(ShapeKind k, Brightness b) {
    final stroke = switch (k) {
      ShapeKind.terminal => const Color(0xFF2E9E6B),
      ShapeKind.declare => const Color(0xFF6272C9),
      ShapeKind.assign => const Color(0xFFE8890C),
      ShapeKind.input => const Color(0xFF1E9C94),
      ShapeKind.output => const Color(0xFF2F8FE0),
      ShapeKind.decision => const Color(0xFFD9467C),
      ShapeKind.loop || ShapeKind.hexagon => const Color(0xFF9850C4),
      ShapeKind.comment => const Color(0xFF8D8D8D),
      ShapeKind.other => const Color(0xFF8D6E63),
    };
    final fill = b == Brightness.light
        ? Color.lerp(Colors.white, stroke, 0.13)!
        : Color.lerp(const Color(0xFF16181D), stroke, 0.28)!;
    return (fill, stroke);
  }
}

class DiagramPainter extends CustomPainter {
  DiagramPainter({
    required this.layout,
    required this.brightness,
    required this.lineColor,
    required this.accent,
    required this.showHots,
    this.current,
    this.error,
    this.selected,
    this.hoverHot,
  });

  final DiagramLayout layout;
  final Brightness brightness;
  final Color lineColor;
  final Color accent;
  final bool showHots;
  final Node? current;
  final Node? error;
  final Node? selected;
  final DHot? hoverHot;

  @override
  void paint(Canvas canvas, Size size) {
    final lp = Paint()
      ..color = lineColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final ap = Paint()..color = lineColor;
    for (final l in layout.lines) {
      final path = Path()..moveTo(l.points.first.dx, l.points.first.dy);
      for (final p in l.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, lp);
      if (l.arrow && l.points.length >= 2) {
        final a = l.points[l.points.length - 2], b = l.points.last;
        final dir = (b - a) / (b - a).distance;
        final n = Offset(-dir.dy, dir.dx);
        final tri = Path()
          ..moveTo(b.dx, b.dy)
          ..lineTo((b - dir * 9 + n * 5).dx, (b - dir * 9 + n * 5).dy)
          ..lineTo((b - dir * 9 - n * 5).dx, (b - dir * 9 - n * 5).dy)
          ..close();
        canvas.drawPath(tri, ap);
      }
    }

    for (final s in layout.shapes) {
      final (fill, stroke) = BlockColors.of(s.kind, brightness);
      final path = shapePath(s.kind, s.rect);
      final isErr = s.node != null && identical(s.node, error);
      final isCur = s.node != null && identical(s.node, current) && !isErr;
      final isSel = s.node != null && identical(s.node, selected);
      if (isCur || isErr) {
        canvas.drawPath(
            path,
            Paint()
              ..color = (isErr ? Colors.red : accent).withValues(alpha: 0.35)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 12
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      }
      canvas.drawPath(path, Paint()..color = isCur ? Color.lerp(fill, accent, 0.45)! : (isErr ? Color.lerp(fill, Colors.red, 0.35)! : fill));
      final sp = Paint()
        ..color = isErr ? Colors.red : (isCur ? accent : stroke)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isCur || isErr ? 3.5 : (isSel ? 3 : 1.8);
      if (s.kind == ShapeKind.comment) {
        _dashed(canvas, path, sp);
      } else {
        canvas.drawPath(path, sp);
      }
      final tp = s.painter;
      final dx = s.kind == ShapeKind.comment ? s.rect.left + 13 : s.rect.center.dx - tp.width / 2;
      tp.paint(canvas, Offset(dx, s.rect.center.dy - tp.height / 2));
    }

    for (final l in layout.labels) {
      final p = l.alignRight ? l.pos - Offset(l.painter.width, 0) : l.pos;
      l.painter.paint(canvas, p);
    }

    if (showHots) {
      for (final h in layout.hots) {
        final hover = identical(h, hoverHot);
        canvas.drawCircle(h.center, hover ? 11 : 9, Paint()..color = hover ? accent : accent.withValues(alpha: 0.85));
        final pp = Paint()
          ..color = Colors.white
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(h.center - const Offset(4.5, 0), h.center + const Offset(4.5, 0), pp);
        canvas.drawLine(h.center - const Offset(0, 4.5), h.center + const Offset(0, 4.5), pp);
      }
    }
  }

  void _dashed(Canvas c, Path p, Paint paint) {
    for (final m in p.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        c.drawPath(m.extractPath(d, math.min(d + 6, m.length)), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(DiagramPainter old) =>
      old.layout != layout ||
      old.current != current ||
      old.error != error ||
      old.selected != selected ||
      old.showHots != showHots ||
      old.hoverHot != hoverHot ||
      old.brightness != brightness;
}

Path shapePath(ShapeKind k, Rect r) {
  switch (k) {
    case ShapeKind.terminal:
      return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)));
    case ShapeKind.input || ShapeKind.output:
      const s = 14.0;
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
      const s = 16.0;
      return Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.right - s, r.top)
        ..lineTo(r.right, r.center.dy)
        ..lineTo(r.right - s, r.bottom)
        ..lineTo(r.left + s, r.bottom)
        ..lineTo(r.left, r.center.dy)
        ..close();
    case ShapeKind.declare:
      // A rectangle with a band on the left, like a label.
      return Path()
        ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)))
        ..moveTo(r.left + 8, r.top)
        ..lineTo(r.left + 8, r.bottom);
    default:
      return Path()..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)));
  }
}

/// The interactive diagram, with pan and zoom (fingers, mouse wheel, buttons).
class DiagramView extends StatefulWidget {
  const DiagramView({
    super.key,
    required this.program,
    required this.version,
    required this.viewKey,
    required this.editable,
    required this.onTapHot,
    required this.onTapNode,
    this.current,
    this.error,
    this.selected,
  });

  final Program program;
  final int version; // changes whenever the program changes
  final int viewKey; // changes when another program is loaded: the view resets
  final bool editable;
  final void Function(DHot hot) onTapHot;
  final void Function(Node node) onTapNode;
  final Node? current;
  final Node? error;
  final Node? selected;

  @override
  State<DiagramView> createState() => DiagramViewState();
}

class DiagramViewState extends State<DiagramView> {
  final _tc = TransformationController();
  DiagramLayout? _layout;
  (int, Brightness, double)? _key;
  DHot? _hoverHot;
  bool _hoverAny = false;
  Size _viewport = Size.zero;
  Node? _followed;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  DiagramLayout _get(BuildContext context, double width) {
    final cs = Theme.of(context).colorScheme;
    final key = (widget.version, cs.brightness, width);
    if (_layout == null || _key != key) {
      _layout = DiagramLayout(widget.program,
          textColor: cs.onSurface, labelColor: cs.onSurfaceVariant, minWidth: width);
      _key = key;
    }
    return _layout!;
  }

  double get scale => _tc.value.getMaxScaleOnAxis();

  void zoom(double factor, {Offset? at}) {
    final c = at ?? Offset(_viewport.width / 2, 0);
    final s = (scale * factor).clamp(0.3, 2.5) / scale;
    final m = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    _tc.value = m..multiply(_tc.value);
  }

  void resetView() {
    final l = _layout;
    if (l == null || l.size.width <= _viewport.width) {
      _tc.value = Matrix4.identity();
    } else {
      _tc.value = Matrix4.translationValues(_viewport.width / 2 - l.cx, 0, 0);
    }
  }

  int? _lastViewKey;

  void _pan(Offset d) {
    _tc.value = Matrix4.translationValues(-d.dx, -d.dy, 0)..multiply(_tc.value);
  }

  /// Scrolls so that the running block is visible.
  void _follow(Rect r) {
    final s = scale;
    final tl = _tc.toScene(Offset.zero);
    final view = tl & Size(_viewport.width / s, _viewport.height / s);
    if (view.deflate(20).contains(r.topLeft) && view.deflate(20).contains(r.bottomRight)) return;
    final target = Offset(r.center.dx - view.width / 2, r.center.dy - view.height / 2);
    _tc.value = Matrix4.identity()
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-target.dx, -target.dy, 0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return LayoutBuilder(builder: (context, c) {
      _viewport = c.biggest;
      final layout = _get(context, c.maxWidth);
      if (_lastViewKey != widget.viewKey) {
        _lastViewKey = widget.viewKey;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? resetView() : null);
      }
      final cur = widget.current;
      if (cur != null && !identical(cur, _followed)) {
        _followed = cur;
        final r = layout.rects[cur];
        if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _follow(r) : null);
      } else if (cur == null) {
        _followed = null;
      }
      return InteractiveViewer(
        transformationController: _tc,
        constrained: false,
        boundaryMargin: const EdgeInsets.all(400),
        minScale: 0.3,
        maxScale: 2.5,
        // The mouse wheel scrolls (Ctrl + wheel zooms): handled below, so the
        // viewer's own wheel zoom is turned off with an infinite factor.
        scaleFactor: double.infinity,
        child: Listener(
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent || e.kind == PointerDeviceKind.trackpad) return;
            if (HardwareKeyboard.instance.isControlPressed) {
              zoom(e.scrollDelta.dy > 0 ? 1 / 1.1 : 1.1, at: MatrixUtils.transformPoint(_tc.value, e.localPosition));
            } else {
              _pan(HardwareKeyboard.instance.isShiftPressed
                  ? Offset(e.scrollDelta.dy, e.scrollDelta.dx)
                  : e.scrollDelta);
            }
          },
          child: MouseRegion(
            cursor: _hoverAny ? SystemMouseCursors.click : MouseCursor.defer,
            onHover: (e) {
              final h = widget.editable ? layout.hotAt(e.localPosition) : null;
              final any = h != null || (widget.editable && layout.nodeAt(e.localPosition) != null);
              if (!identical(h, _hoverHot) || any != _hoverAny) {
                setState(() {
                  _hoverHot = h;
                  _hoverAny = any;
                });
              }
            },
            onExit: (_) => setState(() {
              _hoverHot = null;
              _hoverAny = false;
            }),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                if (widget.editable) {
                  final h = layout.hotAt(d.localPosition);
                  if (h != null) {
                    widget.onTapHot(h);
                    return;
                  }
                }
                final n = layout.nodeAt(d.localPosition);
                if (n != null) widget.onTapNode(n);
              },
              child: CustomPaint(
                size: layout.size,
                painter: DiagramPainter(
                  layout: layout,
                  brightness: cs.brightness,
                  lineColor: cs.onSurfaceVariant,
                  accent: cs.primary,
                  showHots: widget.editable,
                  current: widget.current,
                  error: widget.error,
                  selected: widget.selected,
                  hoverHot: _hoverHot,
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
