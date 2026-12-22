import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'copia_auto.dart';
import 'model.dart';

/// Ponte com o Android: pasta dos dados, cópia de segurança, lembrete mensal, avisos de vencimento e de juros, e atualização do APK.
class Native {
  static const _ch = MethodChannel('plantio/native');
  static bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Pasta privada do app (só ele lê). É a pasta que o backup do Android guarda.
  static Future<String> dataDir() async => (await _ch.invokeMethod<String>('dataDir'))!;

  /// Abre o "Compartilhar" do Android com um arquivo (Drive, WhatsApp, e-mail...).
  static Future<void> shareFile(String name, Uint8List bytes, {String tipo = 'application/octet-stream', String assunto = 'Cópia do Plantio', String titulo = 'Guardar a cópia do Plantio'}) =>
      _ch.invokeMethod('shareFile', {'nome': name, 'bytes': bytes, 'tipo': tipo, 'assunto': assunto, 'titulo': titulo});

  /// Apaga os arquivos que foram preparados para compartilhar (cópias e relatórios).
  static Future<void> limpaCompartilhados() async {
    if (available) await _ch.invokeMethod('limpaCompartilhados');
  }

  /// A pessoa escolhe um arquivo no celular (ou no Drive). null se ela desistir.
  static Future<Uint8List?> pickFile() => _ch.invokeMethod<Uint8List>('pickFile');

  // --- cópia automática (CopiaAuto.kt) ---

  static Future<CopiaAuto?> copiaEstado() async => available ? CopiaAuto.de(await _ch.invokeMethod<Map>('copiaEstado')) : null;

  /// A pessoa escolhe onde guardar (Drive, celular...) e a primeira cópia já é gravada ali. null se ela desistir.
  static Future<CopiaAuto?> copiaEscolhe({required String nome, required Uint8List bytes, required String chave, required String marca, required String dia}) async =>
      CopiaAuto.de(await _ch.invokeMethod<Map>('copiaEscolhe', {'nome': nome, 'bytes': bytes, 'chave': chave, 'marca': marca, 'dia': dia}));

  /// Regrava o mesmo arquivo. [chave]: só quando a senha mudou.
  static Future<CopiaAuto?> copiaGrava({required Uint8List bytes, required String marca, required String dia, String? chave}) async =>
      CopiaAuto.de(await _ch.invokeMethod<Map>('copiaGrava', {'bytes': bytes, 'marca': marca, 'dia': dia, 'chave': chave}));

  /// A chave da cópia (não a senha), destrancada pelo cofre do Android.
  static Future<String?> copiaChave() => _ch.invokeMethod<String>('copiaChave');

  static Future<void> copiaDesliga() async {
    if (available) await _ch.invokeMethod('copiaDesliga');
  }

  /// Agenda (ou cancela) o lembrete mensal no dia escolhido, às 9h.
  /// [doneMonth] (AAAA-MM): último mês com aplicação; nesse mês o lembrete não toca.
  /// [amounts] (AAAA-MM: valor): quanto o plano pede em cada mês. Com o valor, o lembrete não aparece na tela bloqueada.
  /// Devolve false se o Android não deixou mostrar notificações.
  static Future<bool> setReminder({required bool on, required int day, String? doneMonth, Map<String, String> amounts = const {}}) async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('setReminder', {'on': on, 'day': day, 'feito': doneMonth, 'valores': amounts}) ?? false;
  }

  /// O app foi aberto pela notificação do lembrete? (consome o aviso)
  static Future<bool> openedFromReminder() async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('openedFromReminder') ?? false;
  }

  /// Vencimentos: o celular avisa 30, 7 e 1 dia antes, às 10h. Só o nome do título, sem valores.
  static Future<void> setMaturities(List<Map<String, Object?>> list) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setMaturities', {'lista': list});
  }

  /// Juros mensais e semestrais: o celular avisa no dia do pagamento, às 10h. Com o valor, o aviso não aparece na tela
  /// bloqueada; com os valores escondidos no app, vai sem o valor.
  static Future<void> setInterest(List<Map<String, Object?>> list) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setInterest', {'lista': list});
  }

  /// Aniversários: o celular avisa uma semana antes e no dia, às 9h, todo ano. Na tela bloqueada o nome não aparece.
  static Future<void> setBirthdays(List<Map<String, Object?>> list) async {
    if (!available) return;
    await _ch.invokeMethod<bool>('setBirthdays', {'lista': list});
  }

  /// Abre o WhatsApp (ou o "Compartilhar") com um texto pronto. Quem escolhe o contato e envia é a pessoa.
  static Future<bool> enviaTexto(String texto) async {
    if (!available) return false;
    try {
      return await _ch.invokeMethod<bool>('enviaTexto', {'texto': texto}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Os apps com ícone neste celular (só o nome e o endereço de cada um; nada sai daqui).
  static Future<List<AppBanco>> apps() async {
    if (!available) return const [];
    try {
      final l = await _ch.invokeListMethod<Map>('apps') ?? const [];
      return [for (final a in l) ?AppBanco.ler(a)];
    } catch (_) {
      return const [];
    }
  }

  /// O ícone de um app (PNG quadrado). null se ele não está no celular.
  static Future<Uint8List?> iconeApp(String pacote) async {
    if (!available) return null;
    try {
      return await _ch.invokeMethod<Uint8List>('iconeApp', {'pacote': pacote});
    } catch (_) {
      return null;
    }
  }

  /// Abre outro app do celular, como se a pessoa tocasse no ícone dele. false se não deu.
  static Future<bool> abreApp(String pacote) async {
    if (!available) return false;
    try {
      return await _ch.invokeMethod<bool>('abreApp', {'pacote': pacote}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Há um comprovante compartilhado pelo app do banco esperando para ser lido?
  static Future<bool> temComprovante() async {
    if (!available) return false;
    return await _ch.invokeMethod<bool>('temComprovante') ?? false;
  }

  /// O texto do comprovante, lido no próprio celular (consome o comprovante; nada fica guardado).
  /// Se não der para ler, a [PlatformException] traz a mensagem para a pessoa.
  static Future<String?> lerComprovante() => _ch.invokeMethod<String>('lerComprovante');

  static Future<Map<String, dynamic>> appInfo() async {
    if (!available) return {'version': 'web', 'abi': ''};
    return (await _ch.invokeMapMethod<String, dynamic>('appInfo')) ?? {};
  }

  static Future<Map<String, dynamic>?> latestRelease() => _ch.invokeMapMethod<String, dynamic>('checkUpdate', {'repo': updateRepo});
  static Future<String> download(String url) async => (await _ch.invokeMethod<String>('downloadUpdate', {'url': url}))!;
  static Future<String> install(String path) async => await _ch.invokeMethod<String>('installUpdate', {'path': path}) ?? 'needPermission';
  static Future<void> openInstallPermission() => _ch.invokeMethod('openInstallPermission');
}
