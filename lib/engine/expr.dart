/// Expressions: tokenizer, parser and evaluator, with the same rules as
/// Flowgorithm (numbers, "strings", true/false, + - * / % mod ^, & to join,
/// = == != <> < > <= >=, and or not, && || !, functions like Random).
library;

import 'dart:math' as math;

class FlowError implements Exception {
  FlowError(this.message);
  final String message;
  @override
  String toString() => message;
}

enum _K { num, str, bool, id, op }

class _Tok {
  _Tok(this.k, this.v);
  final _K k;
  final Object v;
}

/// Replaces the "smart" quotes that phone keyboards insert with plain ones.
String normalizeQuotes(String s) => s
    .replaceAll(RegExp('[“”„«»]'), '"')
    .replaceAll(RegExp('[‘’]'), "'");

final _ws = RegExp(r'\s');
final _digit = RegExp(r'[0-9.]');
final _numRe = RegExp(r'^(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?');
final _idStart = RegExp(r'[A-Za-z_À-ſ]');
final _idRe = RegExp(r'^[A-Za-z_À-ſ][A-Za-z0-9_À-ſ]*');

List<_Tok> _tokenize(String src) {
  final s = normalizeQuotes(src);
  final toks = <_Tok>[];
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (_ws.hasMatch(c)) {
      i++;
      continue;
    }
    if (c == '"' || c == "'") {
      final j = s.indexOf(c, i + 1);
      if (j < 0) throw FlowError('Virgolette non chiuse in: $src');
      toks.add(_Tok(_K.str, s.substring(i + 1, j)));
      i = j + 1;
      continue;
    }
    if (_digit.hasMatch(c)) {
      final m = _numRe.firstMatch(s.substring(i));
      if (m == null) throw FlowError('Numero non valido in: $src');
      toks.add(_Tok(_K.num, num.parse(m[0]!)));
      i += m[0]!.length;
      continue;
    }
    if (_idStart.hasMatch(c)) {
      final m = _idRe.firstMatch(s.substring(i))![0]!;
      final up = m.toUpperCase();
      if (up == 'AND' || up == 'OR' || up == 'NOT') {
        toks.add(_Tok(_K.op, up));
      } else if (up == 'MOD') {
        toks.add(_Tok(_K.op, '%'));
      } else if (up == 'TRUE' || up == 'FALSE') {
        toks.add(_Tok(_K.bool, up == 'TRUE'));
      } else {
        toks.add(_Tok(_K.id, m));
      }
      i += m.length;
      continue;
    }
    final two = i + 1 < s.length ? s.substring(i, i + 2) : '';
    const twos = {'==': '==', '!=': '!=', '<>': '!=', '<=': '<=', '>=': '>=', '&&': 'AND', '||': 'OR'};
    if (twos.containsKey(two)) {
      toks.add(_Tok(_K.op, twos[two]!));
      i += 2;
      continue;
    }
    if ('+-*/%^&<>=!(),[]'.contains(c)) {
      toks.add(_Tok(_K.op, c == '=' ? '==' : (c == '!' ? 'NOT' : c)));
      i++;
      continue;
    }
    throw FlowError('Carattere non valido «$c» in: $src');
  }
  return toks;
}

/// A parsed expression.
sealed class Expr {}

class Lit extends Expr {
  Lit(this.v);
  final Object v;
}

class Var extends Expr {
  Var(this.name);
  final String name;
}

class Idx extends Expr {
  Idx(this.name, this.index);
  final String name;
  final Expr index;
}

class Neg extends Expr {
  Neg(this.a);
  final Expr a;
}

class Not extends Expr {
  Not(this.a);
  final Expr a;
}

class Call extends Expr {
  Call(this.f, this.args);
  final String f;
  final List<Expr> args;
}

class Bin extends Expr {
  Bin(this.op, this.a, this.b);
  final String op;
  final Expr a, b;
}

const _prec = {
  'OR': 1,
  'AND': 2,
  '==': 4,
  '!=': 4,
  '<': 4,
  '>': 4,
  '<=': 4,
  '>=': 4,
  '&': 5,
  '+': 6,
  '-': 6,
  '*': 7,
  '/': 7,
  '%': 7,
  '^': 9,
};

/// Parses an expression; throws [FlowError] with a message in Italian.
Expr parseExpr(String src) {
  if (src.trim().isEmpty) throw FlowError('Espressione vuota');
  final t = _tokenize(src);
  var p = 0;
  _Tok? peek() => p < t.length ? t[p] : null;
  _Tok? next() => p < t.length ? t[p++] : null;
  bool isOp(_Tok? x, String v) => x != null && x.k == _K.op && x.v == v;
  void expect(String v) {
    final x = next();
    if (!isOp(x, v)) throw FlowError('Manca «$v» in: $src');
  }

  late Expr Function(int) expr;
  Expr primary() {
    final x = next();
    if (x == null) throw FlowError('Espressione incompleta: $src');
    switch (x.k) {
      case _K.num:
      case _K.str:
      case _K.bool:
        return Lit(x.v);
      case _K.op:
        if (x.v == '(') {
          final e = expr(0);
          expect(')');
          return e;
        }
        if (x.v == '-') return Neg(primary());
        if (x.v == '+') return primary();
        if (x.v == 'NOT') return Not(expr(3));
        throw FlowError('Non capisco «${x.v}» in: $src');
      case _K.id:
        final name = x.v as String;
        if (isOp(peek(), '(')) {
          next();
          final args = <Expr>[];
          if (!isOp(peek(), ')')) {
            args.add(expr(0));
            while (isOp(peek(), ',')) {
              next();
              args.add(expr(0));
            }
          }
          expect(')');
          return Call(name, args);
        }
        if (isOp(peek(), '[')) {
          next();
          final i = expr(0);
          expect(']');
          return Idx(name, i);
        }
        return Var(name);
    }
  }

  expr = (int min) {
    var left = primary();
    for (;;) {
      final x = peek();
      if (x == null || x.k != _K.op || !_prec.containsKey(x.v)) break;
      final pr = _prec[x.v]!;
      if (pr < min) break;
      next();
      final right = expr(x.v == '^' ? pr : pr + 1);
      left = Bin(x.v as String, left, right);
    }
    return left;
  };

  final e = expr(0);
  if (p < t.length) {
    final x = t[p];
    throw FlowError('Qualcosa in più alla fine («${x.v}») in: $src');
  }
  return e;
}

/// Names of the variables used in an expression (for hints and checks).
Set<String> variablesIn(Expr e) {
  final out = <String>{};
  void go(Expr e) {
    switch (e) {
      case Var():
        out.add(e.name);
      case Idx():
        out.add(e.name);
        go(e.index);
      case Neg():
        go(e.a);
      case Not():
        go(e.a);
      case Call():
        e.args.forEach(go);
      case Bin():
        go(e.a);
        go(e.b);
      case Lit():
        break;
    }
  }

  go(e);
  return out;
}

/// How values are written in the console: whole numbers without decimals,
/// booleans as true/false.
String fmt(Object? v) {
  if (v == null) return '';
  if (v is bool) return v ? 'true' : 'false';
  if (v is num) {
    if (v.isNaN) return 'NaN';
    if (v.isInfinite) return v > 0 ? 'Infinity' : '-Infinity';
    if (v.abs() >= 1e15) return v.toString();
    var s = v.toStringAsFixed(9);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    }
    if (s == '-0') s = '0';
    return s;
  }
  if (v is List) return '[${v.map((x) => x == null ? '' : fmt(x)).join(', ')}]';
  return v.toString();
}

bool isWhole(num v) => v.isFinite && v == v.truncateToDouble();

String _typeName(Object v) => switch (v) {
      bool() => 'un valore vero/falso',
      num() => 'un numero',
      String() => 'una stringa',
      _ => 'un valore',
    };

final _rnd = math.Random();

/// Evaluates [e]. [lookup] returns the value of a variable (or throws).
Object evalExpr(Expr e, Object Function(String name) lookup,
    Object Function(String name, int index) lookupIndex, int Function(String name) sizeOf) {
  Object ev(Expr e) {
    switch (e) {
      case Lit():
        return e.v;
      case Var():
        return lookup(e.name);
      case Idx():
        final i = ev(e.index);
        if (i is! num || !isWhole(i)) throw FlowError('L\'indice di ${e.name} deve essere un numero intero');
        return lookupIndex(e.name, i.toInt());
      case Neg():
        final a = ev(e.a);
        if (a is! num) throw FlowError('Il segno meno va davanti a un numero, non a ${_typeName(a)}');
        return -a;
      case Not():
        return !_truth(ev(e.a));
      case Call():
        return _call(e, ev, sizeOf);
      case Bin():
        if (e.op == 'AND') return _truth(ev(e.a)) && _truth(ev(e.b));
        if (e.op == 'OR') return _truth(ev(e.a)) || _truth(ev(e.b));
        final a = ev(e.a), b = ev(e.b);
        switch (e.op) {
          case '&':
            return fmt(a) + fmt(b);
          case '+':
            if (a is String || b is String) return fmt(a) + fmt(b);
            return _n(a, '+') + _n(b, '+');
          case '-':
            return _n(a, '-') - _n(b, '-');
          case '*':
            return _n(a, '*') * _n(b, '*');
          case '/':
            final d = _n(b, '/');
            if (d == 0) throw FlowError('Divisione per zero');
            return _n(a, '/') / d;
          case '%':
            final d = _n(b, 'mod');
            if (d == 0) throw FlowError('Resto (mod) di una divisione per zero');
            return _n(a, 'mod').remainder(d);
          case '^':
            return math.pow(_n(a, '^'), _n(b, '^'));
          case '==':
            return _eq(a, b);
          case '!=':
            return !_eq(a, b);
          case '<':
            return _cmp(a, b, e.op) < 0;
          case '>':
            return _cmp(a, b, e.op) > 0;
          case '<=':
            return _cmp(a, b, e.op) <= 0;
          case '>=':
            return _cmp(a, b, e.op) >= 0;
        }
        throw FlowError('Operatore sconosciuto ${e.op}');
    }
  }

  return ev(e);
}

bool _eq(Object a, Object b) {
  if (a is num && b is num) return a == b;
  return a == b;
}

int _cmp(Object a, Object b, String op) {
  if (a is num && b is num) return a.compareTo(b);
  if (a is String && b is String) return a.compareTo(b);
  throw FlowError('Non si può confrontare ${_typeName(a)} con ${_typeName(b)} usando $op');
}

num _n(Object v, String op) {
  if (v is num) return v;
  throw FlowError('L\'operatore $op vuole numeri, ma ha trovato ${_typeName(v)} («${fmt(v)}»). Per unire testi usare &');
}

bool truth(Object v) => _truth(v);

bool _truth(Object v) {
  if (v is bool) return v;
  throw FlowError('La condizione deve essere vera o falsa, ma vale ${fmt(v)}');
}

Object _call(Call c, Object Function(Expr) ev, int Function(String) sizeOf) {
  final f = c.f.toLowerCase();
  if (f == 'size') {
    if (c.args.length != 1 || c.args[0] is! Var) throw FlowError('Size vuole il nome di un array');
    return sizeOf((c.args[0] as Var).name);
  }
  final args = c.args.map(ev).toList();
  void count(int n) {
    if (args.length != n) {
      throw FlowError('${c.f} vuole $n ${n == 1 ? 'valore' : 'valori'} tra parentesi');
    }
  }

  num n(int i) => _n(args[i], c.f);
  switch (f) {
    case 'abs':
      count(1);
      return n(0).abs();
    case 'int':
      count(1);
      return n(0).truncate();
    case 'sqrt':
      count(1);
      return math.sqrt(n(0));
    case 'sgn':
      count(1);
      return n(0).sign.toInt();
    case 'sin':
      count(1);
      return math.sin(n(0));
    case 'cos':
      count(1);
      return math.cos(n(0));
    case 'tan':
      count(1);
      return math.tan(n(0));
    case 'arcsin':
      count(1);
      return math.asin(n(0));
    case 'arccos':
      count(1);
      return math.acos(n(0));
    case 'arctan':
      count(1);
      return math.atan(n(0));
    case 'log':
      count(1);
      return math.log(n(0));
    case 'log10':
      count(1);
      return math.log(n(0)) / math.ln10;
    case 'random':
      count(1);
      final m = n(0);
      if (!isWhole(m) || m < 1) throw FlowError('Random vuole un numero intero maggiore di 0');
      return _rnd.nextInt(m.toInt());
    case 'len':
      count(1);
      return fmt(args[0]).length;
    case 'char':
      count(2);
      final s = fmt(args[0]);
      final i = n(1);
      if (!isWhole(i) || i < 0 || i >= s.length) {
        throw FlowError('Char: la posizione ${fmt(i)} è fuori dalla stringa «$s»');
      }
      return s[i.toInt()];
    case 'tochar':
      count(1);
      return String.fromCharCode(n(0).toInt());
    case 'tocode':
      count(1);
      final s = fmt(args[0]);
      if (s.isEmpty) throw FlowError('ToCode: stringa vuota');
      return s.codeUnitAt(0);
    case 'tointeger':
      count(1);
      final v = args[0];
      if (v is num) return v.truncate();
      final r = int.tryParse(fmt(v).trim());
      if (r == null) throw FlowError('ToInteger: «${fmt(v)}» non è un numero intero');
      return r;
    case 'toreal':
      count(1);
      final v = args[0];
      if (v is num) return v.toDouble();
      final r = double.tryParse(fmt(v).trim().replaceAll(',', '.'));
      if (r == null) throw FlowError('ToReal: «${fmt(v)}» non è un numero');
      return r;
    case 'tostring':
      count(1);
      return fmt(args[0]);
    case 'tofixed':
      count(2);
      final d = n(1);
      if (!isWhole(d) || d < 0 || d > 20) throw FlowError('ToFixed: il numero di decimali deve essere tra 0 e 20');
      return n(0).toStringAsFixed(d.toInt());
  }
  throw FlowError('Funzione sconosciuta: ${c.f}');
}
