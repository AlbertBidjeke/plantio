// Os relatórios (do consultor e do Imposto de Renda) em PDF (A4), feito no próprio celular.

import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'relatorio.dart';

const _marinho = PdfColor.fromInt(0xFF0F2340);
const _dourado = PdfColor.fromInt(0xFFC9A227);
const _apagado = PdfColor.fromInt(0xFF5A6272);
const _linha = PdfColor.fromInt(0xFFE4DECC);
const _creme = PdfColor.fromInt(0xFFF6F3EA);

/// A letra padrão do PDF só tem o alfabeto latino: aspas curvas e travessões viram os simples, e emojis saem.
String latino(String s) {
  const troca = {'“': '"', '”': '"', '‘': "'", '’': "'", '–': '-', '—': '-', '…': '...', '•': '-', '€': 'EUR', '\u00A0': ' ', '\u202F': ' ', '\t': ' '};
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    if (troca[c] case final t?) {
      b.write(t);
    } else if ((r >= 0x20 && r < 0x7F) || (r > 0xA0 && r <= 0xFF)) {
      b.write(c);
    }
  }
  return b.toString().trim();
}

Future<Uint8List> relatorioPdf(Relatorio r) {
  final doc = pw.Document(title: latino(r.titulo), creator: 'Plantio');
  final normal = pw.Font.helvetica(), forte = pw.Font.helveticaBold();
  doc.addPage(pw.MultiPage(
    maxPages: 200,
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 36),
      theme: pw.ThemeData.withFont(base: normal, bold: forte).copyWith(defaultTextStyle: pw.TextStyle(font: normal, fontBold: forte, fontSize: 11, lineSpacing: 2)),
    ),
    footer: (c) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 12),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(child: pw.Text(latino(r.rodape), style: const pw.TextStyle(fontSize: 8.5, color: _apagado))),
        pw.SizedBox(width: 24),
        pw.Text('${c.pageNumber} de ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8.5, color: _apagado)),
      ]),
    ),
    build: (_) => [
      pw.Text(latino(r.titulo), style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold, color: _marinho)),
      pw.SizedBox(height: 4),
      pw.Text(latino(r.subtitulo), style: const pw.TextStyle(fontSize: 12, color: _apagado)),
      pw.SizedBox(height: 10),
      pw.Container(height: 2, color: _dourado),
      for (final s in r.secoes) ..._secao(s),
    ],
  ));
  return doc.save();
}

/// As linhas ficam soltas na página (não numa coluna só), para poderem continuar na folha seguinte.
List<pw.Widget> _secao(Secao s) => [
      pw.SizedBox(height: 18),
      pw.Text(latino(s.titulo), style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _marinho)),
      pw.SizedBox(height: 6),
      if (s.colunas.isNotEmpty)
        _tabela(s)
      else
        for (final l in s.linhas)
          l.length == 1
              ? pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: pw.Text('- ${latino(l.first)}'))
              : pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _linha, width: 0.7))),
                  child: pw.Row(children: [
                    pw.Expanded(child: pw.Text(latino(l.first))),
                    pw.Text(latino(l.last), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ]),
                ),
      if (s.nota != null) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text(latino(s.nota!), style: const pw.TextStyle(fontSize: 9.5, color: _apagado))),
    ];

pw.Widget _tabela(Secao s) {
  // nomes à esquerda; dinheiro e percentuais à direita, para comparar um embaixo do outro
  bool aDireita(String c) => const {'Bruto', 'Líquido', 'Parte', 'Guardado', 'Feito', 'Valor', 'Valor líquido', 'Hoje'}.contains(c) || c.startsWith('31/12');
  const largos = {'Título', 'Meta', 'Ficha'};
  return pw.TableHelper.fromTextArray(
    headers: [for (final c in s.colunas) latino(c)],
    data: [for (final l in s.linhas) [for (final x in l) latino(x)]],
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _linha, width: 0.7), bottom: pw.BorderSide(color: _linha, width: 0.7)),
    headerStyle: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _marinho),
    headerDecoration: const pw.BoxDecoration(color: _creme),
    cellStyle: const pw.TextStyle(fontSize: 9.5),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    columnWidths: {
      for (final (i, c) in s.colunas.indexed) i: largos.contains(c) ? const pw.FlexColumnWidth(2.4) : (c == 'Guardado' ? const pw.FlexColumnWidth(2) : const pw.FlexColumnWidth(1.35)),
    },
    headerAlignments: {for (final (i, c) in s.colunas.indexed) i: aDireita(c) ? pw.Alignment.centerRight : pw.Alignment.centerLeft},
    cellAlignments: {for (final (i, c) in s.colunas.indexed) i: aDireita(c) ? pw.Alignment.centerRight : pw.Alignment.centerLeft},
  );
}
