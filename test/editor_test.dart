import 'package:algory/model/program.dart';
import 'package:algory/state/editor.dart';
import 'package:flutter_test/flutter_test.dart';

Program _withBlock(String name) => Program()
  ..name = name
  ..body.add(OutputNode(expression: '"ciao"'));

void main() {
  test('apre i diagrammi in schede, chiude e riapre', () {
    final e = Editor();
    expect(e.docs, hasLength(1));
    // A blank tab is replaced by the first file opened.
    expect(e.open(_withBlock('a'), 'a'), isTrue);
    expect(e.docs, hasLength(1));
    expect(e.open(_withBlock('b'), 'b'), isTrue);
    expect(e.docs, hasLength(2));
    expect(e.active, 1);
    // The same file again just shows its tab.
    e.select(1);
    e.open(_withBlock('a'), 'a');
    expect(e.docs, hasLength(2));
    expect(e.fileName, 'a');
    // Undo belongs to its own tab.
    e.change(() => e.program.body.clear());
    e.select(1);
    expect(e.canUndo, isFalse);
    e.select(0);
    expect(e.canUndo, isTrue);
    final closed = e.close(0);
    expect(e.docs.single.fileName, 'b');
    e.reopen(closed, 0);
    expect(e.docs.map((d) => d.fileName), ['a', 'b']);
    e.reorder(0, 1);
    expect(e.docs.map((d) => d.fileName), ['b', 'a']);
    expect(e.fileName, 'a');
    // The tabs are restored from the browser storage.
    final again = Editor();
    expect(again.docs.map((d) => d.fileName), ['b', 'a']);
    expect(again.active, 1);
  });

  group('più blocchi insieme', () {
    // a, loop(b, c), if(then: d, else: e), f
    late Editor ed;
    late Node a, b, c, d, e, f;
    late WhileNode loop;
    late IfNode branch;
    OutputNode out(String s) => OutputNode(expression: s);
    String text(List<Node> l) => l.map((n) => switch (n) {
          WhileNode() => 'loop(${text(n.body)})',
          IfNode() => 'if(${text(n.thenBody)}|${text(n.elseBody)})',
          _ => blockText(n),
        }).join(' ');

    setUp(() {
      ed = Editor();
      a = out('a');
      b = out('b');
      c = out('c');
      d = out('d');
      e = out('e');
      f = out('f');
      loop = WhileNode(body: [b, c]);
      branch = IfNode(thenBody: [d], elseBody: [e]);
      ed.docs
        ..clear()
        ..add(Doc(Program()..body.addAll([a, loop, branch, f]), 'gruppo'));
      ed.active = 0;
    });

    test('la selezione è sempre un pezzo continuo', () {
      ed.selectTo(b);
      expect(ed.selection, [b]);
      ed.selectTo(c);
      expect(ed.selection, [b, c]);
      // Outside the loop: the whole loop comes along.
      ed.selectTo(a);
      expect(ed.selection, [a, loop]);
      ed.selectTo(f);
      expect(ed.selection, [loop, branch, f]);
      ed.clearSelection();
      expect(ed.selection, isEmpty);
      // The two branches of an "if": the whole "if".
      ed.selectTo(d);
      ed.selectTo(e);
      expect(ed.selection, [branch]);
      // A block and the one that contains it.
      ed.clearSelection();
      ed.selectTo(loop);
      ed.selectTo(c);
      expect(ed.selection, [loop]);
    });

    test('sposta avanti, indietro e dentro un altro blocco', () {
      ed.moveTo([a, loop], ed.program.body, 3);
      expect(text(ed.program.body), 'if(d|e) a loop(b c) f');
      ed.moveTo([loop, f], ed.program.body, 0);
      expect(text(ed.program.body), 'loop(b c) f if(d|e) a');
      ed.moveTo([b, c], branch.elseBody, 1);
      expect(text(ed.program.body), 'loop() f if(d|e b c) a');
      ed.undo();
      expect(text(ed.program.body), 'loop(b c) f if(d|e) a');
    });

    test('spostare dove si trova già non cambia nulla', () {
      final undo = ed.doc.undo.length;
      for (final i in [0, 1, 2]) {
        ed.moveTo([a, loop], ed.program.body, i);
      }
      expect(ed.doc.undo.length, undo);
      expect(text(ed.program.body), 'a loop(b c) if(d|e) f');
    });

    test('copia, taglia, incolla, duplica, elimina', () {
      ed.selectTo(a);
      ed.selectTo(loop);
      ed.copy(ed.selection);
      expect(ed.selection, isEmpty);
      ed.paste(branch.thenBody, 1);
      ed.paste(ed.program.body, 4);
      expect(text(ed.program.body), 'a loop(b c) if(d a loop(b c)|e) f a loop(b c)');
      // The copies are independent.
      (branch.thenBody.last as WhileNode).body.clear();
      expect(text(ed.program.body), 'a loop(b c) if(d a loop()|e) f a loop(b c)');
      ed.undo();
      ed.undo();
      expect(ed.canUndo, isFalse);
      final body = ed.program.body;
      ed.cut(body.sublist(1, 3));
      expect(text(body), 'a f');
      ed.paste(body, 0);
      expect(text(body), 'loop(b c) if(d|e) a f');
      ed.duplicate(body.sublist(2, 4));
      expect(text(body), 'loop(b c) if(d|e) a f a f');
      ed.removeAll(body.sublist(0, 4));
      expect(text(body), 'a f');
    });

    test('annulla e cambio scheda tolgono la selezione', () {
      ed.selectTo(a);
      ed.change(() => ed.program.body.removeLast());
      expect(ed.selection, [a]);
      ed.undo();
      expect(ed.selection, isEmpty);
      ed.selectAll();
      expect(ed.selection, hasLength(4));
      ed.newProgram();
      expect(ed.selection, isEmpty);
      ed.select(0);
      expect(ed.selection, isEmpty);
    });
  });
}
