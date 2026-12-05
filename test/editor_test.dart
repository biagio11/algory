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
}
