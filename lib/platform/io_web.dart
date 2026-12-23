import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'io.dart';

bool get _isIOS {
  final ua = web.window.navigator.userAgent;
  return RegExp(r'iPhone|iPad|iPod').hasMatch(ua) ||
      (ua.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1);
}

Future<List<PickedFile>> _read(web.FileList? files) async {
  final out = <PickedFile>[];
  for (var i = 0; i < (files?.length ?? 0); i++) {
    final f = files!.item(i)!;
    out.add(PickedFile(f.name, (await f.text().toDart).toDart));
  }
  return out;
}

Future<List<PickedFile>> pickFiles() {
  final c = Completer<List<PickedFile>>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..multiple = true;
  // iOS greys out files whose type it does not know, so no filter there.
  if (!_isIOS) input.accept = '.fprg,.xml';
  input.style.display = 'none';
  web.document.body!.append(input);

  Future<void> read() async {
    try {
      final files = await _read(input.files);
      if (!c.isCompleted) c.complete(files);
    } catch (e) {
      if (!c.isCompleted) c.completeError(e);
    } finally {
      input.remove();
    }
  }

  input.addEventListener('change', ((web.Event _) => unawaited(read())).toJS);
  input.addEventListener(
      'cancel',
      ((web.Event _) {
        input.remove();
        if (!c.isCompleted) c.complete(const []);
      }).toJS);
  input.click();
  return c.future;
}

bool _hasFiles(web.DragEvent e) {
  final types = e.dataTransfer?.types.toDart ?? const [];
  return types.any((t) => t.toDart == 'Files');
}

var _menuBlocked = false;
var _menuReady = false;

void blockBrowserMenu(bool block) {
  _menuBlocked = block;
  if (_menuReady) return;
  _menuReady = true;
  web.document.addEventListener(
      'contextmenu',
      ((web.Event e) {
        if (_menuBlocked) e.preventDefault();
      }).toJS);
}

void listenFileDrops({required void Function(bool over) onHover, required void Function(List<PickedFile>) onDrop}) {
  var depth = 0; // dragenter and dragleave fire for every element crossed
  final doc = web.document;
  doc.addEventListener(
      'dragenter',
      ((web.DragEvent e) {
        if (!_hasFiles(e)) return;
        e.preventDefault();
        if (depth++ == 0) onHover(true);
      }).toJS);
  doc.addEventListener(
      'dragover',
      ((web.DragEvent e) {
        if (!_hasFiles(e)) return;
        e.preventDefault();
        e.dataTransfer?.dropEffect = 'copy';
      }).toJS);
  doc.addEventListener(
      'dragleave',
      ((web.DragEvent e) {
        if (!_hasFiles(e)) return;
        if (--depth <= 0) {
          depth = 0;
          onHover(false);
        }
      }).toJS);
  doc.addEventListener(
      'drop',
      ((web.DragEvent e) {
        if (!_hasFiles(e)) return;
        e.preventDefault();
        depth = 0;
        onHover(false);
        unawaited(_read(e.dataTransfer?.files).then(onDrop, onError: (_) => onDrop(const [])));
      }).toJS);
}

web.Blob _blob(String text) => web.Blob(
    [utf8.encode(text).toJS].toJS, web.BlobPropertyBag(type: 'application/octet-stream'));

void downloadText(String text, String name) {
  final url = web.URL.createObjectURL(_blob(text));
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name
    ..style.display = 'none';
  web.document.body!.append(a);
  a.click();
  a.remove();
  Future.delayed(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}

web.File _file(String text, String name) => web.File(
    [utf8.encode(text).toJS].toJS, name, web.FilePropertyBag(type: 'application/octet-stream'));

/// Phones and tablets: there the share sheet is the way to send a file.
bool get _isMobile => _isIOS || RegExp(r'Android|Mobile').hasMatch(web.window.navigator.userAgent);

bool canShareFiles() {
  if (!_isMobile) return false;
  try {
    final nav = web.window.navigator;
    if (!nav.has('canShare')) return false;
    return nav.canShare(web.ShareData(files: [_file('x', 'prova.fprg')].toJS));
  } catch (_) {
    return false;
  }
}

Future<bool?> shareText(String text, String name) async {
  try {
    await web.window.navigator.share(web.ShareData(files: [_file(text, name)].toJS, title: name)).toDart;
    return true;
  } catch (e) {
    // AbortError: the user closed the share sheet.
    if (e.toString().contains('AbortError')) return null;
    return false;
  }
}

web.Storage? get _ls {
  try {
    return web.window.localStorage;
  } catch (_) {
    return null;
  }
}

String? storageGet(String key) {
  try {
    return _ls?.getItem(key);
  } catch (_) {
    return null;
  }
}

void storageSet(String key, String value) {
  try {
    _ls?.setItem(key, value);
  } catch (_) {}
}

void storageRemove(String key) {
  try {
    _ls?.removeItem(key);
  } catch (_) {}
}

List<String> storageKeys() {
  final s = _ls;
  if (s == null) return [];
  try {
    return [for (var i = 0; i < s.length; i++) s.key(i)].whereType<String>().toList();
  } catch (_) {
    return [];
  }
}

void openExternal(String url) {
  web.window.open(url, '_blank', 'noopener,noreferrer');
}

void downloadBytes(Uint8List bytes, String name, String mime) {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name
    ..style.display = 'none';
  web.document.body!.append(a);
  a.click();
  a.remove();
  Future.delayed(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}
