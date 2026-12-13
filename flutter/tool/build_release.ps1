# Сборка подписанного release-APK для RuStore. Windows PowerShell 5.1.
param(
    [string]$SymbolsRoot = "$PSScriptRoot\..\release\symbols",
    # Блок рекламы за награду из кабинета РСЯ (R-M-…); можно задать переменной среды YANDEX_REWARDED_ID.
    [string]$AdUnitId = $env:YANDEX_REWARDED_ID,
    # Собрать без рекламы (кнопки удвоения награды не будет).
    [switch]$NoAds
)

$ErrorActionPreference = 'Stop'

if (-not $NoAds -and -not $AdUnitId) {
    Write-Host 'Ошибка: не задан блок рекламы. Укажите -AdUnitId R-M-... (или YANDEX_REWARDED_ID), либо -NoAds.'
    exit 1
}
if ($AdUnitId -like 'demo-*') {
    Write-Host 'Ошибка: тестовый блок рекламы в выпускную сборку не ставится.'
    exit 1
}
$adDefine = @()
if (-not $NoAds) { $adDefine = @("--dart-define=YANDEX_REWARDED_ID=$AdUnitId") }

# Запуск нативной команды: stderr не должен ронять скрипт, код возврата проверяет вызывающий.
function Invoke-Native {
    param([string]$Exe, [string[]]$CmdArgs)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $Exe @CmdArgs 2>&1 | ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prev
    }
    return @{ Code = $code; Lines = @($lines) }
}

# Каталог Android SDK: ANDROID_HOME, затем local.properties, затем запасной путь.
function Find-AndroidSdk {
    param([string]$LocalProps)
    $cands = @()
    if ($env:ANDROID_HOME) { $cands += $env:ANDROID_HOME }
    if (Test-Path $LocalProps) {
        $m = Select-String -Path $LocalProps -Pattern '^sdk\.dir=(.+)$' | Select-Object -First 1
        if ($m) {
            $p = $m.Matches[0].Groups[1].Value.Trim().Replace('\:', ':').Replace('\\', '\')
            $cands += $p
        }
    }
    $cands += 'E:\Utils\sdks\android-stuff\android-sdk'
    foreach ($c in $cands) {
        if (Test-Path (Join-Path $c 'build-tools')) { return $c }
    }
    return $null
}

# Новейший каталог build-tools, где есть apksigner.bat.
function Find-BuildTools {
    param([string]$Sdk)
    $dirs = Get-ChildItem (Join-Path $Sdk 'build-tools') -Directory -ErrorAction SilentlyContinue
    $list = @()
    foreach ($d in $dirs) {
        $v = $null
        if ([version]::TryParse($d.Name, [ref]$v) -and (Test-Path (Join-Path $d.FullName 'apksigner.bat'))) {
            $list += [pscustomobject]@{ Dir = $d.FullName; Ver = $v }
        }
    }
    if ($list.Count -eq 0) { return $null }
    return ($list | Sort-Object Ver -Descending | Select-Object -First 1).Dir
}

# Шаги 5-6: подпись и манифест. Возвращает $null при ошибке, иначе versionName/versionCode.
function Test-Apk {
    param([string]$Apk, [string]$BuildTools)
    $apksigner = Join-Path $BuildTools 'apksigner.bat'
    $aapt = Join-Path $BuildTools 'aapt.exe'

    $r = Invoke-Native $apksigner @('verify', '--print-certs', $Apk)
    $r.Lines | ForEach-Object { Write-Host $_ }
    if ($r.Code -ne 0) {
        Write-Host 'Ошибка: подпись APK не прошла проверку.'
        return $null
    }
    if (($r.Lines -join "`n") -match 'CN=Android Debug') {
        Write-Host 'Ошибка: APK подписан debug-ключом.'
        return $null
    }

    $b = Invoke-Native $aapt @('dump', 'badging', $Apk)
    if ($b.Code -ne 0) {
        Write-Host 'Ошибка: aapt dump badging не выполнился.'
        return $null
    }
    $b.Lines | Where-Object { $_ -match '^(package:|sdkVersion:|targetSdkVersion:|application-label:|native-code:)' } |
        ForEach-Object { Write-Host $_ }

    $p = Invoke-Native $aapt @('dump', 'permissions', $Apk)
    if ($p.Code -ne 0) {
        Write-Host 'Ошибка: aapt dump permissions не выполнился.'
        return $null
    }
    $p.Lines | ForEach-Object { Write-Host $_ }
    if (($p.Lines -join "`n") -match 'uses-permission') {
        Write-Host 'Предупреждение: в APK есть uses-permission, проверьте, что они нужны.'
    }

    $pkgLine = $b.Lines | Where-Object { $_ -match '^package:' } | Select-Object -First 1
    $vc = [regex]::Match("$pkgLine", "versionCode='([^']*)'").Groups[1].Value
    $vn = [regex]::Match("$pkgLine", "versionName='([^']*)'").Groups[1].Value
    if (-not $vc -or -not $vn) {
        Write-Host 'Ошибка: не удалось прочитать versionCode/versionName.'
        return $null
    }
    return @{ Name = $vn; Code = $vc }
}

# Основной ход — только при запуске файла (не при выборке функций для проверки).
if ($MyInvocation.InvocationName -eq '.') { return }

$root = Split-Path -Parent $PSScriptRoot
$appDir = Join-Path $root 'app'
$SymbolsRoot = [IO.Path]::GetFullPath($SymbolsRoot).TrimEnd('\', '/')

# 1. Ключ выпуска
if (-not (Test-Path (Join-Path $appDir 'android\key.properties'))) {
    Write-Host 'Ошибка: Нет ключа выпуска (app/android/key.properties).'
    exit 1
}

# 2. Версия
$line = Select-String -Path (Join-Path $appDir 'pubspec.yaml') -Pattern '^version:\s*(\S+)' | Select-Object -First 1
if (-not $line) {
    Write-Host 'Ошибка: в pubspec.yaml нет строки version.'
    exit 1
}
$version = $line.Matches[0].Groups[1].Value
$pubName, $pubCode = $version -split '\+', 2
Write-Host "Версия: $version"

# 3. Символы
$symbolsDir = Join-Path $SymbolsRoot $version
if (Test-Path $symbolsDir) {
    Write-Host 'Ошибка: Версия уже собиралась: поднимите +N в pubspec.'
    exit 1
}

$sdk = Find-AndroidSdk (Join-Path $appDir 'android\local.properties')
if (-not $sdk) {
    Write-Host 'Ошибка: не найден Android SDK (build-tools).'
    exit 1
}
$bt = Find-BuildTools $sdk
if (-not $bt) {
    Write-Host "Ошибка: в $sdk нет build-tools с apksigner.bat."
    exit 1
}

if (-not $env:JAVA_HOME -and -not (Get-Command java -ErrorAction SilentlyContinue)) {
    $env:JAVA_HOME = 'E:\Utils\sdks\android-stuff\jdk-17.0.20.1+1'
}

# 4. Сборка (папка символов удаляется при любой неудаче)
$ok = $false
New-Item -ItemType Directory -Force -Path $symbolsDir | Out-Null
try {
    Push-Location $appDir
    try {
        # Без очистки Flutter может взять готовый код из прошлой сборки и не записать символы (*.symbols).
        flutter clean | Out-Host
        flutter build apk --release --obfuscate "--split-debug-info=$symbolsDir" @adDefine
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    if ($code -ne 0) {
        Write-Host 'Ошибка: сборка не удалась.'
        exit 1
    }
    if (-not (Get-ChildItem $symbolsDir -Filter '*.symbols' -ErrorAction SilentlyContinue)) {
        Write-Host 'Ошибка: в папке символов нет *.symbols.'
        exit 1
    }
    $ok = $true
} finally {
    if (-not $ok -and (Test-Path $symbolsDir)) { Remove-Item -Recurse -Force $symbolsDir }
}

# 5-6. Подпись и манифест
$apk = Join-Path $appDir 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $apk)) {
    Write-Host "Ошибка: нет файла $apk."
    exit 1
}
$info = Test-Apk $apk $bt
if (-not $info) { exit 1 }
if ($info.Name -ne $pubName -or $info.Code -ne $pubCode) {
    Write-Host "Предупреждение: в APK $($info.Name)+$($info.Code), в pubspec $version."
}

# 7. Копия
$outDir = Join-Path (Split-Path -Parent $SymbolsRoot) 'apk'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$dest = Join-Path $outDir "petropavlovsk-$($info.Name)-$($info.Code).apk"
Copy-Item $apk $dest -Force
$size = [math]::Round((Get-Item $dest).Length / 1MB, 1)
$hash = (Get-FileHash $dest -Algorithm SHA256).Hash
Write-Host "Готово: $dest"
Write-Host "Размер: $size МБ"
Write-Host "SHA-256: $hash"
exit 0
