import 'dart:io';

import 'package:algory/engine/runner.dart';
import 'package:algory/model/examples.dart';
import 'package:algory/ui/pdf_export.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('esporta il PDF con diagramma, pseudocodice ed esecuzione', (tester) async {
    await tester.runAsync(() async {
      // Real fonts, so the diagram text is readable in the saved file.
      final roboto = FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/roboto-regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/roboto-bold.ttf'));
      await roboto.load();
      final p = sumUntilZero();
      final q = ['4', '5', '0'];
      final r = Runner()..inputSource = (v) async => q.removeAt(0);
      await r.runToEnd(p);
      final bytes = await buildPdf(p, 'Somma_fino_a_zero', r);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final out = Platform.environment['ALGORY_PDF_OUT'];
      if (out != null) File(out).writeAsBytesSync(bytes);
    });
  });
}
