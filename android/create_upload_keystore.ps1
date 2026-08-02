# Creates android/upload-keystore.jks + android/key.properties for Play Store upload signing.
# Run from repo root or from android/:
#   powershell -ExecutionPolicy Bypass -File android/create_upload_keystore.ps1
#
# Back up the .jks and passwords offline. Never commit them.

$ErrorActionPreference = "Stop"
$androidDir = $PSScriptRoot
$keystore = Join-Path $androidDir "upload-keystore.jks"
$propsFile = Join-Path $androidDir "key.properties"

if (Test-Path $keystore) {
    Write-Host "Already exists: $keystore"
    Write-Host "Delete it first if you intentionally want a new keystore."
    exit 1
}

$storePass = Read-Host "Enter store password (min 6 chars)" -AsSecureString
$keyPass = Read-Host "Enter key password (same as store is fine)" -AsSecureString
$storePassPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($storePass)
)
$keyPassPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($keyPass)
)

if ($storePassPlain.Length -lt 6 -or $keyPassPlain.Length -lt 6) {
    Write-Error "Passwords must be at least 6 characters."
}

Write-Host "Generating upload-keystore.jks (alias: upload)..."
& keytool -genkeypair -v `
    -keystore $keystore `
    -storetype JKS `
    -keyalg RSA `
    -keysize 2048 `
    -validity 10000 `
    -alias upload `
    -storepass $storePassPlain `
    -keypass $keyPassPlain `
    -dname "CN=Sammy Jewellers, OU=Mobile, O=Sammy Jewellers, L=Madurai, ST=Tamil Nadu, C=IN"

@"
storePassword=$storePassPlain
keyPassword=$keyPassPlain
keyAlias=upload
storeFile=upload-keystore.jks
"@ | Set-Content -Path $propsFile -Encoding ASCII

Write-Host ""
Write-Host "Created:"
Write-Host "  $keystore"
Write-Host "  $propsFile"
Write-Host ""
Write-Host "Next:"
Write-Host "  flutter build appbundle --release"
Write-Host "Output: build/app/outputs/bundle/release/app-release.aab"
Write-Host ""
Write-Host "IMPORTANT: Back up upload-keystore.jks and your passwords offline."
Write-Host "Losing them prevents updating the same app on Play Store."
