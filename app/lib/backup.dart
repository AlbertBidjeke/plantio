// Cópia de segurança protegida por senha: o arquivo só abre com a senha que a pessoa escolheu.
// AES-256-GCM (criptografa e detecta qualquer alteração) com a chave tirada da senha por PBKDF2-SHA512 (210 mil rodadas, como recomenda a OWASP).
// Quem pegar o arquivo (no Drive, no WhatsApp) não lê nada sem a senha.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class BackupError implements Exception {
  final String message;
  const BackupError(this.message);
  @override
  String toString() => message;
}

class Backup {
  /// Rodadas da senha: deixa cada tentativa de adivinhar lenta para quem roubar o arquivo.
  static const iterations = 210000;
  static const minPassword = 8;

  /// Nome do arquivo: plantio-copia-2026-12-20.plantio
  static String fileName(String today) => 'plantio-copia-$today.plantio';

  static Future<SecretKey> _key(String password, List<int> salt, int iterations) =>
      Pbkdf2(macAlgorithm: Hmac.sha512(), iterations: iterations, bits: 256)
          .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static Future<Uint8List> encrypt(String json, String password, {int rounds = iterations}) async {
    if (password.length < minPassword) throw const BackupError('A senha precisa de pelo menos $minPassword letras ou números.');
    final aes = AesGcm.with256bits();
    final salt = SecretKeyData.random(length: 16).bytes;
    final box = await aes.encrypt(utf8.encode(json), secretKey: await _key(password, salt, rounds));
    final file = {
      'plantio_copia': 1,
      'kdf': 'pbkdf2-sha512',
      'rodadas': rounds,
      'sal': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'dados': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(file)));
  }

  static Future<String> decrypt(List<int> bytes, String password) async {
    final Map<String, dynamic> f;
    try {
      f = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (f['plantio_copia'] != 1 || f['kdf'] != 'pbkdf2-sha512') throw const FormatException();
    } catch (_) {
      throw const BackupError('Este arquivo não é uma cópia do Plantio.');
    }
    final rounds = f['rodadas'];
    // limites: um arquivo feito de propósito não trava o celular
    if (rounds is! int || rounds < 100000 || rounds > 5000000) throw const BackupError('Este arquivo não é uma cópia do Plantio.');
    try {
      final salt = base64Decode(f['sal'] as String);
      final box = SecretBox(base64Decode(f['dados'] as String), nonce: base64Decode(f['nonce'] as String), mac: Mac(base64Decode(f['mac'] as String)));
      final clear = await AesGcm.with256bits().decrypt(box, secretKey: await _key(password, salt, rounds));
      return utf8.decode(clear);
    } on SecretBoxAuthenticationError {
      throw const BackupError('Senha errada, ou o arquivo foi alterado.');
    } catch (_) {
      throw const BackupError('Este arquivo não é uma cópia do Plantio, ou está estragado.');
    }
  }
}
