/// Runs a program block by block: all at once, slowly or one step at a time,
/// with the console, the variable table and the trace table.
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../app/i18n.dart';
import '../model/program.dart';
import 'expr.dart';

enum RunState { idle, running, paused, waitingInput, finished, error, stopped }

enum Speed {
  fast('Veloce', 'Fast', Duration.zero),
  medium('Media', 'Medium', Duration(milliseconds: 350)),
  slow('Lenta', 'Slow', Duration(milliseconds: 900));

  const Speed(this.it, this.en, this.delay);
  final String it, en;
  final Duration delay;
  String get label => tr(it, en);
}

/// A question asked during step-by-step mode, before a block runs:
/// the value a variable will get, or whether a condition is true.
class Question {
  Question.value(this.node, this.target, this.expected) : condition = null;
  Question.condition(this.node, String this.condition, bool value)
      : target = null,
        expected = value;
  final Node node;
  final String? target; // variable that gets the value
  final String? condition;
  final Object? expected;
  String? given;
  bool? correct;
  bool get isCondition => condition != null;
  bool get answered => correct != null;
  String get expectedText => isCondition ? (expected == true ? tr('vera', 'true') : tr('falsa', 'false')) : fmt(expected);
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

  /// Step-by-step with questions: before an assignment or a condition the
  /// student guesses the result.
  bool quiz = false;
  Question? question;
  int quizRight = 0, quizAsked = 0;
  bool get _quizzing => stepMode && quiz && inputSource == null;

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
    question = null;
    state = RunState.stopped;
    _info(tr('Programma fermato.', 'Program stopped.'));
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
    question = null;
    notifyListeners();
  }

  /// Checks the student's answer to the current question.
  void answer(String text) {
    final q = question;
    if (q == null || q.answered) return;
    q.given = text.trim();
    q.correct = _same(q.expected, q.given!);
    quizAsked++;
    if (q.correct!) quizRight++;
    notifyListeners();
  }

  static bool _same(Object? expected, String given) {
    var g = normalizeQuotes(given).trim();
    if (expected is bool) {
      final l = g.toLowerCase();
      return expected == const {'vero', 'vera', 'true', 'v', 't', 'si', 'sì', 'yes'}.contains(l);
    }
    if (expected is num) {
      final n = num.tryParse(g.replaceAll(',', '.'));
      return n != null && (n - expected).abs() < 1e-9;
    }
    if (g.length >= 2 && g.startsWith('"') && g.endsWith('"')) g = g.substring(1, g.length - 1);
    return g == fmt(expected);
  }

  Future<void> _ask(Question q, int tok) async {
    question = q;
    state = RunState.paused;
    notifyListeners();
    final g = Completer<void>();
    _gate = g;
    await g.future;
    _check(tok);
    question = null;
    state = RunState.running;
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
          if (n.nameList.isEmpty) found ??= (n, tr('Dichiara: manca il nome della variabile', 'Declare: the variable name is missing'));
          if (n.array) tryParse(n, tr('Dimensione dell\'array', 'Array size'), n.size);
        case AssignNode():
          if (n.variable.trim().isEmpty) found ??= (n, tr('Assegna: manca la variabile', 'Assign: the variable is missing'));
          tryParse(n, blockName(n), n.expression);
        case InputNode():
          if (n.variable.trim().isEmpty) found ??= (n, tr('Leggi: manca la variabile', 'Input: the variable is missing'));
        case OutputNode():
          tryParse(n, blockName(n), n.expression);
        case IfNode():
          tryParse(n, blockName(n), n.expression);
        case WhileNode():
          tryParse(n, blockName(n), n.expression);
        case DoNode():
          tryParse(n, blockName(n), n.expression);
        case ForNode():
          if (n.variable.trim().isEmpty) found ??= (n, tr('Per: manca la variabile', 'For: the variable is missing'));
          tryParse(n, tr('Per (da)', 'For (from)'), n.start);
          tryParse(n, tr('Per (a)', 'For (to)'), n.end);
          if (n.step.trim().isNotEmpty) tryParse(n, tr('Per (passo)', 'For (step)'), n.step);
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
    question = null;
    quizRight = 0;
    quizAsked = 0;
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
      _info(tr('Programma terminato.', 'Program finished.'));
      notifyListeners();
    } on _Stopped {
      // stopped by the user or replaced by a new run
    } on FlowError catch (e) {
      if (tok != _token) return;
      _fail(current, e.message);
    } catch (e) {
      if (tok != _token) return;
      _fail(current, tr('Errore inatteso: $e', 'Unexpected error: $e'));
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
    question = null;
    console.add(ConsoleLine('${tr('Errore', 'Error')}: $msg', LineKind.error));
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

  /// Before a block: highlights it and waits (step mode) or slows down.
  /// With [askable] in quiz mode the question that follows is the pause.
  Future<void> _before(Node n, int tok, {bool askable = false}) async {
    _check(tok);
    if (++steps > maxSteps) {
      throw FlowError(tr('Il programma ha fatto più di $maxSteps passi: forse c\'è un ciclo infinito?', 'The program took more than $maxSteps steps: maybe there is an infinite loop?'));
    }
    current = n;
    if (askable && _quizzing) {
      notifyListeners();
    } else if (stepMode) {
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
      throw FlowError(tr('La variabile «${name.trim()}» non è dichiarata (manca il blocco Dichiara)', 'The variable «${name.trim()}» is not declared (a Declare block is missing)'));
    }
    return s;
  }

  Object _get(String name) {
    final key = name.toLowerCase();
    final s = vars[key];
    if (s == null && key == 'pi') return 3.141592653589793;
    if (s == null) throw FlowError(tr('La variabile «$name» non è dichiarata (manca il blocco Dichiara)', 'The variable «$name» is not declared (a Declare block is missing)'));
    final v = s.value;
    if (v == null) throw FlowError(tr('La variabile «${s.name}» non ha ancora un valore', 'The variable «${s.name}» has no value yet'));
    if (v is List) throw FlowError(tr('«${s.name}» è un array: scrivere ${s.name}[posizione]', '«${s.name}» is an array: write ${s.name}[position]'));
    return v;
  }

  Object _getIndex(String name, int i) {
    final s = _slot(name);
    final a = s.value;
    if (a is! List) throw FlowError(tr('«${s.name}» non è un array', '«${s.name}» is not an array'));
    if (i < 0 || i >= a.length) throw FlowError(tr('Posizione $i fuori da ${s.name} (va da 0 a ${a.length - 1})', 'Position $i is outside ${s.name} (it goes from 0 to ${a.length - 1})'));
    final v = a[i];
    if (v == null) throw FlowError(tr('${s.name}[$i] non ha ancora un valore', '${s.name}[$i] has no value yet'));
    return v as Object;
  }

  int _sizeOf(String name) {
    final a = _slot(name).value;
    if (a is! List) throw FlowError(tr('«$name» non è un array', '«$name» is not an array'));
    return a.length;
  }

  Object _eval(String src) => evalExpr(_parse(src), _get, _getIndex, _sizeOf);

  Object _convert(VType t, Object v, String name, {required bool fromInput}) {
    switch (t) {
      case VType.integer:
        if (v is String) {
          if (!fromInput) throw FlowError(tr('«$v» è una stringa: non va in $name, che è Intero', '«$v» is a string: it does not fit in $name, which is Integer'));
          final n = int.tryParse(v.trim());
          if (n == null) throw FlowError(tr('«$v» non è un numero intero', '«$v» is not a whole number'));
          return n;
        }
        if (v is! num) throw FlowError(tr('${fmt(v)} non va in $name, che è Intero', '${fmt(v)} does not fit in $name, which is Integer'));
        if (!isWhole(v)) {
          throw FlowError(tr('${fmt(v)} non è un numero intero, ma $name è Intero (usare Reale o Int(...))', '${fmt(v)} is not a whole number, but $name is Integer (use Real or Int(...))'));
        }
        return v.toInt();
      case VType.real:
        if (v is String) {
          if (!fromInput) throw FlowError(tr('«$v» è una stringa: non va in $name, che è Reale', '«$v» is a string: it does not fit in $name, which is Real'));
          final n = double.tryParse(v.trim().replaceAll(',', '.'));
          if (n == null) throw FlowError(tr('«$v» non è un numero', '«$v» is not a number'));
          return n;
        }
        if (v is! num) throw FlowError(tr('${fmt(v)} non va in $name, che è Reale', '${fmt(v)} does not fit in $name, which is Real'));
        return v.toDouble();
      case VType.boolean:
        if (v is bool) return v;
        if (fromInput && v is String) {
          final s = v.trim().toLowerCase();
          if (s == 'true' || s == 'vero') return true;
          if (s == 'false' || s == 'falso') return false;
        }
        throw FlowError(tr('«${fmt(v)}» non è vero o falso (true/false), ma $name è Booleano', '«${fmt(v)}» is not true or false, but $name is Boolean'));
      case VType.string:
        if (v is String) return v;
        throw FlowError(tr('${fmt(v)} non è una stringa, ma $name è Stringa (usare ToString o &)', '${fmt(v)} is not a string, but $name is String (use ToString or &)'));
    }
  }

  final _indexed = RegExp(r'^\s*([^\[\]]+?)\s*\[(.+)\]\s*$');

  void _set(String target, Object v, {required bool fromInput}) {
    final m = _indexed.firstMatch(target);
    if (m != null) {
      final s = _slot(m[1]!);
      final a = s.value;
      if (a is! List) throw FlowError(tr('«${s.name}» non è un array', '«${s.name}» is not an array'));
      final iv = _eval(m[2]!);
      if (iv is! num || !isWhole(iv)) throw FlowError(tr('La posizione in ${s.name}[...] deve essere un numero intero', 'The position in ${s.name}[...] must be a whole number'));
      final i = iv.toInt();
      if (i < 0 || i >= a.length) throw FlowError(tr('Posizione $i fuori da ${s.name} (va da 0 a ${a.length - 1})', 'Position $i is outside ${s.name} (it goes from 0 to ${a.length - 1})'));
      a[i] = _convert(s.type, v, '${s.name}[$i]', fromInput: fromInput);
      lastChanged = s.name.toLowerCase();
    } else {
      final s = _slot(target);
      if (s.value is List) throw FlowError(tr('«${s.name}» è un array: scrivere ${s.name}[posizione]', '«${s.name}» is an array: write ${s.name}[position]'));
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
              throw FlowError(tr('«$name» è una parola riservata: scegliere un altro nome', '«$name» is a reserved word: choose another name'));
            }
            if (!RegExp(r'^[A-Za-z_À-ſ][A-Za-z0-9_À-ſ]*$').hasMatch(name)) {
              throw FlowError(tr('«$name» non è un nome valido (lettere, cifre e _, senza spazi, non inizia con una cifra)', '«$name» is not a valid name (letters, digits and _, no spaces, not starting with a digit)'));
            }
            Object? value;
            if (n.array) {
              final sz = _eval(n.size);
              if (sz is! num || !isWhole(sz) || sz < 1) throw FlowError(tr('La dimensione di $name deve essere un intero positivo', 'The size of $name must be a positive whole number'));
              value = List<Object?>.filled(sz.toInt(), null);
            }
            vars[key] = VarSlot(name, n.type, value);
          }
          lastChanged = null;
        case AssignNode():
          await _before(n, tok, askable: !n.expression.toLowerCase().contains('random'));
          final v = _eval(n.expression);
          // A random value cannot be guessed: no question there.
          if (_quizzing && !n.expression.toLowerCase().contains('random')) {
            await _ask(Question.value(n, n.variable.trim(), v), tok);
          }
          _set(n.variable, v, fromInput: false);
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
              console.add(ConsoleLine('${e.message}: ${tr('riprovare', 'try again')}.', LineKind.error));
              notifyListeners();
            }
          }
          _record('${tr('Leggi', 'Input')} ${n.variable}');
        case OutputNode():
          await _before(n, tok);
          _write(fmt(_eval(n.expression)), n.newline);
        case IfNode():
          await _before(n, tok, askable: true);
          final c = await _cond(n, n.expression, tok);
          await _exec(c ? n.thenBody : n.elseBody, tok);
        case WhileNode():
          for (;;) {
            await _before(n, tok, askable: true);
            if (!await _cond(n, n.expression, tok)) break;
            await _exec(n.body, tok);
          }
        case DoNode():
          for (;;) {
            await _exec(n.body, tok);
            await _before(n, tok, askable: true);
            if (!await _cond(n, n.expression, tok)) break;
          }
        case ForNode():
          await _before(n, tok);
          final s = _slot(n.variable);
          final a = _eval(n.start), b = _eval(n.end);
          final st = n.step.trim().isEmpty ? 1 : _eval(n.step);
          if (a is! num || b is! num || st is! num) throw FlowError(tr('Nel ciclo Per i valori devono essere numeri', 'In a For loop the values must be numbers'));
          if (st <= 0) throw FlowError(tr('Il passo del ciclo Per deve essere maggiore di 0 (per scendere scegliere «decrescente»)', 'The step of a For loop must be greater than 0 (to count down choose «down»)'));
          _set(n.variable, a, fromInput: false);
          _record('${tr('Per', 'For')} ${n.variable} = ${fmt(a)}');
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
          throw FlowError(tr('Il blocco Chiama (funzioni) non è supportato da questa app', 'The Call block (functions) is not supported by this app'));
        case UnknownNode():
          await _before(n, tok);
          throw FlowError(tr('Il blocco «${n.tag}» non è supportato da questa app', 'The block «${n.tag}» is not supported by this app'));
      }
    }
  }

  Future<bool> _cond(Node n, String expr, int tok) async {
    final c = truth(_eval(expr));
    if (_quizzing) await _ask(Question.condition(n, expr.trim(), c), tok);
    return c;
  }
}
