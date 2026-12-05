/// Runs a program block by block: all at once, slowly or one step at a time,
/// with the console, the variable table and the trace table.
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../model/program.dart';
import 'expr.dart';

enum RunState { idle, running, paused, waitingInput, finished, error, stopped }

enum Speed {
  fast('Veloce', Duration.zero),
  medium('Media', Duration(milliseconds: 350)),
  slow('Lenta', Duration(milliseconds: 900));

  const Speed(this.label, this.delay);
  final String label;
  final Duration delay;
}

enum LineKind { output, input, error, info }

class ConsoleLine {
  ConsoleLine(this.text, this.kind, {this.open = false});
  String text;
  final LineKind kind;
  bool open; // output written without "a capo": the next output continues it
}

class VarSlot {
  VarSlot(this.name, this.type, this.value);
  final String name; // as declared
  final VType type;
  Object? value; // null = no value yet; List for arrays
  bool get isArray => value is List;
}

class TraceRow {
  TraceRow(this.step, this.block, this.values, this.changed);
  final int step;
  final String block;
  final Map<String, String> values; // key: lowercase name
  final String? changed;
}

class _Stopped implements Exception {}

class Runner extends ChangeNotifier {
  RunState state = RunState.idle;
  bool stepMode = false;
  Speed speed = Speed.fast;

  /// The block about to run (highlighted in the diagram and pseudocode).
  Node? current;

  /// The block where the error happened.
  Node? errorNode;
  String? errorMessage;

  final List<ConsoleLine> console = [];
  final LinkedHashMap<String, VarSlot> vars = LinkedHashMap();
  final List<TraceRow> trace = [];
  String? lastChanged;
  String? inputVariable;
  int steps = 0;

  static const maxSteps = 1000000;
  static const maxTrace = 2000;

  /// For tests: gives the values for Leggi instead of the console.
  Future<String> Function(String variable)? inputSource;

  int _token = 0;
  Completer<void>? _gate;
  Completer<String>? _input;
  final Map<String, Expr> _cache = {};

  bool get isActive =>
      state == RunState.running || state == RunState.paused || state == RunState.waitingInput;

  // ---------------------------------------------------------------- control

  /// Runs to the end (or continues a paused run).
  void run(Program p) {
    if (state == RunState.paused) {
      stepMode = false;
      _release();
      return;
    }
    if (!isActive) _start(p, step: false);
  }

  /// Runs the next block (starting a new run if needed).
  void step(Program p) {
    if (state == RunState.paused) {
      _release();
      return;
    }
    if (state == RunState.running) {
      stepMode = true; // pause at the next block
      return;
    }
    if (!isActive) _start(p, step: true);
  }

  void stop() {
    if (!isActive) return;
    _token++;
    _gate = null;
    _input = null;
    inputVariable = null;
    current = null;
    state = RunState.stopped;
    _info('Programma fermato.');
    notifyListeners();
  }

  /// Clears the console and the variables.
  void reset() {
    if (isActive) stop();
    state = RunState.idle;
    current = null;
    errorNode = null;
    errorMessage = null;
    console.clear();
    vars.clear();
    trace.clear();
    lastChanged = null;
    notifyListeners();
  }

  void provideInput(String text) {
    final c = _input;
    if (c == null || c.isCompleted) return;
    _input = null;
    c.complete(text);
  }

  void _release() {
    final g = _gate;
    _gate = null;
    if (g != null && !g.isCompleted) g.complete();
  }

  /// Checks every expression before running, so typos are found at once.
  /// Returns the first block with an error, or null.
  (Node, String)? check(Program p) {
    (Node, String)? found;
    void tryParse(Node n, String what, String src) {
      if (found != null) return;
      try {
        _parse(src);
      } on FlowError catch (e) {
        found = (n, '$what: ${e.message}');
      }
    }

    walk(p.body, (n) {
      switch (n) {
        case DeclareNode():
          if (n.nameList.isEmpty) found ??= (n, 'Dichiara: manca il nome della variabile');
          if (n.array) tryParse(n, 'Dimensione dell\'array', n.size);
        case AssignNode():
          if (n.variable.trim().isEmpty) found ??= (n, 'Assegna: manca la variabile');
          tryParse(n, 'Assegna', n.expression);
        case InputNode():
          if (n.variable.trim().isEmpty) found ??= (n, 'Leggi: manca la variabile');
        case OutputNode():
          tryParse(n, 'Scrivi', n.expression);
        case IfNode():
          tryParse(n, 'Se', n.expression);
        case WhileNode():
          tryParse(n, 'Mentre', n.expression);
        case DoNode():
          tryParse(n, 'Fai-Mentre', n.expression);
        case ForNode():
          if (n.variable.trim().isEmpty) found ??= (n, 'Per: manca la variabile');
          tryParse(n, 'Per (da)', n.start);
          tryParse(n, 'Per (a)', n.end);
          if (n.step.trim().isNotEmpty) tryParse(n, 'Per (passo)', n.step);
        default:
          break;
      }
    });
    return found;
  }

  Future<void> _start(Program p, {required bool step}) async {
    _token++;
    final tok = _token;
    stepMode = step;
    console.clear();
    vars.clear();
    trace.clear();
    lastChanged = null;
    current = null;
    errorNode = null;
    errorMessage = null;
    steps = 0;
    _cache.clear();
    final bad = check(p);
    if (bad != null) {
      _fail(bad.$1, bad.$2);
      return;
    }
    state = RunState.running;
    notifyListeners();
    try {
      await _exec(p.body, tok);
      if (tok != _token) return;
      current = null;
      state = RunState.finished;
      _info('Programma terminato.');
      notifyListeners();
    } on _Stopped {
      // stopped by the user or replaced by a new run
    } on FlowError catch (e) {
      if (tok != _token) return;
      _fail(current, e.message);
    } catch (e) {
      if (tok != _token) return;
      _fail(current, 'Errore inatteso: $e');
    }
  }

  /// Runs a whole program without the interface (used by tests).
  Future<void> runToEnd(Program p) async {
    speed = Speed.fast;
    await _start(p, step: false);
  }

  void _fail(Node? n, String msg) {
    errorNode = n;
    errorMessage = msg;
    current = n;
    state = RunState.error;
    inputVariable = null;
    _closeOutput();
    console.add(ConsoleLine('Errore: $msg', LineKind.error));
    notifyListeners();
  }

  void _info(String s) {
    _closeOutput();
    console.add(ConsoleLine(s, LineKind.info));
  }

  void _closeOutput() {
    if (console.isNotEmpty) console.last.open = false;
  }

  /// The text of everything written by Scrivi (used by tests).
  String get outputText {
    final b = StringBuffer();
    for (final l in console) {
      if (l.kind == LineKind.output) {
        b.write(l.text);
        if (!l.open) b.write('\n');
      }
    }
    return b.toString();
  }

  // ---------------------------------------------------------------- engine

  void _check(int tok) {
    if (tok != _token) throw _Stopped();
  }

  Future<void> _before(Node n, int tok) async {
    _check(tok);
    if (++steps > maxSteps) {
      throw FlowError('Il programma ha fatto più di $maxSteps passi: forse c\'è un ciclo infinito?');
    }
    current = n;
    if (stepMode) {
      state = RunState.paused;
      notifyListeners();
      final g = Completer<void>();
      _gate = g;
      await g.future;
      _check(tok);
      state = RunState.running;
      notifyListeners();
    } else if (speed.delay > Duration.zero) {
      notifyListeners();
      await Future<void>.delayed(speed.delay);
      _check(tok);
    } else if (steps % 1000 == 0) {
      notifyListeners();
      await Future<void>.delayed(Duration.zero);
      _check(tok);
    }
  }

  Expr _parse(String src) => _cache.putIfAbsent(src, () => parseExpr(src));

  VarSlot _slot(String name) {
    final s = vars[name.trim().toLowerCase()];
    if (s == null) {
      throw FlowError('La variabile «${name.trim()}» non è dichiarata (manca il blocco Dichiara)');
    }
    return s;
  }

  Object _get(String name) {
    final key = name.toLowerCase();
    final s = vars[key];
    if (s == null && key == 'pi') return 3.141592653589793;
    if (s == null) throw FlowError('La variabile «$name» non è dichiarata (manca il blocco Dichiara)');
    final v = s.value;
    if (v == null) throw FlowError('La variabile «${s.name}» non ha ancora un valore');
    if (v is List) throw FlowError('«${s.name}» è un array: scrivere ${s.name}[posizione]');
    return v;
  }

  Object _getIndex(String name, int i) {
    final s = _slot(name);
    final a = s.value;
    if (a is! List) throw FlowError('«${s.name}» non è un array');
    if (i < 0 || i >= a.length) throw FlowError('Posizione $i fuori da ${s.name} (va da 0 a ${a.length - 1})');
    final v = a[i];
    if (v == null) throw FlowError('${s.name}[$i] non ha ancora un valore');
    return v as Object;
  }

  int _sizeOf(String name) {
    final a = _slot(name).value;
    if (a is! List) throw FlowError('«$name» non è un array');
    return a.length;
  }

  Object _eval(String src) => evalExpr(_parse(src), _get, _getIndex, _sizeOf);

  Object _convert(VType t, Object v, String name, {required bool fromInput}) {
    switch (t) {
      case VType.integer:
        if (v is String) {
          if (!fromInput) throw FlowError('«$v» è una stringa: non va in $name, che è Intero');
          final n = int.tryParse(v.trim());
          if (n == null) throw FlowError('«$v» non è un numero intero');
          return n;
        }
        if (v is! num) throw FlowError('${fmt(v)} non va in $name, che è Intero');
        if (!isWhole(v)) {
          throw FlowError('${fmt(v)} non è un numero intero, ma $name è Intero (usare Reale o Int(...))');
        }
        return v.toInt();
      case VType.real:
        if (v is String) {
          if (!fromInput) throw FlowError('«$v» è una stringa: non va in $name, che è Reale');
          final n = double.tryParse(v.trim().replaceAll(',', '.'));
          if (n == null) throw FlowError('«$v» non è un numero');
          return n;
        }
        if (v is! num) throw FlowError('${fmt(v)} non va in $name, che è Reale');
        return v.toDouble();
      case VType.boolean:
        if (v is bool) return v;
        if (fromInput && v is String) {
          final s = v.trim().toLowerCase();
          if (s == 'true' || s == 'vero') return true;
          if (s == 'false' || s == 'falso') return false;
        }
        throw FlowError('«${fmt(v)}» non è vero o falso (true/false), ma $name è Booleano');
      case VType.string:
        if (v is String) return v;
        throw FlowError('${fmt(v)} non è una stringa, ma $name è Stringa (usare ToString o &)');
    }
  }

  final _indexed = RegExp(r'^\s*([^\[\]]+?)\s*\[(.+)\]\s*$');

  void _set(String target, Object v, {required bool fromInput}) {
    final m = _indexed.firstMatch(target);
    if (m != null) {
      final s = _slot(m[1]!);
      final a = s.value;
      if (a is! List) throw FlowError('«${s.name}» non è un array');
      final iv = _eval(m[2]!);
      if (iv is! num || !isWhole(iv)) throw FlowError('La posizione in ${s.name}[...] deve essere un numero intero');
      final i = iv.toInt();
      if (i < 0 || i >= a.length) throw FlowError('Posizione $i fuori da ${s.name} (va da 0 a ${a.length - 1})');
      a[i] = _convert(s.type, v, '${s.name}[$i]', fromInput: fromInput);
      lastChanged = s.name.toLowerCase();
    } else {
      final s = _slot(target);
      if (s.value is List) throw FlowError('«${s.name}» è un array: scrivere ${s.name}[posizione]');
      s.value = _convert(s.type, v, s.name, fromInput: fromInput);
      lastChanged = s.name.toLowerCase();
    }
  }

  void _record(String block) {
    if (trace.length >= maxTrace) return;
    trace.add(TraceRow(
      trace.length + 1,
      block,
      {for (final e in vars.entries) e.key: e.value.value == null ? '' : fmt(e.value.value)},
      lastChanged,
    ));
  }

  void _write(String s, bool newline) {
    if (console.isNotEmpty && console.last.kind == LineKind.output && console.last.open) {
      console.last.text += s;
      console.last.open = !newline;
    } else {
      console.add(ConsoleLine(s, LineKind.output, open: !newline));
    }
  }

  Future<String> _read(String variable, int tok) async {
    final src = inputSource;
    if (src != null) return src(variable);
    final c = Completer<String>();
    _input = c;
    inputVariable = variable;
    state = RunState.waitingInput;
    notifyListeners();
    final v = await c.future;
    _check(tok);
    inputVariable = null;
    state = RunState.running;
    return v;
  }

  Future<void> _exec(List<Node> list, int tok) async {
    for (final n in list) {
      switch (n) {
        case CommentNode():
          continue;
        case DeclareNode():
          await _before(n, tok);
          for (final name in n.nameList) {
            final key = name.toLowerCase();
            if (const ['and', 'or', 'not', 'mod', 'true', 'false'].contains(key)) {
              throw FlowError('«$name» è una parola riservata: scegliere un altro nome');
            }
            if (!RegExp(r'^[A-Za-z_À-ſ][A-Za-z0-9_À-ſ]*$').hasMatch(name)) {
              throw FlowError('«$name» non è un nome valido (lettere, cifre e _, senza spazi, non inizia con una cifra)');
            }
            Object? value;
            if (n.array) {
              final sz = _eval(n.size);
              if (sz is! num || !isWhole(sz) || sz < 1) throw FlowError('La dimensione di $name deve essere un intero positivo');
              value = List<Object?>.filled(sz.toInt(), null);
            }
            vars[key] = VarSlot(name, n.type, value);
          }
          lastChanged = null;
        case AssignNode():
          await _before(n, tok);
          _set(n.variable, _eval(n.expression), fromInput: false);
          _record('${n.variable} = ${n.expression}');
        case InputNode():
          await _before(n, tok);
          _slot(_indexed.firstMatch(n.variable)?[1] ?? n.variable); // declared?
          for (;;) {
            final text = await _read(n.variable.trim(), tok);
            _check(tok);
            _closeOutput();
            console.add(ConsoleLine(text, LineKind.input));
            try {
              _set(n.variable, text, fromInput: true);
              break;
            } on FlowError catch (e) {
              if (inputSource != null) rethrow;
              console.add(ConsoleLine('${e.message}: riprovare.', LineKind.error));
              notifyListeners();
            }
          }
          _record('Leggi ${n.variable}');
        case OutputNode():
          await _before(n, tok);
          _write(fmt(_eval(n.expression)), n.newline);
        case IfNode():
          await _before(n, tok);
          await _exec(truth(_eval(n.expression)) ? n.thenBody : n.elseBody, tok);
        case WhileNode():
          for (;;) {
            await _before(n, tok);
            if (!truth(_eval(n.expression))) break;
            await _exec(n.body, tok);
          }
        case DoNode():
          for (;;) {
            await _exec(n.body, tok);
            await _before(n, tok);
            if (!truth(_eval(n.expression))) break;
          }
        case ForNode():
          await _before(n, tok);
          final s = _slot(n.variable);
          final a = _eval(n.start), b = _eval(n.end);
          final st = n.step.trim().isEmpty ? 1 : _eval(n.step);
          if (a is! num || b is! num || st is! num) throw FlowError('Nel ciclo Per i valori devono essere numeri');
          if (st <= 0) throw FlowError('Il passo del ciclo Per deve essere maggiore di 0 (per scendere scegliere «decrescente»)');
          _set(n.variable, a, fromInput: false);
          _record('Per ${n.variable} = ${fmt(a)}');
          for (;;) {
            final v = s.value as num;
            if (n.descending ? v < b : v > b) break;
            await _exec(n.body, tok);
            await _before(n, tok);
            _set(n.variable, (s.value as num) + (n.descending ? -st : st), fromInput: false);
            _record('${n.variable} = ${n.variable} ${n.descending ? '-' : '+'} ${fmt(st)}');
          }
        case CallNode():
          await _before(n, tok);
          throw FlowError('Il blocco Chiama (funzioni) non è supportato da questa app');
        case UnknownNode():
          await _before(n, tok);
          throw FlowError('Il blocco «${n.tag}» non è supportato da questa app');
      }
    }
  }
}
