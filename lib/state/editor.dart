/// The program being edited: changes, undo/redo, clipboard and saving in
/// the browser (localStorage). Nothing leaves the device.
library;

import 'package:flutter/foundation.dart';

import '../model/fprg.dart';
import '../model/program.dart';
import '../platform/io.dart';

const _kCurrent = 'algory.corrente';
const _kFileName = 'algory.nomefile';
const _kSavedPrefix = 'algory.salvato.';

class Editor extends ChangeNotifier {
  Editor() {
    final saved = storageGet(_kCurrent);
    if (saved != null) {
      try {
        program = parseFprg(saved);
        fileName = storageGet(_kFileName) ?? '';
      } catch (_) {}
    }
  }

  Program program = Program();
  String fileName = ''; // without .fprg
  int version = 0;
  int loadCount = 0; // another program was loaded
  Node? clipboard;
  final _undo = <String>[];
  final _redo = <String>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void _changed() {
    version++;
    storageSet(_kCurrent, writeFprg(program));
    storageSet(_kFileName, fileName);
    notifyListeners();
  }

  void _snapshot() {
    _undo.add(writeFprg(program));
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
  }

  /// Applies a change that can be undone.
  void change(void Function() f) {
    _snapshot();
    f();
    _changed();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(writeFprg(program));
    program = parseFprg(_undo.removeLast());
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(writeFprg(program));
    program = parseFprg(_redo.removeLast());
    _changed();
  }

  void load(Program p, String name) {
    _snapshot();
    program = p;
    fileName = name;
    loadCount++;
    _changed();
  }

  void newProgram() => load(Program(), '');

  /// Renames the program: the title inside the file and the file name.
  void rename(String title) {
    final t = title.trim();
    change(() {
      program.name = t;
      fileName = t.replaceAll(RegExp(r'\.fprg$', caseSensitive: false), '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    });
  }

  /// Moves [n] to position [index] of [list] (a "+" point).
  void moveTo(Node n, List<Node> list, int index) {
    final loc = locate(n);
    if (loc == null) return;
    final (from, i) = loc;
    change(() {
      from.removeAt(i);
      var j = index;
      if (identical(from, list) && i < j) j--;
      list.insert(j.clamp(0, list.length), n);
    });
  }

  /// Puts a copy of [n] right after it.
  void duplicate(Node n) {
    final loc = locate(n);
    if (loc == null) return;
    change(() => loc.$1.insert(loc.$2 + 1, n.clone()));
  }

  void insert(List<Node> list, int index, Node n) => change(() => list.insert(index.clamp(0, list.length), n));

  void remove(Node n) => change(() => _removeFrom(program.body, n));

  bool _removeFrom(List<Node> list, Node n) {
    for (var i = 0; i < list.length; i++) {
      if (identical(list[i], n)) {
        list.removeAt(i);
        return true;
      }
      for (final c in childLists(list[i])) {
        if (_removeFrom(c, n)) return true;
      }
    }
    return false;
  }

  /// Moves a block one place up or down in its list.
  void move(Node n, int delta) {
    final (list, i) = locate(n) ?? (null, -1);
    if (list == null) return;
    final j = i + delta;
    if (j < 0 || j >= list.length) return;
    change(() {
      list.removeAt(i);
      list.insert(j, n);
    });
  }

  (List<Node>, int)? locate(Node n, [List<Node>? list]) {
    final l = list ?? program.body;
    for (var i = 0; i < l.length; i++) {
      if (identical(l[i], n)) return (l, i);
      for (final c in childLists(l[i])) {
        final r = locate(n, c);
        if (r != null) return r;
      }
    }
    return null;
  }

  /// Names of the declared variables (for the hint buttons).
  List<String> declaredNames() {
    final out = <String>[];
    walk(program.body, (n) {
      if (n is DeclareNode) {
        for (final x in n.nameList) {
          if (!out.contains(x)) out.add(x);
        }
      }
    });
    return out;
  }

  /// Text of the .fprg file to save.
  String fileText() => writeFprg(program, stamp: DateTime.now());

  // --------------------------------------------- programs saved in the browser

  List<String> savedNames() =>
      storageKeys().where((k) => k.startsWith(_kSavedPrefix)).map((k) => k.substring(_kSavedPrefix.length)).toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  void saveInBrowser(String name) {
    storageSet('$_kSavedPrefix$name', writeFprg(program, stamp: DateTime.now()));
    fileName = name;
    _changed();
  }

  void openFromBrowser(String name) {
    final t = storageGet('$_kSavedPrefix$name');
    if (t != null) load(parseFprg(t), name);
  }

  void deleteFromBrowser(String name) {
    storageRemove('$_kSavedPrefix$name');
    notifyListeners();
  }
}
