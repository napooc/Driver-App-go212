# =============================================================================
# GO212 Driver App — Production Release APK & AAB Builder + Verifier
# =============================================================================
# Windows PowerShell 5.1 compatible.
# - Uses project FVM SDK exclusively (never touches global Flutter).
# - Verifies production API & Socket defaults (zero staging overrides).
# - Requires valid release signing (key.properties / GO212_KEYSTORE_* / CM_KEYSTORE_*).
# - Builds both signed APK & AAB, then verifies signature, 16 KB alignment & SHA-256.
# - Does NOT publish to Google Play or install/uninstall on any device.
# =============================================================================
param(
  [switch]$SkipAab
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

if (-not (Test-Path (Join-Path $RepoRoot '.fvmrc'))) {
  throw 'Missing .fvmrc in Driver-App-go212 root. Refusing to run with global Flutter.'
}

# 1. Verify production endpoints only (zero staging defaults)
$AppConfigPath = Join-Path $RepoRoot 'lib\core\config\app_config.dart'
$AppConfig = Get-Content -Raw $AppConfigPath
if ($AppConfig -match 'staging-api\.api-go212\.online') {
  throw 'ABORT: staging-api.api-go212.online found in app_config.dart!'
}
if (($AppConfig -notmatch "defaultValue:\s*'https://api\.api-go212\.online'")) {
  throw 'ABORT: app_config.dart does not default to https://api.api-go212.online!'
}

# 2. Verify release signing configuration exists (never print secrets!)
$HasKeyProps = Test-Path (Join-Path $RepoRoot 'android\key.properties')
$HasGo212Env = [bool]($env:GO212_KEYSTORE_PATH -and $env:GO212_KEYSTORE_PASSWORD -and $env:GO212_KEY_ALIAS -and $env:GO212_KEY_PASSWORD)
$HasCmEnv = [bool]($env:CM_KEYSTORE_PATH -and $env:CM_KEYSTORE_PASSWORD -and $env:CM_KEY_ALIAS -and $env:CM_KEY_PASSWORD)
if (-not ($HasKeyProps -or $HasGo212Env -or $HasCmEnv)) {
  throw 'ABORT: Release signing not configured. Create android/key.properties or set GO212_KEYSTORE_* / CM_KEYSTORE_* env vars.'
}

$SourceLabel = if ($HasKeyProps) { 'android/key.properties' } elseif ($HasGo212Env) { 'GO212_KEYSTORE_*' } else { 'CM_KEYSTORE_*' }
Write-Host "Signing source detected: $SourceLabel (values never printed)" -ForegroundColor Cyan

# 3. Build signed production APK & AAB (zero --dart-define staging overrides)
Write-Host 'Building signed production APK (fvm flutter build apk --release)...' -ForegroundColor Cyan
& fvm flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "APK release build failed ($LASTEXITCODE)" }

if (-not $SkipAab) {
  Write-Host 'Building signed production AAB (fvm flutter build appbundle --release)...' -ForegroundColor Cyan
  & fvm flutter build appbundle --release
  if ($LASTEXITCODE -ne 0) { throw "AAB release build failed ($LASTEXITCODE)" }
}

# 4. Locate Android SDK build-tools & JDK jarsigner
$Sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$BuildToolsRoot = Join-Path $Sdk 'build-tools'
$LatestTools = Get-ChildItem -Path $BuildToolsRoot -Directory -ErrorAction Stop | Sort-Object Name -Descending | Select-Object -First 1
$ApkSigner = Join-Path $LatestTools.FullName 'apksigner.bat'
$ZipAlign = Join-Path $LatestTools.FullName 'zipalign.exe'
$JarSigner = 'C:\Program Files\Java\jdk-17\bin\jarsigner.exe'
if (-not (Test-Path $JarSigner)) {
  $JarSigner = (Get-Command jarsigner -ErrorAction SilentlyContinue).Source
}

$ApkPath = Join-Path $RepoRoot 'build\app\outputs\flutter-apk\app-release.apk'
$AabPath = Join-Path $RepoRoot 'build\app\outputs\bundle\release\app-release.aab'

Write-Host '=== APK SIGNATURE VERIFICATION (apksigner) ===' -ForegroundColor Cyan
& $ApkSigner verify --verbose --print-certs $ApkPath
if ($LASTEXITCODE -ne 0) { throw "apksigner verification failed ($LASTEXITCODE)" }

Write-Host '=== 16 KB PAGE-SIZE ALIGNMENT CHECK (zipalign -P 16) ===' -ForegroundColor Cyan
if (Test-Path $ZipAlign) {
  & $ZipAlign -c -P 16 4 $ApkPath
  if ($LASTEXITCODE -ne 0) { throw "16 KB zipalign check failed ($LASTEXITCODE)" }
  Write-Host 'ZIPALIGN_16KB_OK=true' -ForegroundColor Green
}

$ApkHash = (Get-FileHash -Algorithm SHA256 -Path $ApkPath).Hash.ToLowerInvariant()
Write-Host "RELEASE_APK=$ApkPath ($((Get-Item $ApkPath).Length) bytes, sha256=$ApkHash)" -ForegroundColor Green

if ((-not $SkipAab) -and (Test-Path $AabPath)) {
  if ($JarSigner -and (Test-Path $JarSigner)) {
    Write-Host '=== AAB SIGNATURE VERIFICATION (jarsigner) ===' -ForegroundColor Cyan
    & $JarSigner -verify $AabPath
    if ($LASTEXITCODE -ne 0) { throw "jarsigner verification failed ($LASTEXITCODE)" }
  }
  $AabHash = (Get-FileHash -Algorithm SHA256 -Path $AabPath).Hash.ToLowerInvariant()
  Write-Host "RELEASE_AAB=$AabPath ($((Get-Item $AabPath).Length) bytes, sha256=$AabHash)" -ForegroundColor Green
}
