# Cria a chave que assina o APK do Plantio. Rode UMA vez só, antes da primeira publicação.
# O Android só instala uma atualização por cima se ela vier assinada com a mesma chave:
# perder a chave = ter de desinstalar o app (e entrar de novo com convite) em todos os celulares.
#
# Uso:   .\criar-chave.ps1
#
# Depois: guarde uma cópia de app\android\plantio.jks e app\android\key.properties fora deste computador
# (um pen drive, ou o cofre de senhas). Os dois nunca vão para o GitHub (.gitignore).

$ErrorActionPreference = 'Stop'
$android = Join-Path $PSScriptRoot 'app\android'
$jks = Join-Path $android 'plantio.jks'
$props = Join-Path $android 'key.properties'
if ((Test-Path $jks) -or (Test-Path $props)) { throw 'A chave já existe. Não crie outra: as atualizações deixariam de instalar.' }

$keytool = Get-Command keytool -ErrorAction SilentlyContinue
if (-not $keytool) {
    $jdk = Get-ChildItem 'C:\Program Files\*\jdk-17*\bin\keytool.exe', 'C:\Program Files\Java\*\bin\keytool.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $jdk) { throw 'Não achei o keytool (vem com o Java 17).' }
    $keytool = $jdk.FullName
} else { $keytool = $keytool.Source }

# senha aleatória de 32 letras: ninguém precisa decorar, ela fica no key.properties
$letras = [char[]]'ABCDEFGHJKMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
$bytes = New-Object byte[] 64
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$senha = -join ($bytes | Where-Object { $_ -lt 220 } | Select-Object -First 32 | ForEach-Object { $letras[$_ % $letras.Length] })

& $keytool -genkeypair -v -keystore $jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias plantio `
    -storepass $senha -keypass $senha -dname 'CN=Plantio, OU=Pessoal, O=Pessoal, C=BR' | Out-Null
if ($LASTEXITCODE) { throw 'O keytool falhou.' }

$conteudo = "storePassword=$senha`nkeyPassword=$senha`nkeyAlias=plantio`nstoreFile=../plantio.jks`n"
[IO.File]::WriteAllText($props, $conteudo, (New-Object Text.UTF8Encoding $false))
Write-Host 'Chave criada em app\android\plantio.jks (senha em app\android\key.properties).' -ForegroundColor Green
Write-Host 'Faça agora uma cópia dos dois arquivos fora deste computador.' -ForegroundColor Yellow
