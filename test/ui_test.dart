import 'dart:convert';
import 'dart:math' as math;

import 'package:algory/model/program.dart';
import 'package:algory/ui/block_editor.dart';
import 'package:algory/ui/diagram.dart';
import 'package:algory/ui/home.dart';
import 'package:algory/app/theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The page in a window of [size], with the program under test on the canvas.
class _Page {
  _Page(this.t);
  final WidgetTester t;

  Program get program => t.widget<DiagramView>(find.byType(DiagramView)).program;
  String get text => program.body.map((n) => n is WhileNode ? 'loop(${n.body.map(blockText).join(' ')})' : blockText(n)).join(' ');

  // The same start position as the canvas: whole width, from the top.
  Offset _at(Offset Function(DiagramLayout l) f) {
    final l = DiagramLayout(program, textColor: Colors.black, labelColor: Colors.black);
    final r = t.getRect(find.byType(DiagramView));
    final s = math.min(1.0, (r.width - 16) / l.size.width).clamp(.6, 1.0).toDouble();
    return r.topLeft + Offset((r.width - l.size.width * s) / 2, 0) + f(l) * s;
  }

  Offset block(Node n) => _at((l) => l.rects[n]!.center);
  Offset plus(List<Node> list, int i) => _at((l) => l.hots.firstWhere((h) => identical(h.list, list) && h.index == i).center);

  Future<void> tap(Offset p) async {
    await t.tapAt(p);
    await t.pumpAndSettle();
  }

  Future<void> tapText(String s) async {
    await t.tap(find.text(s));
    await t.pumpAndSettle();
  }
}

Future<_Page> _open(WidgetTester t, Size size) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: HomePage(key: UniqueKey())));
  await t.pumpAndSettle();
  final page = _Page(t);
  // The page keeps its diagram between tests: start again from the same one.
  page.program.body
    ..clear()
    ..addAll([
      OutputNode(expression: '1'),
      WhileNode(expression: 'x', body: [OutputNode(expression: '2'), OutputNode(expression: '3')]),
      OutputNode(expression: '4'),
    ]);
  t.widget<DiagramView>(find.byType(DiagramView)).onHold(page.program.body.first); // redraws
  await t.pumpAndSettle();
  await t.tap(find.byIcon(Icons.control_point_duplicate));
  await t.pumpAndSettle();
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
  expect(page.text, '1 loop(2 3) 4');
  await t.tap(find.byIcon(Icons.fit_screen_outlined)); // the view was set for the old diagram
  await t.pumpAndSettle();
  return page;
}

void main() {
  // The real fonts: the test ones are much wider and nothing would fit.
  setUpAll(() async {
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in fonts.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        loader.addFont(rootBundle.load((a as Map)['asset'] as String));
      }
      await loader.load();
    }
  });

  for (final (name, size) in [('telefono', const Size(360, 740)), ('computer', const Size(1300, 900))]) {
    testWidgets('$name: il menu si apre accanto alla freccia e sta nello schermo', (t) async {
      final p = await _open(t, size);
      for (final i in [0, 2]) {
        final at = p.plus(p.program.body, i);
        await p.tap(at);
        final menu = t.getRect(find.ancestor(of: find.text('Assegna'), matching: find.byType(Material)).first);
        expect((Offset.zero & size).contains(menu.topLeft) && (Offset.zero & size).contains(menu.bottomRight), isTrue);
        expect(menu.inflate(30).contains(at), isTrue, reason: '$menu lontano da $at');
        expect(menu.contains(at), isFalse, reason: 'il menu copre la freccia');
        // Categories and examples, as in Flowgorithm.
        for (final t in ['Leggi e scrivi', 'Variabili', 'Scelta', 'Cicli', 'x = x + 1', 'i da 1 a 10']) {
          expect(find.text(t).hitTestable(), findsWidgets, reason: t);
        }
        await p.tap(const Offset(3, 3));
        expect(find.text('Assegna'), findsNothing);
      }
      await p.tap(p.plus(p.program.body, 0));
      await p.tapText('Commento');
      await t.enterText(find.byType(TextField).last, 'nota');
      await t.tap(find.byType(FilledButton).last);
      await t.pumpAndSettle();
      expect(p.program.body.first, isA<CommentNode>());
      expect(t.takeException(), isNull);
    });

    testWidgets('$name: seleziona più blocchi, copia e incolla', (t) async {
      final p = await _open(t, size);
      final body = p.program.body;
      await p.tap(p.block(body.first));
      await p.tapText('Seleziona più blocchi');
      expect(find.byType(SelectionBar), findsOneWidget);
      await p.tap(p.block((body[1] as WhileNode).body.first));
      expect(find.textContaining('2 blocchi'), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(SelectionBar), matching: find.text('Copia')));
      await t.pumpAndSettle();
      expect(find.byType(SelectionBar), findsNothing);
      await p.tap(p.plus(body, 0));
      await p.tapText('Incolla 2 blocchi');
      expect(p.text, '1 loop(2 3) 1 loop(2 3) 4');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('col diagramma rimpicciolito toccare un blocco apre il suo menu', (t) async {
    final p = await _open(t, const Size(360, 740));
    // A long text makes the diagram wide, so it is shown at its smallest.
    p.program.body.add(IfNode(expression: 'x', thenBody: [OutputNode(expression: '1' * 60)], elseBody: [OutputNode(expression: '2' * 60)]));
    t.widget<DiagramView>(find.byType(DiagramView)).onHold(p.program.body.first);
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(SelectionBar), matching: find.text('Duplica')));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.fit_screen_outlined));
    await t.pumpAndSettle();
    await p.tap(p.block(p.program.body[1]));
    expect(find.text('Modifica'), findsOneWidget);
  });

  testWidgets('tenendo premuto si seleziona, trascinando si sposta tutto il pezzo', (t) async {
    final p = await _open(t, const Size(360, 740));
    final loop = p.program.body[1] as WhileNode;
    await t.longPressAt(p.block(loop.body[0]));
    await t.pumpAndSettle();
    await p.tap(p.block(loop.body[1]));
    final g = await t.startGesture(p.block(loop.body[0]));
    await t.pump(const Duration(milliseconds: 700));
    await g.moveTo(p.plus(p.program.body, 0) + const Offset(0, 4));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(p.text, '2 3 1 loop() 4');
  });

  testWidgets('col mouse un blocco si trascina subito, un clic apre il menu', (t) async {
    final p = await _open(t, const Size(1300, 900));
    final body = p.program.body;
    final g = await t.startGesture(p.block(body[2]), kind: PointerDeviceKind.mouse);
    // Quick: the first movement is already on another block.
    await g.moveTo(p.block(body[0]));
    await t.pump();
    await g.moveTo(p.plus(body, 0));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(p.text, '4 1 loop(2 3)');
    // Two selected blocks, dragged from one of them.
    p.t.widget<DiagramView>(find.byType(DiagramView)).onHold(body[0]);
    await t.pumpAndSettle();
    await p.tap(p.block(body[1]));
    final g2 = await t.startGesture(p.block(body[0]), kind: PointerDeviceKind.mouse);
    await g2.moveTo(p.plus(body, 3));
    await t.pump();
    await g2.up();
    await t.pumpAndSettle();
    expect(p.text, 'loop(2 3) 4 1');
    await t.tapAt(p.block(body[1]), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await t.pumpAndSettle();
    expect(find.text('Modifica'), findsOneWidget);
  });

  testWidgets('tastiera: Maiusc+clic, Ctrl+C, Ctrl+V, Canc, Esc', (t) async {
    final p = await _open(t, const Size(1300, 900));
    final body = p.program.body;
    Future<void> ctrl(LogicalKeyboardKey k) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(k);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
    }

    Future<void> shiftTap(Node n) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.tap(p.block(n));
      await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }

    await shiftTap(body[1]);
    await shiftTap(body[2]);
    await ctrl(LogicalKeyboardKey.keyC);
    await shiftTap(body[0]);
    await ctrl(LogicalKeyboardKey.keyV);
    expect(p.text, '1 loop(2 3) 4 loop(2 3) 4');
    await ctrl(LogicalKeyboardKey.keyA);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(SelectionBar), findsNothing);
    await shiftTap(body[0]);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    expect(p.text, 'loop(2 3) 4 loop(2 3) 4');
  });
}
