import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aprendizado.dart';
import 'bancos.dart';
import 'config.dart';
import 'exemplo.dart';
import 'format.dart';
import 'native.dart';
import 'screens/aporte.dart';
import 'screens/carteira_page.dart';
import 'screens/comparar.dart';
import 'screens/inicio.dart';
import 'screens/boas_vindas.dart';
import 'screens/dicas_page.dart';
import 'screens/metas_page.dart';
import 'screens/registrar.dart';
import 'screens/renda_page.dart';
import 'state.dart';
import 'theme.dart';
import 'update.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  final prefs = await SharedPreferences.getInstance();
  discreet.value = prefs.getBool('discreto') ?? false;
  discreet.addListener(() => prefs.setBool('discreto', discreet.value));
  // Se um pedaço da tela der erro, mostra um aviso em vez de deixar o espaço em branco (cinza)
  ErrorWidget.builder = (details) => const Material(
        color: P.creme,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Esta parte não abriu direito. Volte e abra de novo.', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: P.texto)),
          ),
        ),
      );
  runApp(const PlantioApp());
}

class PlantioApp extends StatelessWidget {
  const PlantioApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Plantio',
        debugShowCheckedModeBanner: false,
        // Tudo em português, inclusive o calendário e os botões padrão (Cancelar, OK...)
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(),
        themeMode: ThemeMode.light,
        home: const Root(),
      );
}

/// Decide entre a primeira abertura, o bloqueio e o app.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  final s = AppState();
  bool _ready = false, _locked = true, _authing = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_onState);
    discreet.addListener(s.avisaValores); // com os valores escondidos, os avisos do celular vão sem o valor
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_onState);
    discreet.removeListener(s.avisaValores);
    super.dispose();
  }

  bool _hadProfile = false;

  void _onState() {
    // acabou de criar o perfil ou de restaurar a cópia: já está desbloqueado; apagou tudo: volta ao começo
    if (s.hasProfile != _hadProfile) {
      setState(() {
        if (s.hasProfile) _locked = false;
        _hadProfile = s.hasProfile;
      });
    }
  }

  Future<void> _start() async {
    try {
      await s.open();
    } catch (_) {/* sem dados legíveis: a tela de boas-vindas oferece restaurar uma cópia */}
    _hadProfile = s.hasProfile;
    setState(() => _ready = true);
    s.carregaCopia().ignore();
    if (s.hasProfile) await _unlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.paused || st == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
      s.copiaPendente();
    } else if (st == AppLifecycleState.resumed) {
      // alguns celulares devolvem a janela vazia ao voltar para o app: pede um quadro novo na hora
      SchedulerBinding.instance.scheduleForcedFrame();
      if (s.copiaAuto?.falhaDesde != null) s.gravaCopia().ignore(); // a internet pode ter voltado
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (s.hasProfile && !_locked && away.inMinutes >= lockAfterMinutes) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  /// Pede a senha do celular (PIN, padrão, digital ou rosto).
  Future<void> _unlock() async {
    if (_authing) return;
    if (kIsWeb) {
      setState(() => _locked = false);
      return;
    }
    _authing = true;
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) {
        setState(() => _locked = false); // celular sem senha: não há o que pedir
        return;
      }
      final ok = await auth.authenticate(localizedReason: 'Desbloqueie para ver o Plantio', persistAcrossBackgrounding: true);
      if (ok) setState(() => _locked = false);
    } catch (_) {
      // cancelado ou erro: continua bloqueado, com o botão para tentar de novo
    } finally {
      _authing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!s.hasProfile) return WelcomeScreen(s);
    if (_locked) return LockScreen(onUnlock: _unlock);
    return Home(s, bloqueado: () => _locked);
  }
}

class Home extends StatefulWidget {
  final AppState s;
  /// O app acabou de travar: não abre nada por cima da tela de bloqueio (o que chegou espera o desbloqueio).
  final bool Function() bloqueado;
  const Home(this.s, {super.key, required this.bloqueado});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _tab = 0;
  AppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(_changed);
    s.load().then((_) => _afterLoad());
    _checkUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed && s.data != null) {
      // voltou ao app: confere se veio do lembrete e atualiza os números (a Selic de hoje)
      _chegou();
      if (s.data!.hoje != isoToday()) s.load();
    }
  }

  static String isoToday() {
    final n = DateTime.now().toUtc().subtract(const Duration(hours: 3));
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _afterLoad() async {
    if (!mounted) return;
    await _chegou();
  }

  /// Um comprovante compartilhado, o toque no lembrete do mês ou a volta do app de um banco.
  Future<void> _chegou() async {
    if (widget.bloqueado()) return;
    final banco = IdaAoBanco.voltou();
    if (await _comprovante() || await _fromReminder()) return; // já abriu o aporte: não pergunta também
    if (banco == null || s.data == null || !mounted || widget.bloqueado() || ModalRoute.of(context)?.isCurrent != true) return;
    await perguntaDaVolta(context, s, banco);
  }

  bool _lendo = false;

  /// Lê o comprovante e abre o aporte já preenchido. Devolve true se havia um.
  Future<bool> _comprovante() async {
    if (_lendo || s.data == null) return _lendo;
    final teste = exampleMode ? Uri.base.queryParameters['comprovante'] : null; // só no computador, para testar sem Android
    if (teste == null && !await Native.temComprovante()) return false;
    if (!mounted || widget.bloqueado()) return true;
    _lendo = true;
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(children: [CircularProgressIndicator(), SizedBox(width: 20), Expanded(child: Text('Lendo o comprovante...', style: TextStyle(fontSize: 18)))]),
        ),
      ),
    );
    String? texto, erro;
    try {
      texto = teste ?? await Native.lerComprovante();
    } on PlatformException catch (e) {
      erro = e.message ?? 'Não consegui ler o comprovante.';
    } catch (_) {
      erro = 'Não consegui ler o comprovante.';
    }
    _lendo = false;
    nav.pop(); // antes de tudo: se o app travou enquanto lia, o aviso não fica preso na tela
    if (!mounted) return true;
    if (erro != null) {
      showMsg(context, erro);
      return true;
    }
    final lido = lerComOAprendido(texto ?? '', s.store.aprendido, hoje: s.data!.hoje);
    if (lido.resgate) {
      setState(() => _tab = 1);
      showMsg(context, 'Parece um resgate. Abra o título na carteira e toque em Resgatar.');
      return true;
    }
    openAporte(context, s, lido: lido);
    return true;
  }

  Future<bool> _fromReminder() async {
    if (s.data == null || !await Native.openedFromReminder()) return false;
    if (mounted) openAporte(context, s, lembrete: true);
    return true;
  }

  Future<void> _checkUpdate() async {
    try {
      final u = await Updater.check();
      if (u != null && mounted) await showUpdateDialog(context, u);
    } catch (_) {/* sem internet ou GitHub fora: tenta na próxima vez */}
  }

  @override
  Widget build(BuildContext context) {
    if (s.data == null) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: s.error == null
                  ? const Column(mainAxisSize: MainAxisSize.min, children: [Mascot(size: 96), SizedBox(height: 24), CircularProgressIndicator()])
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      const Mascot(size: 96),
                      const SizedBox(height: 24),
                      Text(s.error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
                      const SizedBox(height: 24),
                      FilledButton(onPressed: s.load, child: const Text('Tentar de novo')),
                    ]),
            ),
          ),
        ),
      );
    }
    final pages = [
      InicioPage(s, goTo: (i) => setState(() => _tab = i)),
      CarteiraPage(s),
      MetasPage(s),
      RendaPage(s),
      DicasPage(hoje: s.data!.hoje, onComparar: () => openComparar(context, s)),
    ];
    return Scaffold(
      body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: pages)),
      // Registrar aporte ou resgate: um balão sempre à mão, em qualquer aba
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openRegistrar(context, s),
        backgroundColor: P.dourado,
        foregroundColor: P.marinho,
        elevation: 4,
        icon: const Icon(Icons.add, size: 28),
        label: const Text('Registrar', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        tooltip: 'Registrar aporte ou resgate',
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Carteira'),
          NavigationDestination(icon: Icon(Icons.track_changes_outlined), selectedIcon: Icon(Icons.track_changes), label: 'Metas'),
          NavigationDestination(icon: Icon(Icons.spa_outlined), selectedIcon: Icon(Icons.spa), label: 'Renda'),
          NavigationDestination(icon: Icon(Icons.lightbulb_outline), selectedIcon: Icon(Icons.lightbulb), label: 'Dicas'),
        ],
      ),
    );
  }
}
