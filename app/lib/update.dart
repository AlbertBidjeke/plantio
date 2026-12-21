// Atualizações pelo GitHub Releases (o mesmo esquema do Fundo do Casal).
// O Android só instala por cima se o APK novo tiver a mesma assinatura.

import 'package:material_ui/material_ui.dart';

import 'native.dart';

class UpdateInfo {
  final String version, notes, url;
  final int size;
  const UpdateInfo(this.version, this.notes, this.url, this.size);
  String get sizeMb => '${(size / 1048576).toStringAsFixed(0)} MB';
}

List<int> _parse(String v) =>
    v.replaceAll(RegExp(r'^[vV]'), '').split(RegExp(r'[.+-]')).take(3).map((p) => int.tryParse(p) ?? 0).toList();

bool isNewer(String remote, String local) {
  final a = _parse(remote), b = _parse(local);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

class Updater {
  static String version = '';
  static String _abi = '';

  static Future<void> loadInfo() async {
    final m = await Native.appInfo();
    version = '${m['version'] ?? ''}';
    _abi = '${m['abi'] ?? ''}';
  }

  /// null = já está na versão mais nova.
  static Future<UpdateInfo?> check() async {
    if (!Native.available) return null;
    if (version.isEmpty) await loadInfo();
    final r = await Native.latestRelease();
    if (r == null) return null;
    final tag = '${r['tag']}';
    if (!isNewer(tag, version)) return null;
    final assets = ((r['assets'] as List?) ?? []).cast<Map>().where((a) => '${a['name']}'.toLowerCase().endsWith('.apk')).toList();
    if (assets.isEmpty) return null;
    final want = _abi.startsWith('arm64') ? 'arm64' : _abi.startsWith('armeabi') ? 'armv7' : _abi.startsWith('x86_64') ? 'x86_64' : '';
    final pick = assets.firstWhere((a) => want.isNotEmpty && '${a['name']}'.toLowerCase().contains(want), orElse: () => assets.first);
    return UpdateInfo(tag.replaceAll(RegExp(r'^[vV]'), ''), '${r['notes'] ?? ''}'.trim(), '${pick['url']}', (pick['size'] as num?)?.toInt() ?? 0);
  }
}

/// Janela "Nova versão disponível" com o botão "Atualizar agora".
Future<void> showUpdateDialog(BuildContext context, UpdateInfo u) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _UpdateDialog(u),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo u;
  const _UpdateDialog(this.u);
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  String? _status;
  bool _busy = false;
  String? _path;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _status = 'Baixando ${widget.u.sizeMb}…';
    });
    try {
      _path ??= await Native.download(widget.u.url);
      final r = await Native.install(_path!);
      if (r == 'needPermission') {
        setState(() {
          _busy = false;
          _status = 'Para atualizar, permita que o Plantio instale apps. Depois toque em "Atualizar agora" de novo.';
        });
        await Native.openInstallPermission();
      } else {
        setState(() => _status = 'Confirme a instalação na tela do Android.');
      }
    } catch (e) {
      setState(() {
        _busy = false;
        _status = 'Não consegui baixar. Confira a internet e tente de novo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    return AlertDialog(
      title: Text('Nova versão ${u.version}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (u.notes.isNotEmpty) Text(u.notes),
            if (_status != null) ...[const SizedBox(height: 16), Text(_status!, style: Theme.of(context).textTheme.bodySmall)],
            if (_busy) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Depois')),
        FilledButton(onPressed: _busy ? null : _go, child: const Text('Atualizar agora')),
      ],
    );
  }
}
