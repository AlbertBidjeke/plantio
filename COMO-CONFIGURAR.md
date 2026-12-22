# Plantio: configuração

App pessoal de acompanhamento de renda fixa (Tesouro Selic, Tesouro Reserva, IPCA+, Prefixado, CDB, LCI/LCA).
**Não há servidor:** os dados de cada pessoa ficam só no celular dela. O app só usa a internet para
buscar a Selic (Banco Central), a inflação (IBGE) e as versões novas (GitHub).

| Parte | Onde fica | Custo |
|---|---|---|
| App Android (APK) | No celular; versões novas no GitHub Releases (`AlbertBidjeke/plantio`) | Grátis |
| Dados da pessoa | Só no celular (pasta privada do app) | Grátis |

## Para alguém começar a usar

1. Mande o APK (`Plantio-arm64.apk` da página de versões do GitHub, ou pelo WhatsApp).
2. A pessoa instala, digita o nome e toca em **Começar**. Não há convite nem cadastro.
3. Depois disso o app abre com a senha ou a digital do celular.

## Segurança dos dados

- Os valores nunca saem do celular, a não ser na cópia de segurança que a própria pessoa salva.
- O app trava depois de 5 minutos parado e abre com a senha/digital do celular.
- Avisos na tela bloqueada não mostram valores. O app não pede senha de banco nem CPF.
- **Backup automático do Android:** o arquivo dos dados vai para a conta Google da pessoa, criptografado
  com a senha do celular (só funciona se o celular tiver senha, padrão ou PIN). O Android faz isso sozinho,
  mais ou menos uma vez por dia, com o celular carregando e no Wi-Fi.
- **Cópia com senha** (Ajustes → Salvar uma cópia): um arquivo `.plantio` criptografado (AES-256-GCM,
  senha passada por PBKDF2-SHA512 com 210 mil rodadas). Pode ir para o Drive ou o WhatsApp: sem a senha,
  ninguém lê. O Início lembra de salvar uma cópia nova a cada 60 dias.
- Celular novo: instalar o Plantio e tocar em **Já usei o Plantio: restaurar uma cópia**.
- Passar o celular adiante: Ajustes → **Apagar tudo deste celular**.
- Se o arquivo dos dados estragar, o app volta pela cópia do começo do dia; se nem ela servir, não apaga
  nada e oferece restaurar uma cópia.

## Primeira publicação (uma vez)

```powershell
.\criar-chave.ps1                                         # chave que assina o APK; copie-a para fora do PC
gh repo create AlbertBidjeke/plantio --public --source . --remote origin
.\publicar.ps1 "Primeira versão"
```

## Versões novas

```powershell
.\publicar.ps1 "O que mudou nesta versão"
```

Atualiza o histórico da Selic e do IPCA que vai dentro do app, roda os testes, gera o APK assinado,
guarda o código no GitHub e publica a versão. O app oferece **"Atualizar agora"** na próxima abertura.

**Chave de assinatura:** `app/android/plantio.jks` + `app/android/key.properties`. Nunca vão para o
GitHub. Sem ela o Android não aceita atualizações por cima e o app precisa ser reinstalado (com a cópia
de segurança, os dados voltam).

## Testar no computador

```powershell
cd app
flutter test                                              # contas, regras dos dados, cópia com senha, taxas
flutter run -d chrome --dart-define=EXEMPLO=true          # botão "Carregar exemplo (Helena)" na entrada
dart run tool/taxas.dart                                  # refaz assets/taxas.json (Selic desde 2016 e IPCA)
```

## Como o app calcula

- **CDI do dia** = Selic − 0,10 p.p., só em dias úteis (feriados nacionais inclusos).
- **Selic**: histórico desde 2016 dentro do app; o celular busca os dias novos no Banco Central (no máximo
  a cada 3 horas). Dia útil ainda sem Selic publicada usa a última taxa, marcado como estimado.
- **IPCA+**: inflação do mês do IBGE espalhada pelos dias úteis; o último mês conhecido vale para os seguintes.
- **Tesouro Reserva**: 100% da Selic do dia, sem vencimento obrigatório (resgate a qualquer hora pelo Pix); IR como o Tesouro.
- A poupança saiu das opções; títulos de poupança de cópias antigas continuam sendo lidos e calculados.
- **IR** regressivo (22,5% → 15%) e **IOF** nos 30 primeiros dias; LCI/LCA isentas se aplicadas até 31/12/2026 e com 5% a partir de 2027 (Lei 15.588/2026).
- **Resgates** saem das aplicações mais antigas primeiro. Ao "Conferir com o extrato", o app ajusta o
  saldo e passa a contar dali.
- **Renda por mês** = quanto a carteira rende por mês hoje, já sem o IR de longo prazo.
- **FGC**: soma por banco (CDB, LCI, LCA); aviso a partir de 80% de R$ 250 mil.
