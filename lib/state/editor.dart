/// The open diagrams (tabs): changes, undo/redo, clipboard and saving in
/// the browser (localStorage). Nothing leaves the device.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../model/fprg.dart';
import '../model/program.dart';
import '../platform/io.dart';

const _kDocs = 'algory.schede';
const _kOldCurrent = 'algory.corrente';
const _kOldFileName = 'algory.nomefile';
const _kSavedPrefix = 'algory.salvato.';

/// Most diagrams open at once: enough for a lesson, still readable as tabs.
const kMaxDocs = 12;

/// One open diagram, with its own undo and redo.
class Doc {
  Doc(this.program, this.fileName);
  Program program;
  String fileName; // without .fprg
  final undo = <String>[];
  final redo = <String>[];

  /// Nothing written yet: opening a file can take its place.
  bool get blank => program.body.isEmpty && fileName.isEmpty && program.name.isEmpty && undo.isEmpty;
}

class Editor extends ChangeNotifier {
  Editor() {
    _restore();
    if (docs.isEmpty) docs.add(Doc(Program(), ''));
  }

  final docs = <Doc>[];
  int active = 0;
  int version = 0;
  int loadCount = 0; // another diagram is shown
  Node? clipboard;

  Doc get doc => docs[active];
  Program get program => doc.program;
  set program(Program p) => doc.program = p;
  String get fileName => doc.fileName;
  set fileName(String n) => doc.fileName = n;
  List<String> get _undo => doc.undo;
  List<String> get _redo => doc.redo;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void _restore() {
    final saved = storageGet(_kDocs);
    if (saved != null) {
      try {
        final m = jsonDecode(saved) as Map<String, dynamic>;
        for (final d in m['docs'] as List) {
          try {
            docs.add(Doc(parseFprg(d['f'] as String), d['n'] as String? ?? ''));
          } catch (_) {}
        }
        active = ((m['active'] as num?)?.toInt() ?? 0).clamp(0, docs.isEmpty ? 0 : docs.length - 1);
      } catch (_) {}
      return;
    }
    // Before 1.4 there was a single diagram.
    final old = storageGet(_kOldCurrent);
    if (old != null) {
      try {
        docs.add(Doc(parseFprg(old), storageGet(_kOldFileName) ?? ''));
      } catch (_) {}
    }
  }

  void _save() {
    storageSet(
      _kDocs,
      jsonEncode({
        'active': active,
        'docs': [
          for (final d in docs) {'n': d.fileName, 'f': writeFprg(d.program)},
        ],
      }),
    );
  }

  void _changed() {
    version++;
    _save();
    notifyListeners();
  }

  void _shown() {
    loadCount++;
    _changed();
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

  // --------------------------------------------------------------- tabs

  bool get full => docs.length >= kMaxDocs;

  /// Opens [p] in a new tab, or in this one if it is still blank. If the
  /// same file is already open, shows it. False when there is no room.
  bool open(Program p, String name) {
    final text = writeFprg(p);
    for (var i = 0; i < docs.length; i++) {
      if (docs[i].fileName == name && writeFprg(docs[i].program) == text) {
        select(i);
        return true;
      }
    }
    if (doc.blank) {
      docs[active] = Doc(p, name);
    } else {
      if (full) return false;
      docs.insert(active + 1, Doc(p, name));
      active++;
    }
    _shown();
    return true;
  }

  /// A new empty diagram in its own tab. False when there is no room.
  bool newProgram() {
    if (doc.blank) return true;
    if (full) return false;
    docs.insert(active + 1, Doc(Program(), ''));
    active++;
    _shown();
    return true;
  }

  void select(int i) {
    if (i == active || i < 0 || i >= docs.length) return;
    active = i;
    _shown();
  }

  /// Closes tab [i] and returns it, so it can be reopened.
  Doc close(int i) {
    final d = docs.removeAt(i);
    if (docs.isEmpty) docs.add(Doc(Program(), ''));
    if (active > i || active >= docs.length) {
      active = (active - 1).clamp(0, docs.length - 1);
    }
    _shown();
    return d;
  }

  /// Puts back a tab closed by mistake.
  void reopen(Doc d, int i) {
    if (doc.blank && docs.length == 1) {
      docs[0] = d;
      active = 0;
    } else {
      final at = i.clamp(0, docs.length);
      docs.insert(at, d);
      active = at;
    }
    _shown();
  }

  /// Moves a tab, for reordering by dragging.
  void reorder(int from, int to) {
    if (from == to) return;
    final current = doc;
    final d = docs.removeAt(from);
    docs.insert(to.clamp(0, docs.length), d);
    active = docs.indexOf(current);
    _changed();
  }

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

  /// Opens a saved program; false when there is no room for another tab.
  bool openFromBrowser(String name) {
    final t = storageGet('$_kSavedPrefix$name');
    return t == null || open(parseFprg(t), name);
  }

  void deleteFromBrowser(String name) {
    storageRemove('$_kSavedPrefix$name');
    notifyListeners();
  }
}
