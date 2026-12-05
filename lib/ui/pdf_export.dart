/// Export to PDF: the diagram, the pseudocode and, after a run, the console,
/// the variables and the trace table. Made in the browser, nothing is sent.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../app/config.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../engine/expr.dart';
import '../engine/runner.dart';
import '../model/program.dart';
import '../model/pseudo.dart';
import 'diagram.dart';

pw.ThemeData? _theme;

Future<pw.ThemeData> _fonts() async {
  final t = _theme;
  if (t != null) return t;
  final base = pw.Font.ttf(await rootBundle.load('assets/fonts/roboto-regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/roboto-bold.ttf'));
  return _theme = pw.ThemeData.withFont(base: base, bold: bold, italic: base, boldItalic: bold);
}

pw.Font? _monoFont;
Future<pw.Font> _mono() async => _monoFont ??= pw.Font.ttf(await rootBundle.load('assets/fonts/JetBrainsMono.ttf'));

/// Draws part of the diagram (layout units [top]..[bottom]) as a PNG.
Future<Uint8List> _slice(DiagramLayout l, ColorScheme cs, double scale, double top, double bottom) async {
  final w = (l.size.width * scale).ceil();
  final h = ((bottom - top) * scale).ceil();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = Colors.white);
  final xf = ValueNotifier<(double, Offset)>((scale, Offset(0, -top * scale)));
  DiagramPainter(layout: l, cs: cs, xf: xf, showHots: false, pattern: 'none').paint(canvas, Size(w.toDouble(), h.toDouble()));
  xf.dispose();
  final img = await rec.endRecording().toImage(w, h);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bytes!.buffer.asUint8List();
}

/// Where to cut the diagram so no block is split between pages.
List<double> _cuts(DiagramLayout l, double first, double rest) {
  final cuts = <double>[0];
  var start = 0.0;
  var avail = first;
  while (l.size.height - start > avail) {
    var y = start + avail;
    // Move up until the line does not cross a block or a label.
    bool crosses(double y) =>
        l.shapes.any((s) => s.rect.top - 4 < y && s.rect.bottom + 4 > y) ||
        l.labels.any((b) => b.anchor.dy - 2 < y && b.anchor.dy + 20 > y);
    while (y > start + avail * .5 && crosses(y)) {
      y -= 2;
    }
    cuts.add(y);
    start = y;
    avail = rest;
  }
  cuts.add(l.size.height);
  return cuts;
}

String _date(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Builds the PDF of [p], with the results of [runner] if it has run.
Future<Uint8List> buildPdf(Program p, String title, Runner runner) async {
  final theme = await _fonts();
  final mono = await _mono();
  final doc = pw.Document(title: title, author: p.authors, creator: kAppName, theme: theme);

  const pageFormat = PdfPageFormat.a4;
  const margin = 36.0;
  final contentW = pageFormat.width - margin * 2;
  final contentH = pageFormat.height - margin * 2 - 40; // footer
  const grey = PdfColor.fromInt(0xFF5F6368);
  const line = PdfColor.fromInt(0xFFDADCE0);
  const accent = PdfColor.fromInt(0xFF1A5FB4);

  // The diagram, in light colours so it prints well.
  final cs = buildTheme(Brightness.light).colorScheme;
  final layout = DiagramLayout(p, textColor: BlockColors.text(cs), labelColor: Colors.black);
  final k = math.min(.8, contentW / layout.size.width); // layout px -> PDF points
  const pr = 3.0; // image resolution
  final cuts = _cuts(layout, (contentH - 110) / k, contentH / k);
  final slices = <Uint8List>[];
  for (var i = 0; i + 1 < cuts.length; i++) {
    slices.add(await _slice(layout, cs, k * pr, cuts[i], cuts[i + 1]));
  }

  pw.Widget h(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(t, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: accent)),
      );
  pw.TextStyle code([double size = 9.5]) => pw.TextStyle(font: mono, fontSize: size);

  final pseudo = pseudocode(p);
  final ran = runner.console.isNotEmpty;
  final keys = runner.vars.keys.toList();

  doc.addPage(pw.MultiPage(
    pageFormat: pageFormat,
    margin: const pw.EdgeInsets.all(margin),
    footer: (c) => pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: line, width: .6))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('$title.fprg · ${tr('creato con', 'made with')} $kAppName', style: const pw.TextStyle(fontSize: 8, color: grey)),
        pw.Text('${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: grey)),
      ]),
    ),
    build: (c) => [
      pw.Text(title, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Text(
        [
          if (p.authors.isNotEmpty) p.authors,
          _date(DateTime.now()),
        ].join(' · '),
        style: const pw.TextStyle(fontSize: 10, color: grey),
      ),
      if (p.about.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text(p.about, style: const pw.TextStyle(fontSize: 10))),
      h(tr('Diagramma di flusso', 'Flowchart')),
      for (final s in slices)
        pw.Center(child: pw.Image(pw.MemoryImage(s), width: layout.size.width * k, dpi: 72 * pr)),
      h(tr('Pseudocodice', 'Pseudocode')),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: line, width: .6), borderRadius: pw.BorderRadius.circular(4)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final l in pseudo)
            pw.Padding(
              padding: pw.EdgeInsets.only(left: l.indent * 16.0, bottom: 1.5),
              child: pw.Text(l.text,
                  style: code().copyWith(
                    fontWeight: l.keyword || l.node == null ? pw.FontWeight.bold : null,
                    color: l.node is CommentNode ? grey : null,
                  )),
            ),
        ]),
      ),
      if (ran) ...[
        h(tr('Esecuzione', 'Run')),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFFF6F7F9), borderRadius: pw.BorderRadius.circular(4)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final l in runner.console.take(400))
              pw.Text(
                l.kind == LineKind.input ? '> ${l.text}' : l.text,
                style: code().copyWith(
                  color: switch (l.kind) {
                    LineKind.input => accent,
                    LineKind.error => PdfColors.red800,
                    LineKind.info => grey,
                    LineKind.output => null,
                  },
                  fontWeight: l.kind == LineKind.input ? pw.FontWeight.bold : null,
                ),
              ),
          ]),
        ),
      ],
      if (keys.isNotEmpty) ...[
        h(tr('Variabili alla fine', 'Variables at the end')),
        pw.TableHelper.fromTextArray(
          headers: [tr('Nome', 'Name'), tr('Tipo', 'Type'), tr('Valore', 'Value')],
          data: [
            for (final k in keys)
              [
                runner.vars[k]!.name,
                runner.vars[k]!.type.label + (runner.vars[k]!.isArray ? '[]' : ''),
                _value(runner.vars[k]!),
              ],
          ],
          headerStyle: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
          cellStyle: code(),
          border: pw.TableBorder.all(color: line, width: .6),
          headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEFF1F4)),
          cellAlignment: pw.Alignment.centerLeft,
        ),
      ],
      if (runner.trace.isNotEmpty) ...[
        h(tr('Tabella di traccia', 'Trace table')),
        pw.TableHelper.fromTextArray(
          headers: ['N.', tr('Blocco', 'Block'), for (final k in keys) runner.vars[k]!.name],
          data: [
            for (final r in runner.trace.take(600)) ['${r.step}', r.block, for (final k in keys) r.values[k] ?? ''],
          ],
          headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
          cellStyle: code(8),
          border: pw.TableBorder.all(color: line, width: .5),
          headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEFF1F4)),
          cellAlignment: pw.Alignment.centerLeft,
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        ),
        if (runner.trace.length > 600)
          pw.Text(tr('(solo le prime 600 righe)', '(first 600 rows only)'), style: const pw.TextStyle(fontSize: 8, color: grey)),
      ],
    ],
  ));
  return doc.save();
}

String _value(VarSlot s) {
  final v = s.value;
  String one(Object? x) => x == null ? '?' : (s.type == VType.string ? '"$x"' : fmt(x));
  if (v == null) return tr('nessun valore', 'no value');
  if (v is List) return v.map(one).join(' | ');
  return one(v);
}

/// The whole diagram as a PNG on a white background, in light colours.
Future<Uint8List> buildPng(Program p) async {
  final cs = buildTheme(Brightness.light).colorScheme;
  final layout = DiagramLayout(p, textColor: BlockColors.text(cs), labelColor: Colors.black);
  // Sharp, but never wider or taller than 8000 pixels.
  final scale = math.min(2.5, 8000 / math.max(layout.size.width, layout.size.height));
  return _slice(layout, cs, scale, 0, layout.size.height);
}
