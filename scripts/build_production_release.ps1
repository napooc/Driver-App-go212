# =============================================================================
# GO212 Driver App — Production Signed Release APK Builder + Verifier
# =============================================================================
# Primary & default distribution workflow: privately distributed, production-signed
# Android APK (NO Google Play publication, NO mandatory AAB).
# Windows PowerShell 5.1 compatible.
#
# - Uses project FVM SDK exclusively (never touches global Flutter).
# - Verifies production API & Socket defaults (zero staging overrides).
# - Requires permanent release keystore (key.properties / GO212_KEYSTORE_* / CM_KEYSTORE_*).
# - Never prints passwords, key.properties contents, or API keys.
# - Verifies apksigner (non-debug cert), 16 KB zipalign, aapt2 badging & manifest metadata,
#   native ABIs, and prints exact APK path + SHA-256 checksum.
# - Pass -IncludeAab only if an optional App Bundle is ever needed.
# - Does NOT distribute, install, or uninstall any app on any device.
# =============================================================================
param(
  [switch]$IncludeAab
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
if ($AppConfig -notmatch "defaultValue:\s*'https://api\.api-go212\.online'") {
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

# 3. Build signed production APK (primary workflow; zero --dart-define staging overrides)
Write-Host 'Building signed production APK (fvm flutter build apk --release)...' -ForegroundColor Cyan
& fvm flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "APK release build failed ($LASTEXITCODE)" }

# 4. Locate Android SDK build-tools
$Sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$LatestTools = Get-ChildItem -Path (Join-Path $Sdk 'build-tools') -Directory -ErrorAction Stop | Sort-Object Name -Descending | Select-Object -First 1
$ApkSigner = Join-Path $LatestTools.FullName 'apksigner.bat'
$ZipAlign = Join-Path $LatestTools.FullName 'zipalign.exe'
$Aapt2 = Join-Path $LatestTools.FullName 'aapt2.exe'

$ApkPath = Join-Path $RepoRoot 'build\app\outputs\flutter-apk\app-release.apk'
if (-not (Test-Path $ApkPath)) { throw "Expected release APK missing: $ApkPath" }

# 5. Signature & non-debug certificate check
Write-Host '=== [1/4] APK SIGNATURE VERIFICATION (apksigner) ===' -ForegroundColor Cyan
$SigOut = & $ApkSigner verify --verbose --print-certs $ApkPath 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "apksigner verification failed ($LASTEXITCODE):`n$SigOut" }
if ($SigOut -match 'CN=Android Debug') {
  throw 'SECURITY ABORT: APK is signed with Android Debug certificate!'
}
$SigOut -split "`r?`n" | Select-String -Pattern 'Verifies|Verified using|Signer #1 certificate (DN|SHA-256|SHA-1|MD5)|Number of signers' | ForEach-Object { Write-Host $_.Line }

# 6. 16 KB page-size alignment check
Write-Host '=== [2/4] 16 KB PAGE-SIZE ALIGNMENT CHECK (zipalign -P 16) ===' -ForegroundColor Cyan
& $ZipAlign -c -P 16 4 $ApkPath
if ($LASTEXITCODE -ne 0) { throw "16 KB zipalign check failed ($LASTEXITCODE)" }
Write-Host 'ZIPALIGN_16KB_OK=true' -ForegroundColor Green

# 7. Package, versionCode, non-debuggable, ABIs & metadata presence (no secret values!)
Write-Host '=== [3/4] PACKAGE, VERSION, NON-DEBUGGABLE & ABI CHECK (aapt2) ===' -ForegroundColor Cyan
$Badging = & $Aapt2 dump badging $ApkPath 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { throw "aapt2 dump badging failed ($LASTEXITCODE)" }
if ($Badging -match "application-debuggable") {
  throw 'SECURITY ABORT: release APK has application-debuggable flag!'
}
$Badging -split "`r?`n" | Select-String -Pattern "^package:|^sdkVersion:|^targetSdkVersion:|^native-code:" | ForEach-Object { Write-Host $_.Line }

$ManifestTree = & $Aapt2 dump xmltree --file AndroidManifest.xml $ApkPath 2>&1 | Out-String
$HasMapsKey = $ManifestTree -match 'com\.google\.android\.geo\.API_KEY'
$HasStagingRef = $ManifestTree -match 'staging-api\.api-go212\.online'
if ($HasStagingRef) { throw 'ABORT: staging-api.api-go212.online found in APK AndroidManifest.xml!' }
Write-Host "MANIFEST_MAPS_KEY_META_PRESENT=$HasMapsKey"
Write-Host "MANIFEST_HAS_STAGING_REF=$HasStagingRef"
Write-Host 'NON_DEBUGGABLE_OK=true' -ForegroundColor Green

# 8. Checksum summary
Write-Host '=== [4/4] RELEASE ARTIFACT CHECKSUM ===' -ForegroundColor Cyan
$ApkSize = (Get-Item $ApkPath).Length
$ApkHash = (Get-FileHash -Algorithm SHA256 -Path $ApkPath).Hash.ToLowerInvariant()
Write-Host "RELEASE_APK=$ApkPath" -ForegroundColor Green
Write-Host "RELEASE_APK_BYTES=$ApkSize" -ForegroundColor Green
Write-Host "RELEASE_APK_SHA256=$ApkHash" -ForegroundColor Green

# Optional AAB (NOT required for private APK distribution)
if ($IncludeAab) {
  Write-Host 'Building OPTIONAL App Bundle (-IncludeAab)...' -ForegroundColor Cyan
  & fvm flutter build appbundle --release
  if ($LASTEXITCODE -ne 0) { throw "AAB release build failed ($LASTEXITCODE)" }
  $AabPath = Join-Path $RepoRoot 'build\app\outputs\bundle\release\app-release.aab'
  $JarSigner = 'C:\Program Files\Java\jdk-17\bin\jarsigner.exe'
  if (Test-Path $JarSigner) {
    & $JarSigner -verify $AabPath
    if ($LASTEXITCODE -ne 0) { throw "jarsigner verification failed ($LASTEXITCODE)" }
  }
  $AabHash = (Get-FileHash -Algorithm SHA256 -Path $AabPath).Hash.ToLowerInvariant()
  Write-Host "OPTIONAL_AAB=$AabPath ($((Get-Item $AabPath).Length) bytes, sha256=$AabHash)" -ForegroundColor Green
}
