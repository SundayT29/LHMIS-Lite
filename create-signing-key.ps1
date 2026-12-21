# Create the key that signs every release of the LHMIS app. Run it ONCE.
#
#   .\create-signing-key.ps1
#
# Every update must be signed with this same key, or phones refuse to install
# it over the old version. So keep the key file AND its password safe, with a
# copy away from this PC (for example on OneDrive and a USB stick). It is kept
# outside the project folder so it can never be uploaded to GitHub.

$ErrorActionPreference = 'Stop'
$folder = Join-Path (Split-Path $PSScriptRoot -Parent) 'LHMIS-Mobile-key'
$key = Join-Path $folder 'lhmis-release.jks'

if (Test-Path $key) {
    throw "A signing key already exists at $key. Do not replace it: updates must use the same key."
}
$keytool = Get-Command keytool -ErrorAction SilentlyContinue
if (-not $keytool) { throw 'keytool was not found (it comes with Java).' }
New-Item -ItemType Directory -Force $folder | Out-Null

Write-Host ''
Write-Host 'Choose a strong password for the key (at least 6 characters) and write it down somewhere safe.' -ForegroundColor Yellow
Write-Host 'keytool asks for it twice. Nothing shows as you type.' -ForegroundColor Yellow
Write-Host ''
& $keytool.Source -genkeypair -storetype PKCS12 -keystore $key -alias lhmis -keyalg RSA -keysize 2048 `
    -validity 10000 -dname 'CN=LHMIS, O=The LightHOUSE, C=NG'
if ($LASTEXITCODE -ne 0) {
    Remove-Item $key -ErrorAction SilentlyContinue
    throw 'The key was not created (see the message above).'
}

Write-Host ''
Write-Host "Created: $key" -ForegroundColor Green
Write-Host 'Now copy that file (and note its password) somewhere safe off this PC.' -ForegroundColor Yellow
Write-Host 'Then build a release with: .\build-release.ps1'
