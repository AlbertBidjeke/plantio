// Aporte com valor muito diferente do costume: quase sempre é erro de digitação (um zero a mais, um ponto no lugar errado).

import 'package:material_ui/material_ui.dart';

import 'dates.dart';
import 'format.dart';
import 'model.dart';
import 'widgets.dart';

/// O que chamou a atenção num valor; [costume] é o aporte típico da pessoa, em centavos (null: ainda não há histórico).
typedef ValorEstranho = ({bool menor, int? costume});

/// Compara com o aporte típico: a mediana dos seis últimos (um valor fora da curva não a puxa, e aplicações grandes
/// de anos atrás não contam). Estranho: dez vezes maior ou menor.
/// Sem histórico, só estranha menos de R$ 10 ou mais de R$ 1 milhão. [ignorar]: o registro que está sendo corrigido.
ValorEstranho? valorEstranho(int cents, List<Mov> movs, {int? ignorar}) {
  final aplicacoes = [
    for (final m in movs)
      if (m.tipo == 'aplicacao' && m.id != ignorar) m,
  ]..sort((a, b) => b.data.compareTo(a.data));
  final mediana = _mediana([for (final m in aplicacoes.take(6)) m.cents]);
  if (mediana == null) {
    if (cents < 1000) return (menor: true, costume: null);
    if (cents > 100000000) return (menor: false, costume: null);
    return null;
  }
  if (cents * 10 <= mediana) return (menor: true, costume: mediana);
  if (cents >= mediana * 10) return (menor: false, costume: mediana);
  return null;
}

int? _mediana(List<int> valores) {
  if (valores.isEmpty) return null;
  final v = [...valores]..sort();
  final meio = v.length ~/ 2;
  return v.length.isOdd ? v[meio] : (v[meio - 1] + v[meio]) ~/ 2;
}

/// Um valor já gravado que parece errado: de um registro ou de uma meta.
/// [sugestao]: o valor provável, em centavos. [exata]: pode corrigir com um toque; senão, a pessoa confere o fim do número.
class Suspeito {
  final Mov? mov;
  final Meta? meta;
  final int? sugestao;
  final bool exata;
  const Suspeito({this.mov, this.meta, this.sugestao, this.exata = false});
  int get cents => mov?.cents ?? meta!.alvoCents;
}

/// Procura nos dados os valores que as versões 1.0.0 e 1.0.1 gravaram errado: "2.000", sem vírgula, virava R\$ 2,00
/// (mil vezes menos). Também acha aplicações cem vezes acima das vizinhas (faltou a vírgula dos centavos).
/// Só olha o que ainda não foi conferido: o que é digitado hoje já passa pela conferência na hora.
List<Suspeito> valoresSuspeitos(AppData d) {
  const baixo = 3000; // R\$ 30: quase ninguém aplica menos que isso
  Suspeito milVezes({Mov? mov, Meta? meta}) {
    final c = mov?.cents ?? meta!.alvoCents;
    // "2.345" virou 2,345 e foi arredondado para 2,35: o último algarismo se perdeu, então não dá para corrigir sozinho
    final cabe = c >= 100 && c <= 10000000;
    return Suspeito(mov: mov, meta: meta, sugestao: cabe ? c * 1000 : null, exata: cabe && c % 10 == 0);
  }

  final aplicacoes = [
    for (final m in d.movs)
      if (m.tipo == 'aplicacao') m,
  ];
  // as referências: aplicações que não parecem estragadas
  final boas = [
    for (final m in aplicacoes)
      if (m.conferido || m.cents >= baixo) m,
  ];
  final out = <Suspeito>[];
  for (final m in d.movs.reversed) {
    if (m.conferido || m.origem == 'extrato') continue;
    switch (m.tipo) {
      case 'aplicacao':
        final perto = [
          for (final b in boas)
            if (b.id != m.id) b,
        ]..sort((a, b) => daysBetween(a.data, m.data).abs().compareTo(daysBetween(b.data, m.data).abs()));
        final med = _mediana([for (final b in perto.take(6)) b.cents]);
        if (m.cents < baixo) {
          out.add(milVezes(mov: m));
        } else if (med != null && m.cents * 10 <= med && m.cents * 1000 < med * 10) {
          out.add(milVezes(mov: m));
        } else if (perto.length >= 3 && m.cents >= med! * 100 && m.cents % 100 == 0) {
          // com menos de três para comparar, o estragado pode ser o vizinho
          out.add(Suspeito(mov: m, sugestao: m.cents ~/ 100, exata: true));
        }
      case 'resgate':
        if (m.cents < baixo && m.cents * 1000 <= _aplicado(d, m) * 3) out.add(milVezes(mov: m));
      case 'saldo':
        final total = _aplicado(d, m);
        if (m.cents > 0 && m.cents * 100 <= total && m.cents * 10000 >= total) out.add(milVezes(mov: m));
    }
  }
  for (final m in d.metas) {
    if (!m.conferido && m.alvoCents < 100000) out.add(milVezes(meta: m)); // menos de R\$ 1.000
  }
  return out;
}

/// Aplicado menos resgatado no título de [m], até a data dele.
int _aplicado(AppData d, Mov m) {
  var t = 0;
  for (final x in d.movs) {
    if (x.tituloId != m.tituloId || x.id == m.id || x.data.compareTo(m.data) > 0) continue;
    if (x.tipo == 'aplicacao') t += x.cents;
    if (x.tipo == 'resgate') t -= x.cents;
  }
  return t;
}

/// Pergunta antes de gravar um valor estranho. True: pode gravar.
Future<bool> confereValor(BuildContext context, int cents, List<Mov> movs, {int? ignorar}) async {
  final e = valorEstranho(cents, movs, ignorar: ignorar);
  if (e == null) return true;
  final quanto = e.menor ? 'bem menos' : 'bem mais';
  final costume = e.costume;
  final texto = costume == null
      ? 'É ${e.menor ? 'um valor muito baixo' : 'um valor muito alto'} para um aporte. Confira se os zeros e a vírgula estão certos.'
      // com os valores escondidos, não mostra o de costume
      : discreet.value
          ? 'É $quanto do que você costuma aplicar. Confira se os zeros e a vírgula estão certos.'
          : 'É $quanto do que você costuma aplicar, cerca de ${money(costume / 100)}. Confira se os zeros e a vírgula estão certos.';
  return confirm(context, '${money(cents / 100, always: true)}, é isso mesmo?', texto, yes: 'Está certo', no: 'Corrigir');
}

/// Os aportes já registrados com o mesmo valor, no mesmo dia e em um dos [titulos].
List<Mov> aportesIguais(List<Mov> movs, int cents, String data, Set<int> titulos) =>
    [for (final m in movs) if (m.tipo == 'aplicacao' && m.cents == cents && m.data == data && titulos.contains(m.tituloId)) m];

enum Dobro { outro, mesmo }

/// Pergunta se um aporte igual a outro já registrado é mesmo outro. null: a pessoa voltou para conferir.
Future<Dobro?> perguntaDobro(BuildContext context, {required int cents, required String data, required String titulo, required int quantos}) => showDialog<Dobro>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Será o mesmo aporte?'),
        content: Text(
          'Você já registrou ${quantos > 1 ? '$quantos aportes de ' : ''}${money(cents / 100, always: true)} em $titulo no dia ${dateBr(data)}.',
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, Dobro.outro), child: const Text('Fiz outro, salvar')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(ctx, Dobro.mesmo),
            child: const Text('É o mesmo'),
          ),
        ],
      ),
    );

/// Quanto uma taxa passa do que se costuma ver: [suspeita] é tão alta que só pode ser golpe ou erro de digitação.
typedef TaxaAlta = ({bool suspeita});

/// Compara a taxa de um CDB, LCI ou LCA com os juros de hoje. null: normal (ou Tesouro, que quem define é o governo).
/// [selicMeta] e [ipca12m] ao ano (0,1375 = 13,75%). São réguas largas de propósito: avisar demais ensina a ignorar.
TaxaAlta? taxaAlta(String produto, String indexador, double? taxa, {required double selicMeta, required double ipca12m}) {
  if (taxa == null || (produto != 'cdb' && produto != 'lci_lca')) return null;
  final lci = produto == 'lci_lca'; // paga menos imposto: a mesma taxa vale mais
  final selic = selicMeta * 100;
  final juroReal = ((1 + selicMeta) / (1 + ipca12m) - 1) * 100;
  final (limite, absurdo) = switch (indexador) {
    'cdi' => (lci ? 105.0 : 125.0, 180.0),
    'pre' => (selic + (lci ? 1 : 3.5), selic * 1.8),
    'ipca' => (juroReal + (lci ? 0.5 : 2.5), juroReal + 9),
    _ => (double.infinity, double.infinity),
  };
  return taxa <= limite ? null : (suspeita: taxa >= absurdo);
}
