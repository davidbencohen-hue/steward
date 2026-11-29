# Sets up the Steward Price Agent updater: finds where Chrome loads the unpacked extension from, saves
# update.ps1 locally (fixed copy; it is not re-downloaded), and registers an hourly task as this user.
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:LOCALAPPDATA 'StewardPriceAgent'
New-Item -ItemType Directory -Force $dir | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-WebRequest 'https://davidbencohen-hue.github.io/steward/updater/update.ps1' -OutFile (Join-Path $dir 'update.ps1') -UseBasicParsing

# Chrome records unpacked extensions' folders in each profile's Preferences / Secure Preferences.
$found = @()
Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data') -Directory | ForEach-Object {
    foreach ($f in 'Preferences', 'Secure Preferences') {
        $file = Join-Path $_.FullName $f
        if (-not (Test-Path $file)) { continue }
        $json = Get-Content $file -Raw | ConvertFrom-Json
        if (-not $json.extensions.settings) { continue }
        foreach ($e in $json.extensions.settings.PSObject.Properties) {
            $p = $e.Value.path
            if ($p -and [IO.Path]::IsPathRooted($p) -and (Test-Path (Join-Path $p 'manifest.json'))) {
                $m = Get-Content (Join-Path $p 'manifest.json') -Raw | ConvertFrom-Json
                if ($m.name -eq 'Steward Price Agent') { $found += $p }
            }
        }
    }
}
$found = $found | Select-Object -Unique
if (-not $found) { Write-Output 'NOT FOUND: no unpacked Steward Price Agent in Chrome'; return }
Write-Output ('Extension folder(s): ' + ($found -join '; '))

$i = 0
foreach ($target in $found) {
    $name = if ($i -eq 0) { 'Steward Price Agent updater' } else { "Steward Price Agent updater $i" }
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ("-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"{0}`" -Target `"{1}`"" -f (Join-Path $dir 'update.ps1'), $target)
    $hourly = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Hours 1)
    $logon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    $about = 'Keeps the Steward Price Agent Chrome extension up to date from davidbencohen-hue.github.io/steward.'
    try { Register-ScheduledTask -TaskName $name -Action $action -Trigger $hourly, $logon -Settings $settings -Description $about -Force | Out-Null }
    catch { Register-ScheduledTask -TaskName $name -Action $action -Trigger $hourly -Settings $settings -Description $about -Force | Out-Null }
    Start-ScheduledTask -TaskName $name
    $i++
}
Start-Sleep 20
Write-Output 'Task registered. Log:'
Get-Content (Join-Path $dir 'update.log') -ErrorAction SilentlyContinue | Select-Object -Last 3
