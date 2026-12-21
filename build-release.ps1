# Build the release APK, signed with the release key from create-signing-key.ps1.
#
#   .\build-release.ps1
#
# The file is saved as release\lhmis-<version>.apk, ready to share. Raise the
# version in pubspec.yaml (e.g. 1.0.1+2) before building an update.

$ErrorActionPreference = 'Stop'
$key = Join-Path (Split-Path $PSScriptRoot -Parent) 'signing-key\lhmis-release.jks'
if (-not (Test-Path $key)) { throw "No signing key at $key. Run .\create-signing-key.ps1 first (once)." }

# The Android build tools need Java 17 or 21. Flutter otherwise uses Android Studio's own Java,
# which is newer (25) and fails with just "What went wrong: 25.0.4".
$jdk = Get-ChildItem 'C:\Program Files\Java', 'C:\Program Files\Eclipse Adoptium', 'C:\Program Files\Microsoft' -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^jdk-?(21|17)' -and (Test-Path (Join-Path $_.FullName 'bin\java.exe')) } |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $jdk) { throw 'Java 17 or 21 (a JDK) is needed to build; none was found in Program Files.' }
$env:JAVA_HOME = $jdk.FullName
$env:GRADLE_OPTS = "-Dorg.gradle.java.home=`"$($jdk.FullName)`""
$keytool = Join-Path $jdk.FullName 'bin\keytool.exe'

$secure = Read-Host 'Signing key password' -AsSecureString
$env:LHMIS_KEYSTORE = $key
$env:LHMIS_KEYSTORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
Push-Location $PSScriptRoot
try {
    # Check the password before the long build.
    & $keytool -list -keystore $key -storepass:env LHMIS_KEYSTORE_PASSWORD -alias lhmis *> $null
    if ($LASTEXITCODE -ne 0) { throw 'That password does not open the signing key.' }

    # Real phones only (32- and 64-bit ARM); leaving out x86, which only emulators use, keeps the file smaller.
    flutter build apk --release --target-platform android-arm,android-arm64
    if ($LASTEXITCODE -ne 0) { throw 'The build failed (see above).' }

    $version = ((Select-String -Path pubspec.yaml -Pattern '^version:\s*([^+\s]+)').Matches[0].Groups[1].Value)
    New-Item -ItemType Directory -Force release | Out-Null
    $apk = Join-Path $PSScriptRoot "release\lhmis-$version.apk"
    Copy-Item build\app\outputs\flutter-apk\app-release.apk $apk -Force

    # Make sure it is signed with the release key, not the debug one (apksigner, from the Android
    # SDK, reads the signature scheme modern apps use; keytool cannot).
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $apksigner = Get-ChildItem (Join-Path $sdk 'build-tools\*\apksigner.bat') |
        Sort-Object { [version]$_.Directory.Name } | Select-Object -Last 1
    if (-not $apksigner) { throw 'apksigner was not found in the Android SDK build-tools.' }
    $signer = & $apksigner.FullName verify --print-certs $apk | Out-String
    if ($LASTEXITCODE -ne 0) { throw 'The APK signature does not verify.' }
    $expected = & $keytool -list -v -keystore $key -storepass:env LHMIS_KEYSTORE_PASSWORD -alias lhmis | Out-String
    $fingerprint = [regex]::Match($expected, 'SHA256:\s*([0-9A-F:]+)').Groups[1].Value.Replace(':', '').ToLower()
    $signed = [regex]::Match($signer, 'SHA-256 digest:\s*([0-9a-f]+)').Groups[1].Value
    if (-not $fingerprint -or $signed -ne $fingerprint) {
        throw 'The APK is not signed with the release key.'
    }
    $size = (Get-Item $apk).Length / 1MB
    Write-Host ''
    Write-Host ('Done: {0} ({1:N1} MB), signed with the release key.' -f $apk, $size) -ForegroundColor Green
}
finally {
    Pop-Location
    Remove-Item Env:LHMIS_KEYSTORE, Env:LHMIS_KEYSTORE_PASSWORD, Env:GRADLE_OPTS -ErrorAction SilentlyContinue
}
