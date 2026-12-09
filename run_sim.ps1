# Opens the Connect IQ simulator (if it is not running) and loads a .prg.
# Usage: .\run_sim.ps1 [app\bin\NavGarmin-demo.prg]
param([string]$Prg = "app\bin\NavGarmin-demo.prg", [string]$Device = "fr945")
$sdk = (Get-Content "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg" -Raw).Trim()
$jdk = Get-ChildItem "C:\Program Files\Eclipse Adoptium" -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
if ($jdk) { $env:PATH = "$($jdk.FullName)\bin;$env:PATH" }
if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
    Start-Process "$sdk\bin\simulator.exe"
    Start-Sleep -Seconds 5
}
& "$sdk\bin\monkeydo.bat" (Resolve-Path $Prg) $Device
