import 'dart:io';

import 'package:algory/engine/expr.dart';
import 'package:algory/engine/runner.dart';
import 'package:algory/model/examples.dart';
import 'package:algory/model/fprg.dart';
import 'package:algory/model/program.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Runner> runWith(Program p, List<String> inputs) async {
  final q = [...inputs];
  final r = Runner()
    ..inputSource = (v) async {
      if (q.isEmpty) throw FlowError('input finiti');
      return q.removeAt(0);
    };
  await r.runToEnd(p);
  return r;
}

Object ev(String s) => evalExpr(parseExpr(s), (n) => throw FlowError(n), (n, i) => 0, (n) => 0);

void main() {
  test('espressioni', () {
    expect(ev('1 + 2 * 3'), 7);
    expect(ev('7 / 2'), 3.5);
    expect(ev('7 % 3'), 1);
    expect(ev('-7 mod 3'), -1);
    expect(ev('2 ^ 3 ^ 2'), 512);
    expect(ev('"a" & 1 & true'), 'a1true');
    expect(ev('3 = 3 AND NOT 2 > 3'), true);
    expect(ev('1 <> 2 || false'), true);
    expect(ev('\u201Cciao\u201D & " " & Len("abc")'), 'ciao 3');
    expect(fmt(15.0), '15');
    expect(fmt(10 / 3), '3.333333333');
    expect(fmt(0.1 + 0.2), '0.3');
    expect(() => parseExpr('(1 + 2'), throwsA(isA<FlowError>()));
    expect(() => parseExpr('1 2'), throwsA(isA<FlowError>()));
  });

  test('indovina il numero gira e si salva', () async {
    final p = guessNumber();
    // A program that always guesses with a binary search.
    var lo = 1, hi = 100, last = 0;
    final r = Runner();
    r.inputSource = (v) async {
      final out = r.outputText.trim().split('\n').last;
      if (out.contains('piccolo')) lo = last + 1;
      if (out.contains('grande')) hi = last - 1;
      last = (lo + hi) ~/ 2;
      return '$last';
    };
    await r.runToEnd(p);
    expect(r.state, RunState.finished, reason: r.errorMessage);
    expect(r.outputText, contains('Indovinato in '));
    final xml = writeFprg(p, stamp: DateTime(2026, 12, 5, 18, 30));
    final back = parseFprg(xml);
    expect(writeFprg(back), xml);
    expect(xml, contains('<while expression="tentativo != segreto">'));
    expect(xml, contains('expression="&quot;Indovinato in &quot; &amp; tentativi'));
  });

  test('ciclo Per, Fai-Mentre, array', () async {
    var r = await runWith(timesTable(), ['3']);
    expect(r.outputText.split('\n')[1], '3 x 1 = 3');
    expect(r.outputText.split('\n')[10], '3 x 10 = 30');
    r = await runWith(sumUntilZero(), ['4', '5', '0']);
    expect(r.outputText.trim().split('\n').last, 'La somma è 9');
    final p = Program(body: [
      DeclareNode(names: 'v', type: VType.integer, array: true, size: '3'),
      DeclareNode(names: 'i', type: VType.integer),
      ForNode(variable: 'i', start: '2', end: '0', descending: true, body: [
        AssignNode(variable: 'v[i]', expression: 'i * 10'),
      ]),
      OutputNode(expression: 'v[0] + v[1] + v[2]', newline: false),
      OutputNode(expression: '" fine"'),
    ]);
    r = await runWith(p, []);
    expect(r.outputText, '30 fine\n');
  });

  test('errori', () async {
    var r = await runWith(Program(body: [AssignNode(variable: 'x', expression: '1')]), []);
    expect(r.state, RunState.error);
    expect(r.errorMessage, contains('non è dichiarata'));
    r = await runWith(
        Program(body: [
          DeclareNode(names: 'x', type: VType.integer),
          AssignNode(variable: 'x', expression: '7 / 2'),
        ]),
        []);
    expect(r.errorMessage, contains('non è un numero intero'));
  });

  // Optional: folder with real .fprg files to try (e.g. the teacher's solutions).
  // ALGORY_FPRG_DIR=... flutter test
  final dir = Platform.environment['ALGORY_FPRG_DIR'] ?? '';
  for (final f in ['A', 'B', 'C', 'D']) {
    final file = File('$dir\\Soluzione_flowgorithm_fila_$f.fprg');
    test('soluzione 2H fila $f', () async {
      final text = file.readAsStringSync();
      final p = parseFprg(text);
      final r = await runWith(p, ['0', '-2', '6']);
      expect(r.state, RunState.finished, reason: r.errorMessage);
      // ignore: avoid_print
      print('fila $f:\n${r.outputText}');
      expect(r.outputText, contains('Numero non valido\nNumero non valido\nDevi pagare '));
      // Round trip: same structure after saving.
      final again = parseFprg(writeFprg(p));
      expect(writeFprg(again), writeFprg(p));
    }, skip: file.existsSync() ? false : 'ALGORY_FPRG_DIR non impostata');
  }
}
