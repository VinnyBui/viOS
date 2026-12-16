# One-time setup: creates the release keystore + android/key.properties and
# uploads the signing secrets to GitHub. Run from the repo root:
#   powershell -ExecutionPolicy Bypass -File scripts\setup-release-signing.ps1
$ErrorActionPreference = 'Stop'

$jks   = 'android\app\upload-keystore.jks'
$props = 'android\key.properties'
$b64   = 'android\app\upload-keystore.base64.txt'

if ((Test-Path $jks) -or (Test-Path $props)) {
    throw "$jks or $props already exists. Refusing to overwrite; delete them yourself if you really want a new key."
}

# Find keytool: PATH, Android Studio's bundled JBR, then JAVA_HOME.
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool) {
    $candidates = @("$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe")
    if ($env:JAVA_HOME) { $candidates += "$env:JAVA_HOME\bin\keytool.exe" }
    $keytool = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $keytool) { throw 'keytool not found. Install Android Studio or a JDK, or set JAVA_HOME.' }

# Random 32-char alphanumeric password, used for both store and key.
$chars = [char[]]'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
# Works on Windows PowerShell 5.1 too (no RandomNumberGenerator.GetInt32 there).
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 32
$rng.GetBytes($bytes)
$password = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
$alias = 'upload'

& $keytool -genkeypair -v -storetype PKCS12 -keystore $jks -alias $alias `
    -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=viOS' `
    -storepass $password -keypass $password | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'keytool failed.' }

# storeFile is relative to android/app.
@(
    "storePassword=$password"
    "keyPassword=$password"
    "keyAlias=$alias"
    'storeFile=upload-keystore.jks'
) | Set-Content -Path $props -Encoding ascii

$keystoreB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $jks)))

$gh = Get-Command gh -ErrorAction SilentlyContinue
$ghReady = $false
if ($gh) { & gh auth status *> $null; $ghReady = ($LASTEXITCODE -eq 0) }

if ($ghReady) {
    # --body, not a pipe: PowerShell adds a trailing newline to piped text,
    # which would end up inside the password secret.
    & gh secret set ANDROID_KEYSTORE_BASE64 --body $keystoreB64
    & gh secret set ANDROID_KEYSTORE_PASSWORD --body $password
    & gh secret set ANDROID_KEY_ALIAS --body $alias
    & gh secret set ANDROID_KEY_PASSWORD --body $password
    if (Test-Path 'env\dev.json') {
        # Piped: Windows PowerShell mangles the JSON's quotes in --body. A trailing newline is harmless here.
        Get-Content 'env\dev.json' -Raw | & gh secret set ENV_DEV_JSON
    } else {
        Write-Warning 'env\dev.json not found: ENV_DEV_JSON was NOT set. Add it as a GitHub secret yourself.'
    }
    Write-Host 'GitHub secrets set.'
} else {
    Set-Content -Path $b64 -Value $keystoreB64 -Encoding ascii
    Write-Host 'gh CLI missing or not signed in. Add these secrets in GitHub (Settings > Secrets and variables > Actions):'
    Write-Host "  ANDROID_KEYSTORE_BASE64   = contents of $b64"
    Write-Host '  ANDROID_KEYSTORE_PASSWORD = storePassword in android\key.properties'
    Write-Host '  ANDROID_KEY_PASSWORD      = keyPassword in android\key.properties (same value)'
    Write-Host "  ANDROID_KEY_ALIAS         = $alias"
    Write-Host '  ENV_DEV_JSON              = contents of env\dev.json'
}

Write-Host ''
Write-Host '!!! BACK UP NOW !!!' -ForegroundColor Red
Write-Host "Copy $jks and $props to a password manager or cloud drive." -ForegroundColor Red
Write-Host 'If you lose them, every phone must uninstall viOS before it can update.' -ForegroundColor Red
