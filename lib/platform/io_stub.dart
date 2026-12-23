import 'dart:typed_data';

import 'io.dart';

final _mem = <String, String>{};

Future<List<PickedFile>> pickFiles() async => const [];
void listenFileDrops({required void Function(bool over) onHover, required void Function(List<PickedFile>) onDrop}) {}
void blockBrowserMenu(bool block) {}
void downloadText(String text, String name) {}
bool canShareFiles() => false;
Future<bool?> shareText(String text, String name) async => false;
String? storageGet(String key) => _mem[key];
void storageSet(String key, String value) => _mem[key] = value;
void storageRemove(String key) => _mem.remove(key);
List<String> storageKeys() => _mem.keys.toList();
void openExternal(String url) {}
void downloadBytes(Uint8List bytes, String name, String mime) {}
