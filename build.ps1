# Builds NavGarmin for the Forerunner 945.
#   .\build.ps1          -> app\bin\NavGarmin.prg       (install this on the watch)
#   .\build.ps1 -Demo    -> app\bin\NavGarmin-demo.prg  (starts with a simulated boat)
#   add -Run to open it in the Connect IQ simulator
param([switch]$Demo, [switch]$Run, [string]$Device = "fr945")

$root = $PSScriptRoot
$sdk = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg" -Raw).Trim()
$jdk = Get-ChildItem "C:\Program Files\Eclipse Adoptium" -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
if ($jdk) { $env:PATH = "$($jdk.FullName)\bin;$env:PATH" }
$key = Join-Path $root "keys\developer_key.der"
if (-not (Test-Path $key)) { Write-Error "Missing $key (see README, 'Build from source')"; exit 1 }

if ($Demo) { $jungle = "demo.jungle"; $out = "NavGarmin-demo.prg" }
else { $jungle = "monkey.jungle"; $out = "NavGarmin.prg" }

New-Item -ItemType Directory -Force "$root\app\bin" | Out-Null
Push-Location "$root\app"
# "jsonData ... is large (> 8kb)" warnings are expected for the chart tiles: hidden
cmd /c "java -Xms1g -Dfile.encoding=UTF-8 -jar `"$sdk\bin\monkeybrains.jar`" -f $jungle -d $Device -y `"$key`" -o bin\$out 2>&1" |
    Where-Object { $_ -notmatch "is large \(> 8kb\)" }
$code = $LASTEXITCODE
Pop-Location
if ($code -ne 0) { Write-Error "Build failed"; exit $code }
Write-Host "OK: app\bin\$out"

if ($Run) { & "$root\run_sim.ps1" "app\bin\$out" $Device }
