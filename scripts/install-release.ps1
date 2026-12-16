# Build a release APK (signed with android/key.properties if present, else the debug key) and install it on the connected phone.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)

flutter build apk --release --dart-define-from-file=env/dev.json
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

adb -d install -r build/app/outputs/flutter-apk/app-release.apk
exit $LASTEXITCODE
