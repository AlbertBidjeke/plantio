import 'dart:io';

import 'native.dart';
import 'storage.dart';

Storage create() => _FileStorage();

class _FileStorage implements Storage {
  Directory? _dir;

  Future<Directory> _folder() async => _dir ??= Directory(await Native.dataDir());

  @override
  Future<String?> read(String name) async {
    final f = File('${(await _folder()).path}/$name');
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> write(String name, String text) async {
    final dir = await _folder();
    final tmp = File('${dir.path}/$name.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename('${dir.path}/$name'); // troca atômica: um desligamento no meio não estraga o arquivo
  }

  @override
  Future<void> delete(String name) async {
    final f = File('${(await _folder()).path}/$name');
    if (await f.exists()) await f.delete();
  }
}
