# Steward Price Agent updater (Windows). Runs hourly as a scheduled task, as the signed-in user.
# Keeps the unpacked extension in -Target current from https://davidbencohen-hue.github.io/steward/price-agent.zip.
# The extension notices the newer version on disk within a minute and restarts itself.
#
# Safety: an update is installed only if it is still "Steward Price Agent", has a higher version, and asks for
# no permission or website beyond the lists below. Anything else is refused and logged. The copy it replaces
# is kept next to it as "<folder>.previous".
param([Parameter(Mandatory = $true)][string]$Target)
$ErrorActionPreference = 'Stop'
$source = 'https://davidbencohen-hue.github.io/steward/price-agent.zip'
$allowedPermissions = @('storage', 'alarms', 'scripting', 'offscreen', 'tabs')
$allowedSites = @('https://ntfy.sh/*', 'https://www.heb.com/*', 'https://www.target.com/*', 'https://www.walmart.com/*', 'https://www.amazon.com/*', 'https://www.costco.com/*')
$home_ = Join-Path $env:LOCALAPPDATA 'StewardPriceAgent'
$logFile = Join-Path $home_ 'update.log'
New-Item -ItemType Directory -Force $home_ | Out-Null
function Log($text) { Add-Content $logFile ('{0:yyyy-MM-dd HH:mm} {1}' -f (Get-Date), $text) }

$work = Join-Path $env:TEMP ('steward-agent-' + [guid]::NewGuid())
try {
    New-Item -ItemType Directory $work | Out-Null
    $zip = Join-Path $work 'agent.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest $source -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath (Join-Path $work 'x') -Force
    $new = Join-Path $work 'x\chrome-extension'
    $next = Get-Content (Join-Path $new 'manifest.json') -Raw | ConvertFrom-Json
    $now = Get-Content (Join-Path $Target 'manifest.json') -Raw | ConvertFrom-Json

    if ($next.name -ne 'Steward Price Agent') { throw "refused: the download is not Steward Price Agent ($($next.name))" }
    if ([version]$next.version -le [version]$now.version) { return }
    foreach ($p in @($next.permissions) + @($next.optional_permissions)) {
        if ($p -and $allowedPermissions -notcontains $p) { throw "refused $($next.version): asks for a new permission, $p" }
    }
    foreach ($h in @($next.host_permissions) + @($next.optional_host_permissions)) {
        if ($h -and $allowedSites -notcontains $h) { throw "refused $($next.version): asks for a new website, $h" }
    }
    if ($next.content_scripts -or $next.externally_connectable) { throw "refused $($next.version): adds page scripts or outside connections" }

    $backup = $Target.TrimEnd('\') + '.previous'
    if (Test-Path $backup) { Remove-Item $backup -Recurse -Force }
    Copy-Item $Target $backup -Recurse
    Copy-Item (Join-Path $new '*') $Target -Recurse -Force
    Log "updated $($now.version) -> $($next.version)"
}
catch { Log "$_" }
finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
