import 'package:shared_preferences/shared_preferences.dart';

import 'storage.dart';

Storage create() => _PrefsStorage();

/// Só para testar no navegador do computador.
class _PrefsStorage implements Storage {
  @override
  Future<String?> read(String name) async => (await SharedPreferences.getInstance()).getString('arquivo:$name');
  @override
  Future<void> write(String name, String text) async => (await SharedPreferences.getInstance()).setString('arquivo:$name', text);
  @override
  Future<void> delete(String name) async => (await SharedPreferences.getInstance()).remove('arquivo:$name');
}
