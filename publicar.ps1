# Publica uma nova versão do Plantio no GitHub Releases.
# O app no celular encontra a versão nova sozinho e oferece o botão "Atualizar agora".
# Não há servidor: os dados de cada pessoa ficam só no celular dela.
#
# Uso:   .\publicar.ps1 "O que mudou nesta versão"
#        .\publicar.ps1 "Texto" -Versao 2.0.0     (para escolher o número; sem isso, sobe 1 no último número)
#
# Nas novidades, nada de valores ou nomes de pessoas: as notas da versão ficam públicas no GitHub.

param(
    [Parameter(Mandatory = $true)][string]$Novidades,
    [string]$Versao
)
$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot 'app'

if (-not (Test-Path (Join-Path $app 'android\key.properties'))) {
    throw 'Falta a chave de assinatura. Rode antes:  .\criar-chave.ps1   (uma vez só).'
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'Falta o GitHub CLI. Instale com:  winget install --id GitHub.cli   e depois rode:  gh auth login'
}

Push-Location $app
try {
    # 1) Histórico da Selic e do IPCA que vai dentro do app (o celular só busca o que faltar depois)
    $ErrorActionPreference = 'Continue'
    dart run tool/taxas.dart
    if ($LASTEXITCODE) { Write-Warning 'As taxas não foram atualizadas agora; o app vai com o histórico anterior e busca o resto sozinho.' }
    $ErrorActionPreference = 'Stop'

    # 2) Testes: não publica nada quebrado
    flutter analyze | Out-Null; if ($LASTEXITCODE) { throw 'O flutter analyze achou problemas.' }
    flutter test --timeout 180s | Out-Null; if ($LASTEXITCODE) { throw 'Os testes do app falharam (rode: cd app; flutter test).' }
}
finally { Pop-Location; $ErrorActionPreference = 'Stop' }

$repo = (Select-String -Path (Join-Path $app 'lib\config.dart') -Pattern "updateRepo = '([^']+)'").Matches[0].Groups[1].Value

# 3) Número da versão (pubspec.yaml): sobe sozinho, para nunca esquecer
$pubspec = Join-Path $app 'pubspec.yaml'
$m = (Select-String -Path $pubspec -Pattern '^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)').Matches[0].Groups
$build = [int]$m[4].Value + 1
if (-not $Versao) { $Versao = "$($m[1].Value).$($m[2].Value).$([int]$m[3].Value + 1)" }
$linhas = (Get-Content $pubspec -Encoding utf8) -replace '^version:.*', "version: $Versao+$build"
[IO.File]::WriteAllLines($pubspec, $linhas, (New-Object Text.UTF8Encoding $false))  # sem BOM: o Flutter exige
Write-Host "Versão $Versao (build $build)" -ForegroundColor Yellow

# 4) Gera os APKs (sempre neste computador: a assinatura precisa ser a mesma)
Push-Location $app
try { flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64; if ($LASTEXITCODE) { throw 'O build falhou.' } }
finally { Pop-Location }

$out = Join-Path $app 'build\app\outputs\flutter-apk'
Copy-Item (Join-Path $out 'app-arm64-v8a-release.apk') (Join-Path $out 'Plantio-arm64.apk') -Force
Copy-Item (Join-Path $out 'app-armeabi-v7a-release.apk') (Join-Path $out 'Plantio-armv7.apk') -Force
Copy-Item (Join-Path $out 'Plantio-arm64.apk') (Join-Path $PSScriptRoot 'Plantio.apk') -Force

# 5) Guarda o código e publica a versão
# (o git escreve avisos inofensivos na saída de erro; não devem parar o script)
$ErrorActionPreference = 'Continue'
Push-Location $PSScriptRoot
try {
    # só o que é do projeto: o repositório é público, então extratos, planilhas e outros arquivos soltos na pasta nunca entram
    git add -A -- app publicar.ps1 criar-chave.ps1 .gitignore COMO-CONFIGURAR.md
    if ($LASTEXITCODE) { throw 'Não consegui preparar o código para o GitHub.' }
    git commit -m "Versão ${Versao}: $Novidades" -m "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" | Out-Null
    git push
    gh release create "v$Versao" (Join-Path $out 'Plantio-arm64.apk') (Join-Path $out 'Plantio-armv7.apk') `
        --repo $repo --title "Versão $Versao" --notes $Novidades
    if ($LASTEXITCODE) { throw 'Não consegui publicar no GitHub.' }
}
finally { Pop-Location }

Write-Host "Publicado! O app vai oferecer a versão $Versao na próxima vez que for aberto." -ForegroundColor Green
