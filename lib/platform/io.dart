/// Files and browser storage. On the web everything stays in the browser:
/// nothing is sent anywhere.
library;

import 'dart:typed_data';

import 'io_stub.dart' if (dart.library.js_interop) 'io_web.dart' as impl;

class PickedFile {
  PickedFile(this.name, this.text);
  final String name;
  final String text;
}

/// Lets the user choose one or more .fprg files. Empty if cancelled.
Future<List<PickedFile>> pickFiles() => impl.pickFiles();

/// Files dragged onto the page: [onHover] while they are over it, then
/// [onDrop] with their text. Does nothing outside the browser.
void listenFileDrops({required void Function(bool over) onHover, required void Function(List<PickedFile>) onDrop}) =>
    impl.listenFileDrops(onHover: onHover, onDrop: onDrop);

/// Hides the browser's right click menu, or gives it back. (Not Flutter's
/// BrowserContextMenu: switching that one on and off breaks SelectionArea.)
void blockBrowserMenu(bool block) => impl.blockBrowserMenu(block);

/// Downloads a text file.
void downloadText(String text, String name) => impl.downloadText(text, name);

/// Whether the browser can share files. Only on phones and tablets: desktop
/// browsers often say yes and then open nothing.
bool canShareFiles() => impl.canShareFiles();

/// Opens the share sheet. True if shared, null if the user closed it,
/// false if sharing did not work.
Future<bool?> shareText(String text, String name) => impl.shareText(text, name);

String? storageGet(String key) => impl.storageGet(key);
void storageSet(String key, String value) => impl.storageSet(key, value);
void storageRemove(String key) => impl.storageRemove(key);
List<String> storageKeys() => impl.storageKeys();

/// Opens a link in a new browser tab.
void openExternal(String url) => impl.openExternal(url);

/// Downloads a binary file (the PDF).
void downloadBytes(Uint8List bytes, String name, String mime) => impl.downloadBytes(bytes, name, mime);
