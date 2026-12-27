# =============================================================================
# GO212 Driver App — Phase D1.6.2 Isolated Staging Debug APK Builder
# =============================================================================
# Windows PowerShell 5.1 compatible.
# Builds against https://staging-api.api-go212.online via --dart-define ONLY.
# Production defaults in lib/core/config/app_config.dart remain 100% untouched.
# Does NOT install to a device automatically; pass -InstallDeviceId to install.
# =============================================================================
param(
  [string]$StagingUrl = 'https://staging-api.api-go212.online',
  [string]$InstallDeviceId = ''
)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

if (-not (Test-Path (Join-Path $RepoRoot '.fvmrc'))) {
  throw 'Missing .fvmrc in Driver-App-go212 root. Refusing to run with global Flutter.'
}

$AllowedStagingUrls = @('https://staging-api.api-go212.online')
if ($AllowedStagingUrls -notcontains $StagingUrl) {
  throw "Refusing unexpected staging URL '$StagingUrl'. Allowed: $($AllowedStagingUrls -join ', ')"
}

Write-Host "Building GO212 Driver App debug APK for staging: $StagingUrl" -ForegroundColor Cyan
Write-Host 'Global Flutter is untouched; using project FVM SDK.' -ForegroundColor DarkGray

& fvm flutter build apk --debug `
  "--dart-define=GO212_API_BASE_URL=$StagingUrl" `
  "--dart-define=GO212_SOCKET_URL=$StagingUrl"

if ($LASTEXITCODE -ne 0) {
  throw "fvm flutter build apk --debug failed with exit code $LASTEXITCODE"
}

$ApkPath = Join-Path $RepoRoot 'build\app\outputs\flutter-apk\app-debug.apk'
if (-not (Test-Path $ApkPath)) {
  throw "Expected APK not found at $ApkPath"
}

$ApkInfo = Get-Item $ApkPath
Write-Host "STAGING_APK_READY=$ApkPath ($($ApkInfo.Length) bytes)" -ForegroundColor Green

if (-not [string]::IsNullOrWhiteSpace($InstallDeviceId)) {
  Write-Host "Installing in-place (-r, preserving app data) on device $InstallDeviceId..." -ForegroundColor Cyan
  & adb -s $InstallDeviceId install -r $ApkPath
  if ($LASTEXITCODE -ne 0) {
    throw "adb install -r failed with exit code $LASTEXITCODE"
  }
}
