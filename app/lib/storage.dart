// Onde os arquivos do app ficam guardados. No Android: a pasta privada do app (só ele lê; o Android
// criptografa o disco). No navegador (só para testar no computador): o armazenamento local do navegador.

import 'storage_web.dart' if (dart.library.io) 'storage_io.dart' as impl;

abstract class Storage {
  Future<String?> read(String name);

  /// Grava de uma vez: ou fica o arquivo novo inteiro, ou o antigo continua (nunca metade).
  Future<void> write(String name, String text);
  Future<void> delete(String name);

  static Storage device() => impl.create();
}

/// Só na memória: para os testes.
class MemoryStorage implements Storage {
  final files = <String, String>{};
  @override
  Future<String?> read(String name) async => files[name];
  @override
  Future<void> write(String name, String text) async => files[name] = text;
  @override
  Future<void> delete(String name) async => files.remove(name);
}
