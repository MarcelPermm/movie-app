param(
    [Parameter(Mandatory)][ValidateRange(1, 2100000000)][int]$BuildNumber
)

# Private local release. Reuse the signing key in the current Windows profile.
# Do not generate a replacement silently — that would break Android updates.
$ErrorActionPreference = 'Stop'
$keyDir = Join-Path $env:USERPROFILE '.android\MonkeyApp'
$key = Join-Path $keyDir 'release.jks'
$credential = Join-Path $keyDir 'release.dpapi'
if (!(Test-Path -LiteralPath $key) -or !(Test-Path -LiteralPath $credential)) {
    throw 'Local Monkey App signing key is unavailable in this Windows profile.'
}
$folder = Join-Path $PSScriptRoot '..\dist'
$output = Join-Path $folder "MonkeyApp-$BuildNumber.apk"
if (Test-Path -LiteralPath $output) { throw 'APK already exists. Use a higher build number.' }
$previous = @{}
foreach ($name in @('ANDROID_HOME', 'ANDROID_SDK_ROOT', 'GRADLE_OPTS', 'ANDROID_KEYSTORE_PATH',
                    'ANDROID_KEY_ALIAS', 'ANDROID_KEYSTORE_PASSWORD', 'ANDROID_KEY_PASSWORD')) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
Push-Location -LiteralPath $PSScriptRoot
try {
    $sdk = Join-Path $PSScriptRoot 'build\offline-sdk'
    if (Test-Path -LiteralPath "$sdk\platform-tools\adb.exe") {
        $env:ANDROID_HOME = $sdk
        $env:ANDROID_SDK_ROOT = $sdk
    }
    $env:GRADLE_OPTS = "$env:GRADLE_OPTS -Dorg.gradle.workers.max=3 -Dorg.gradle.project.kotlin.incremental=false"
    $secret = (Get-Content -Raw -LiteralPath $credential).Trim() | ConvertTo-SecureString
    $env:ANDROID_KEY_ALIAS = 'monkey'
    $env:ANDROID_KEYSTORE_PATH = $key
    $env:ANDROID_KEYSTORE_PASSWORD = [Net.NetworkCredential]::new('', $secret).Password
    $env:ANDROID_KEY_PASSWORD = $env:ANDROID_KEYSTORE_PASSWORD
    & flutter build apk --release --no-pub "--build-number=$BuildNumber" --target lib/main.dart
    if ($LASTEXITCODE -ne 0) { throw 'APK build failed.' }
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    Copy-Item -LiteralPath 'build\app\outputs\flutter-apk\app-release.apk' -Destination $output
    Get-FileHash -LiteralPath $output -Algorithm SHA256
} finally {
    foreach ($entry in $previous.GetEnumerator()) {
        [Environment]::SetEnvironmentVariable($entry.Key, $entry.Value, 'Process')
    }
    Pop-Location
}
