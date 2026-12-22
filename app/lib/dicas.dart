// As dicas da aba Dicas: como não cair em golpes e o básico de investir em renda fixa.
// Texto fixo, que vai dentro do app: funciona sem internet e nada do que a pessoa lê sai do celular.
// Ao mudar uma regra (Pix, FGC, imposto), confira a fonte e atualize [conferidoEm].

const conferidoEm = 'dezembro de 2026';

class Dica {
  final String titulo;
  /// A frase que resolve, mesmo para quem não abrir o resto.
  final String resumo;
  final List<String> pontos;
  final String? fonte;
  const Dica(this.titulo, this.resumo, this.pontos, {this.fonte});
}

const golpes = [
  Dica(
    'Não acredite em juros altos demais',
    'Promessa de ganhar muito, com garantia e sem risco, é golpe.',
    [
      'Use a Selic como régua: ela está na aba Renda. Quem promete várias vezes isso não está falando de renda fixa.',
      'Na pirâmide, quem entra paga quem já estava. No começo você até recebe, para confiar e pôr mais.',
      'Desconfie se você ganha por trazer outras pessoas, ou se ninguém explica de onde vem o dinheiro.',
      'Confira no site da CVM (gov.br/cvm) se quem oferece é autorizado.',
    ],
    fonte: 'CVM',
  ),
  Dica(
    'Pressa é sinal de golpe',
    'Se tem que ser agora ou não pode contar para ninguém, não faça.',
    [
      'Quem oferece um bom investimento deixa você pensar.',
      'Espere um dia e converse com alguém de confiança antes de mandar dinheiro.',
      'Oferta que some amanhã não fazia falta hoje.',
    ],
  ),
  Dica(
    'Senha e código são só seus',
    'Nem o banco, nem o gerente, nem a família precisam deles.',
    [
      'O código que chega por mensagem é a chave da sua conta. Não leia para ninguém.',
      'Use uma senha para o banco que você não usa em mais nada.',
      'Não guarde senhas em foto nem em conversa do WhatsApp.',
    ],
    fonte: 'Febraban',
  ),
  Dica(
    'A falsa central do banco',
    'O banco nunca liga pedindo senha, código ou transferência.',
    [
      'A ligação parece real: sabem seu nome, têm música de espera e até o número do banco pode aparecer na tela.',
      'Eles contam que houve uma compra estranha e pedem senha, código ou um Pix para "proteger" o dinheiro.',
      'Desligue e abra o app do banco. Se houver uma compra estranha de verdade, ela aparece lá.',
    ],
    fonte: 'Febraban',
  ),
  Dica(
    'O motoboy que busca o cartão',
    'Nenhum banco manda buscar cartão em casa, nem cortado ao meio.',
    [
      'O chip continua funcionando mesmo com o cartão cortado.',
      'Se precisar jogar um cartão fora, corte você mesmo, passando a tesoura pelo chip.',
      'Se já entregou, bloqueie o cartão na hora pelo app do banco.',
    ],
    fonte: 'Febraban',
  ),
  Dica(
    'O parente com número novo',
    'Antes de mandar dinheiro, tenha certeza de que é mesmo a pessoa.',
    [
      'A mensagem costuma ser "troquei de número" e, logo depois, um pedido de Pix com pressa.',
      'Foto e nome não provam nada: qualquer um copia. Voz e vídeo também já podem ser imitados por computador.',
      'Combine com a família uma palavra secreta para pedidos de dinheiro. Sem a palavra, não mande.',
    ],
  ),
  Dica(
    'O falso assessor de investimentos',
    'Dinheiro de investimento só vai para conta no seu nome.',
    [
      'Golpistas copiam o nome e o site de corretoras conhecidas. Digite você o endereço, nunca pelo link que recebeu.',
      'Para investir, você transfere para a sua conta na corretora. Se pedirem Pix para uma pessoa ou outra empresa, pare.',
      'Fuja de grupos de mensagem com "sinais" e fotos de lucro.',
    ],
    fonte: 'CVM',
  ),
  Dica(
    'O app que controla o seu celular',
    'Nunca instale um app nem mostre a tela a pedido de quem ligou.',
    [
      'Com o acesso remoto, o golpista vê sua senha e mexe no banco como se fosse você.',
      'Instale apps só pela loja oficial do celular, e só quando a ideia foi sua.',
      'Se já instalou: desligue a internet do celular, apague o app e troque as senhas em outro aparelho.',
    ],
    fonte: 'Febraban',
  ),
  Dica(
    'Pagar para receber',
    'Quem tem dinheiro para lhe dar não cobra taxa antes.',
    [
      'Vale para empréstimo, prêmio, herança, processo na Justiça, valores esquecidos no banco e garantia do FGC.',
      'O FGC só atende pelo site e pelo aplicativo oficiais dele, e já alertou para golpes com o seu nome.',
      'Para consultar valores esquecidos, digite você: valoresareceber.bcb.gov.br. O serviço é gratuito.',
    ],
    fonte: 'FGC e Banco Central',
  ),
  Dica(
    'Boleto e Pix trocados',
    'Leia o nome de quem vai receber antes de confirmar.',
    [
      'A tela do banco mostra o nome antes da senha. Se não for quem você esperava, cancele.',
      'Prefira pegar o boleto no app ou no site da empresa, não por e-mail ou mensagem.',
      'Na maquininha, confira o valor no visor e não aceite se ele estiver quebrado ou coberto.',
    ],
  ),
  Dica(
    'O namoro que só existe na internet',
    'Quem você nunca viu pessoalmente e pede dinheiro está aplicando um golpe.',
    [
      'A conversa pode durar meses antes do primeiro pedido: uma viagem, um hospital, um presente preso na alfândega.',
      'Conte para alguém de confiança. Quem está de fora percebe mais fácil.',
      'Não é vergonha: são grupos que vivem disso.',
    ],
  ),
  Dica(
    'Se acontecer, aja rápido',
    'Quanto antes você avisar o banco pelo app, maior a chance de recuperar.',
    [
      'Bloqueie os cartões e troque as senhas.',
      'Se foi por Pix, abra o Pix no app e peça a devolução por golpe. O prazo é de 80 dias, mas ela depende de ainda haver dinheiro na conta de quem recebeu.',
      'Guarde as conversas e os comprovantes e registre um boletim de ocorrência.',
      'Desconfie de quem aparecer cobrando para recuperar o dinheiro: é outro golpe.',
    ],
    fonte: 'Banco Central',
  ),
  Dica(
    'Proteja-se antes',
    'Três ajustes de graça que fecham as portas mais usadas.',
    [
      'BC Protege+: impede que abram contas no seu nome. Ative em meubc.bcb.gov.br, com a sua conta gov.br.',
      'Registrato, no mesmo site: mostra as contas, os empréstimos e as chaves Pix no seu nome. Olhe uma vez por semestre.',
      'No app do banco, diminua o limite do Pix, principalmente o da noite. Dá para aumentar quando precisar.',
    ],
    fonte: 'Banco Central',
  ),
];

const investir = [
  Dica(
    'Primeiro, a reserva',
    'Guarde alguns meses de gastos onde dê para sacar no mesmo dia.',
    [
      'Assim uma emergência não obriga você a sacar um título antes da hora.',
      'O que serve: Tesouro Selic, Tesouro Reserva ou CDB com resgate diário.',
      'Muita gente usa de seis a doze meses de gastos como referência.',
    ],
  ),
  Dica(
    'O prazo é do plano, não do banco',
    'Escolha títulos que vencem perto de quando você vai usar o dinheiro.',
    [
      'Viagem daqui a dois anos pede título de até dois anos.',
      'Prazo longo costuma pagar mais, mas prende. Pergunte sempre: posso sacar antes? Quanto perco?',
      'Dividir em vencimentos diferentes faz um pouco do dinheiro voltar todo ano.',
    ],
  ),
  Dica(
    'O limite do FGC',
    'CDB, LCI e LCA têm garantia de até R\$ 250 mil por banco.',
    [
      'O limite vale por CPF e soma tudo o que você tem no mesmo banco ou grupo, já com os rendimentos.',
      'Há também um teto de R\$ 1 milhão a cada quatro anos, somando todos os bancos.',
      'Tesouro Direto não entra no FGC: quem garante é o governo federal. Fundos e previdência também não têm FGC.',
      'O Plantio avisa no Início quando um banco chega perto do limite.',
    ],
    fonte: 'FGC',
  ),
  Dica(
    'Juros altos são o preço do risco',
    'Quanto mais um banco paga acima dos outros, maior a chance de ele não conseguir devolver.',
    [
      'Banco sólido consegue dinheiro pagando pouco. Quem oferece muito mais costuma ser quem os outros já evitam.',
      'Faça a conta do que ganha a mais: em R\$ 10 mil, 130% do CDI em vez de 100% dá cerca de R\$ 370 em um ano, já sem imposto. Vale a preocupação?',
      'Compare o mesmo prazo em três bancos. Se só um paga bem mais, desconfie.',
      'Se ainda assim quiser, fique bem abaixo do limite do FGC e use só dinheiro que pode esperar.',
    ],
  ),
  Dica(
    'Quanto mais tempo, menos imposto',
    'No CDB e no Tesouro, o imposto cai de 22,5% para 15% em dois anos.',
    [
      'Até 6 meses: 22,5%. Até 1 ano: 20%. Até 2 anos: 17,5%. Depois disso: 15%.',
      'O imposto é só sobre o rendimento, nunca sobre o que você aplicou.',
      'Nos primeiros 30 dias também há IOF, que diminui a cada dia. Evite sacar antes disso.',
    ],
  ),
  Dica(
    'LCI e LCA: a regra muda em 2027',
    'Títulos emitidos a partir de 1º de janeiro de 2027 pagam 5% de imposto sobre o rendimento.',
    [
      'As que foram emitidas e pagas até 31 de dezembro de 2026 continuam sem imposto até o vencimento.',
      'Os 5% são fixos, não importa o prazo. Ainda é menos que o CDB.',
      'CDB e Tesouro Direto não mudam.',
      'O Plantio já faz essa conta sozinho, pela data de cada aplicação.',
    ],
    fonte: 'Lei 15.588, de 15/12/2026',
  ),
  Dica(
    'Compare o que sobra no bolso',
    'Olhe o rendimento depois do imposto, não a taxa do anúncio.',
    [
      'Uma LCI sem imposto a 90% do CDI rende mais do que um CDB a 100% do CDI, em qualquer prazo.',
      'Depois de dois anos, um CDB precisa de cerca de 106% do CDI para empatar com essa LCI.',
      'Na Carteira, "Se sacar hoje" já mostra os seus títulos sem o imposto.',
    ],
  ),
  Dica(
    'Tesouro IPCA+ e Prefixado balançam',
    'Quem espera o vencimento recebe a taxa combinada. Quem vende antes pode perder.',
    [
      'O preço muda todo dia: quando os juros sobem, ele cai.',
      'Isso não é prejuízo se você não vender. Por isso, use para dinheiro com data certa.',
      'O Tesouro Selic quase não balança e serve para o que pode ser preciso antes.',
    ],
  ),
  Dica(
    'A inflação come quieta',
    'O que importa é quanto você ganha acima da inflação.',
    [
      'Se rende 10% e os preços sobem 5%, você ficou perto de 5% mais rico, não 10%.',
      'Dinheiro parado na conta perde valor todo mês.',
      'Títulos IPCA+ ajudam a proteger planos de muitos anos.',
    ],
  ),
  Dica(
    'Dívida cara vem antes',
    'Nenhuma renda fixa rende mais que os juros do cartão ou do cheque especial.',
    [
      'Quitar essa dívida é o melhor investimento que existe: o ganho é certo.',
      'Não faça empréstimo para investir, mesmo que ofereçam.',
      'Antes de assinar um consignado, pergunte o custo total, não só a parcela.',
    ],
  ),
  Dica(
    'Um pouco todo mês',
    'Constância faz mais diferença do que achar a melhor taxa.',
    [
      'Aplique logo que o dinheiro entra, não com o que sobra.',
      'Quando receber juros ou um título vencer, reaplique o que não for usar.',
      'O lembrete do Plantio avisa no dia que você escolher, em Ajustes.',
    ],
  ),
  Dica(
    'Alguém precisa saber',
    'Conte a uma pessoa de confiança onde estão os seus investimentos.',
    [
      'Só os nomes dos bancos e corretoras, nunca as senhas.',
      'Mantenha o seu cadastro atualizado em cada um deles.',
      'Uma cópia de segurança do Plantio guarda essa lista. A senha da cópia fica com você.',
    ],
  ),
];

/// A dica do dia: alterna entre golpes e investimentos e passa por todas antes de repetir.
Dica dicaDoDia(String hoje) {
  final d = DateTime.parse('${hoje}T00:00:00Z').millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  final lista = d.isEven ? golpes : investir;
  return lista[(d ~/ 2) % lista.length];
}
