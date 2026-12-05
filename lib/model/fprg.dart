/// Reading and writing .fprg files (the XML format used by Flowgorithm),
/// so files open in both programs.
library;

import 'package:xml/xml.dart';

import 'program.dart';

class FprgException implements Exception {
  FprgException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Parses the text of a .fprg file.
Program parseFprg(String text) {
  var src = text;
  if (src.startsWith('﻿')) src = src.substring(1);
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(src);
  } on XmlException catch (e) {
    throw FprgException('Il file non è un XML valido (${e.message}).');
  }
  final root = doc.rootElement;
  if (root.name.local != 'flowgorithm') {
    throw FprgException('Questo file non è un diagramma .fprg (manca <flowgorithm>).');
  }
  final attrs = <String, String>{};
  final at = root.getElement('attributes');
  if (at != null) {
    for (final a in at.findElements('attribute')) {
      final n = a.getAttribute('name');
      if (n != null) attrs[n] = a.getAttribute('value') ?? '';
    }
  }
  for (final k in ['name', 'authors', 'about']) {
    attrs.putIfAbsent(k, () => '');
  }
  List<Node> body = [];
  final others = <String>[];
  for (final f in root.findElements('function')) {
    if ((f.getAttribute('name') ?? '') == 'Main' && body.isEmpty) {
      final b = f.getElement('body');
      body = b == null ? [] : _body(b);
    } else {
      others.add(f.toXmlString(pretty: true, indent: '    '));
    }
  }
  return Program(
    attributes: attrs,
    body: body,
    fileVersion: root.getAttribute('fileversion') ?? '3.0',
    otherFunctions: others,
  );
}

List<Node> _body(XmlElement parent) => parent.childElements.map(_node).toList();

Node _node(XmlElement e) {
  String a(String k) => e.getAttribute(k) ?? '';
  switch (e.name.local) {
    case 'declare':
      return DeclareNode(
          names: a('name'), type: VType.fromFprg(a('type')), array: a('array') == 'True', size: a('size'));
    case 'assign':
      return AssignNode(variable: a('variable'), expression: a('expression'));
    case 'input':
      return InputNode(variable: a('variable'));
    case 'output':
      return OutputNode(expression: a('expression'), newline: a('newline') != 'False');
    case 'comment':
      return CommentNode(text: a('text'));
    case 'call':
      return CallNode(expression: a('expression'));
    case 'if':
      final th = e.getElement('then');
      final el = e.getElement('else');
      return IfNode(
          expression: a('expression'),
          thenBody: th == null ? [] : _body(th),
          elseBody: el == null ? [] : _body(el));
    case 'while':
      return WhileNode(expression: a('expression'), body: _body(e));
    case 'do':
      return DoNode(expression: a('expression'), body: _body(e));
    case 'for':
      return ForNode(
          variable: a('variable'),
          start: a('start'),
          end: a('end'),
          descending: a('direction') == 'dec',
          step: e.getAttribute('step') ?? '1',
          body: _body(e));
    default:
      return UnknownNode(e.name.local, e.toXmlString());
  }
}

String _enc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('"', '&quot;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('\n', '&#10;')
    .replaceAll('\r', '');

/// The "saved" date in the style Flowgorithm writes it: 2026-12-05 06:30:00 PM.
String savedStamp(DateTime t) {
  String p(int x) => x.toString().padLeft(2, '0');
  final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final ampm = t.hour < 12 ? 'AM' : 'PM';
  return '${t.year}-${p(t.month)}-${p(t.day)} ${p(h12)}:${p(t.minute)}:${p(t.second)} $ampm';
}

/// Writes the program as the text of a .fprg file. With [stamp] null the
/// "saved" attribute is left as it is (used for undo snapshots).
String writeFprg(Program p, {DateTime? stamp}) {
  final attrs = Map<String, String>.of(p.attributes);
  if (stamp != null) attrs['saved'] = savedStamp(stamp);
  final b = StringBuffer()
    ..writeln('<?xml version="1.0"?>')
    ..writeln('<flowgorithm fileversion="${_enc(p.fileVersion)}">')
    ..writeln('    <attributes>');
  attrs.forEach((k, v) => b.writeln('        <attribute name="${_enc(k)}" value="${_enc(v)}"/>'));
  b
    ..writeln('    </attributes>')
    ..writeln('    <function name="Main" type="None" variable="">')
    ..writeln('        <parameters/>');
  if (p.body.isEmpty) {
    b.writeln('        <body/>');
  } else {
    b.writeln('        <body>');
    _writeBody(b, p.body, '            ');
    b.writeln('        </body>');
  }
  b.writeln('    </function>');
  for (final f in p.otherFunctions) {
    for (final line in f.split('\n')) {
      b.writeln('    $line');
    }
  }
  b.writeln('</flowgorithm>');
  return b.toString();
}

void _writeBody(StringBuffer b, List<Node> body, String ind) {
  for (final n in body) {
    switch (n) {
      case DeclareNode():
        b.writeln('$ind<declare name="${_enc(n.names)}" type="${n.type.fprg}" '
            'array="${n.array ? 'True' : 'False'}" size="${_enc(n.array ? n.size : '')}"/>');
      case AssignNode():
        b.writeln('$ind<assign variable="${_enc(n.variable)}" expression="${_enc(n.expression)}"/>');
      case InputNode():
        b.writeln('$ind<input variable="${_enc(n.variable)}"/>');
      case OutputNode():
        b.writeln('$ind<output expression="${_enc(n.expression)}" newline="${n.newline ? 'True' : 'False'}"/>');
      case CommentNode():
        b.writeln('$ind<comment text="${_enc(n.text)}"/>');
      case CallNode():
        b.writeln('$ind<call expression="${_enc(n.expression)}"/>');
      case IfNode():
        b.writeln('$ind<if expression="${_enc(n.expression)}">');
        _container(b, 'then', n.thenBody, '$ind    ');
        _container(b, 'else', n.elseBody, '$ind    ');
        b.writeln('$ind</if>');
      case WhileNode():
        _loop(b, '<while expression="${_enc(n.expression)}"', 'while', n.body, ind);
      case DoNode():
        _loop(b, '<do expression="${_enc(n.expression)}"', 'do', n.body, ind);
      case ForNode():
        _loop(
            b,
            '<for variable="${_enc(n.variable)}" start="${_enc(n.start)}" end="${_enc(n.end)}" '
            'direction="${n.descending ? 'dec' : 'inc'}" step="${_enc(n.step.trim().isEmpty ? '1' : n.step)}"',
            'for',
            n.body,
            ind);
      case UnknownNode():
        b.writeln('$ind${n.xml}');
    }
  }
}

void _container(StringBuffer b, String tag, List<Node> body, String ind) {
  if (body.isEmpty) {
    b.writeln('$ind<$tag/>');
  } else {
    b.writeln('$ind<$tag>');
    _writeBody(b, body, '$ind    ');
    b.writeln('$ind</$tag>');
  }
}

void _loop(StringBuffer b, String open, String tag, List<Node> body, String ind) {
  if (body.isEmpty) {
    b.writeln('$ind$open/>');
  } else {
    b.writeln('$ind$open>');
    _writeBody(b, body, '$ind    ');
    b.writeln('$ind</$tag>');
  }
}
