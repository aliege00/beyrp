# Build, install and watch a debug APK for Beyrp (Windows PowerShell).
#
#   .\tools\export_android.ps1
#   .\tools\export_android.ps1 -DryRun
#   .\tools\export_android.ps1 -SkipBake
#
# The script never stores a keystore password in the repo. It uses the standard
# Android debug keystore (androiddebugkey / android) and creates one when it is
# missing. Read ANDROID_EXPORT.md for the tool versions.

param(
    [switch]$DryRun,
    [switch]$SkipBake
)

$ErrorActionPreference = "Stop"
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Godot = if ($env:GODOT) { $env:GODOT } else { "godot" }
$Sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA "Android\Sdk" }
$Templates = if ($env:GODOT_TEMPLATES) { $env:GODOT_TEMPLATES } else { Join-Path $env:APPDATA "Godot\export_templates" }
$Keystore = if ($env:BEYRP_KEYSTORE) { $env:BEYRP_KEYSTORE } else { Join-Path $env:USERPROFILE ".android\debug.keystore" }
$Apk = Join-Path $ProjectDir "build\beyrp-debug.apk"

$Missing = New-Object System.Collections.Generic.List[string]
function Note($text) { Write-Host "  $text" }
function NeedFile($path, $label) {
    if (Test-Path $path) { Note "OK   $label" } else { Note "MISS $label"; $Missing.Add($label) }
}

Write-Host "Beyrp Android debug export"
Write-Host "project: $ProjectDir"
Write-Host ""

Write-Host "1. Godot"
$GodotCommand = Get-Command $Godot -ErrorAction SilentlyContinue
if ($GodotCommand) {
    $version = (& $Godot --version) 2>$null
    if ($version -like "4.7*") { Note "OK   $Godot ($version)" } else { Note "MISS Godot 4.7 ($version)"; $Missing.Add("Godot 4.7.2") }
} else {
    Note "MISS Godot binary: $Godot"
    $Missing.Add("Godot 4.7.2 binary and export templates")
}

Write-Host ""
Write-Host "2. Android SDK"
NeedFile (Join-Path $Sdk "platform-tools\adb.exe") "Android SDK platform-tools (adb)"
NeedFile (Join-Path $Sdk "build-tools\35.0.1") "Android SDK build-tools 35.0.1"
NeedFile (Join-Path $Sdk "platforms\android-35") "Android SDK platform 35"
NeedFile (Join-Path $Templates "4.7.2.stable\android_debug.apk") "Godot Android export template 4.7.2"

Write-Host ""
Write-Host "3. Java and keystore"
$Keytool = Get-Command keytool -ErrorAction SilentlyContinue
if ($Keytool) { Note "OK   keytool on PATH" } else { Note "MISS JDK 17 (keytool)"; $Missing.Add("OpenJDK 17") }
if (Test-Path $Keystore) { Note "OK   debug keystore: $Keystore" } else { Note "INFO no debug keystore yet (the script creates one)" }

if ($Missing.Count -gt 0) {
    Write-Host ""
    Write-Host "Missing:"
    foreach ($item in $Missing) { Write-Host "  - $item" }
    Write-Host ""
    Write-Host "Read ANDROID_EXPORT.md for the exact versions and install steps."
    if ($DryRun) { Write-Host "dry-run: setup is incomplete; no command was run."; exit 0 }
    exit 1
}

if ($DryRun) {
    Write-Host ""
    Write-Host "dry-run commands:"
    Write-Host "  keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore `"$Keystore`" -storepass android -dname `"CN=Android Debug,O=Android,C=US`" -validity 9999 -deststoretype pkcs12"
    Write-Host "  $Godot --headless --path `"$ProjectDir`" tools/bake_world.tscn"
    Write-Host "  $Godot --headless --path `"$ProjectDir`" --export-debug Android `"$Apk`""
    Write-Host "  adb install -r `"$Apk`""
    Write-Host "  adb logcat -v time godot:V GodotEngine:V AndroidRuntime:E *:S"
    Write-Host "dry-run: setup looks complete."
    exit 0
}

New-Item -ItemType Directory -Force -Path (Join-Path $ProjectDir "build") | Out-Null
if (-not (Test-Path $Keystore)) {
    Write-Host "4. Creating the standard Android debug keystore"
    New-Item -ItemType Directory -Force -Path (Split-Path $Keystore) | Out-Null
    keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android -keystore $Keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12
}

if (-not $SkipBake) {
    Write-Host "5. Baking the world (needed by the baked loader)"
    & $Godot --headless --path $ProjectDir tools/bake_world.tscn
}

Write-Host "6. Exporting the debug APK"
& $Godot --headless --path $ProjectDir --export-debug "Android" $Apk
if (-not (Test-Path $Apk)) { Write-Error "export failed: no APK at $Apk"; exit 1 }

Write-Host "7. Installing on the first connected device"
adb install -r $Apk
Write-Host ""
Write-Host "8. Watching the Godot log (Ctrl+C to stop)"
Write-Host "   adb pull /data/data/com.beyrp.game/files/screenshots"
Write-Host "   adb pull /data/data/com.beyrp.game/files/logs"
adb logcat -v time godot:V GodotEngine:V AndroidRuntime:E "*:S"
