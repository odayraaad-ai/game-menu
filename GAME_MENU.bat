@echo off
setlocal EnableExtensions DisableDelayedExpansion
title GAME MENU
set "GM_SELF=%~f0"
set "GM_MODE=%~1"
set "GM_SID=%~2"
set "GM_RUN=%~3"
if not defined GM_MODE (
  echo.
  echo    GAME MENU ...
)
powershell -NoProfile -Command "$t=[IO.File]::ReadAllText($env:GM_SELF,[Text.Encoding]::UTF8); $p=$t.Split([string[]]@(('#=='+'PS==#'),('#=='+'CS==#')),[StringSplitOptions]::None); $GmCode=$p[2]; . ([ScriptBlock]::Create($p[1]))"
exit /b
#==PS==#
# GAME MENU - opens Roblox, Rocket League, Fortnite and ROB RUN from one window, clears
# the way for them first, and holds two PC tweaks.
#
# Opened normally it shows the window (the part after the last marker).
# The window starts this file again as administrator with one of these words:
#   on      : the PC tweak  = PC_Turbo + PC_MAX + the pause task
#   off     : puts the PC tweak back
#   new-on  : the new tweak = everything above that is not on yet, plus the weak-PC settings
#   new-off : puts back exactly what new-on changed
#   low-, mid-, top-, lap-, wlp-, ram-, cpu- with on or off : the tweak for one kind of PC (very weak, middle, strong, laptop, weak laptop, little memory, weak processor); one of them at a time
#   aim     : the aim dot, in its own small process (the part after the AIM marker)
#   hud     : the numbers over the game and the keys, the same way; fps = counts pictures a second from Windows' own event list, as administrator, and changes nothing
# Every old setting is saved before it is changed. It never touches ROB RUN's
# files; for the other games it sets their own settings file, only on a press, with a way back. It deletes nothing personal, downloads nothing, and leaves Windows security,
# Windows Update and OneDrive on.

$ErrorActionPreference = 'Stop'
$State   = @{ Sid = $env:GM_SID; Out = ''; Code = 0; Failed = 0; Restart = 0; Gpu = ''; Backup = ''; Log = ''; Stopped = 0 }   # shared by every function below

$Plan    = '7c0de5a1-3b2f-4d6e-9a41-5e0f2c8b7d19'
$High    = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$Ultimate= 'e9a42b02-d5df-448d-aa00-03f14749eb61'
$GuidRx  = '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'
$CV      = 'Software\Microsoft\Windows\CurrentVersion'
$CDM     = "$CV\ContentDeliveryManager"
$Smi     = Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'
$GpuTask = 'PC_MAX GPU power'
$PauseTask = 'GAME_MENU pause'
$NetClass = 'SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
$NetPorts = 'SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'

# ---------------------------------------------------------------- settings
# Hive U = this user, M = whole PC.
$TurboSettings = @(
  # windows and menus open instantly
  @('U', 'Control Panel\Desktop',               'UserPreferencesMask',  'Binary', 'MASK'),
  @('U', 'Control Panel\Desktop',               'MenuShowDelay',        'String', '10'),
  @('U', 'Control Panel\Desktop\WindowMetrics', 'MinAnimate',           'String', '0'),
  @('U', "$CV\Explorer\VisualEffects",          'VisualFXSetting',      'DWord',  3),
  @('U', "$CV\Explorer\Advanced",               'TaskbarAnimations',    'DWord',  0),
  @('U', "$CV\Explorer\Advanced",               'ListviewAlphaSelect',  'DWord',  0),
  @('U', "$CV\Themes\Personalize",              'EnableTransparency',   'DWord',  0),
  @('U', 'Software\Microsoft\Windows\DWM',      'EnableAeroPeek',       'DWord',  0),
  # games
  @('U', 'System\GameConfigStore',              'GameDVR_Enabled',      'DWord',  0),
  @('U', "$CV\GameDVR",                         'AppCaptureEnabled',    'DWord',  0),
  @('U', 'Software\Microsoft\GameBar',          'AutoGameModeEnabled',  'DWord',  1),
  @('M', 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile',
                                                'SystemResponsiveness', 'DWord',  10),
  # nothing runs behind the game
  @('U', "$CV\BackgroundAccessApplications",    'GlobalUserDisabled',   'DWord',  1),
  @('U', "$CV\Search",                          'BackgroundAppGlobalToggle', 'DWord', 0),
  # no surprise apps, tips or ads
  @('U', $CDM, 'SilentInstalledAppsEnabled',      'DWord', 0),
  @('U', $CDM, 'PreInstalledAppsEnabled',         'DWord', 0),
  @('U', $CDM, 'OemPreInstalledAppsEnabled',      'DWord', 0),
  @('U', $CDM, 'SystemPaneSuggestionsEnabled',    'DWord', 0),
  @('U', $CDM, 'SoftLandingEnabled',              'DWord', 0),
  @('U', $CDM, 'SubscribedContent-338388Enabled', 'DWord', 0),
  @('U', $CDM, 'SubscribedContent-338389Enabled', 'DWord', 0),
  @('U', "$CV\UserProfileEngagement", 'ScoobeSystemSettingEnabled', 'DWord', 0),
  # Windows stops sharing updates with other PCs over your internet
  @('M', 'SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization', 'DODownloadMode', 'DWord', 0)
)

$TurboTasks = @(
  '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
  '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
  '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
  '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip'
)

# subgroup, setting, value - written only into the tweak's own power plan
$Power = @(
  @('54533251-82be-4824-96c1-47b60b740d00', '893dee8e-2bef-41e0-89c6-b55d0929964c', 100), # CPU minimum speed
  @('54533251-82be-4824-96c1-47b60b740d00', 'bc5038f7-23e0-4960-96da-33abaf5935ec', 100), # CPU maximum speed
  @('54533251-82be-4824-96c1-47b60b740d00', '0cc5b647-c1df-4637-891a-dec35c318583', 100), # all cores awake
  @('501a4d13-42af-4429-9fd1-a8218c268e20', 'ee12f906-d277-404b-b6da-e5fa1a576df5', 0),   # graphics slot power saving off
  @('2a737441-1930-4402-8d77-b2bebba308a3', '48e6b7a6-50f5-4782-a5d4-53bb8f07e226', 0),   # USB power saving off
  @('19cbb8fa-5279-450e-9fac-8a3d5fedd0c1', '12bbebe6-58d6-4636-95bb-3217ef867c1a', 0),   # Wi-Fi power saving off
  @('0012ee47-9041-4b5d-9b77-535fba8b1442', '6738e2c4-e8a5-4a42-b16a-e040e769756e', 0)    # disks never sleep
)

$MaxSettings = @(
  # keys answer as fast as Windows allows
  @('U', 'Control Panel\Keyboard',   'KeyboardDelay',      'String', '0'),
  @('U', 'Control Panel\Keyboard',   'KeyboardSpeed',      'String', '31'),
  # the desktop is ready without the built-in wait
  @('U', "$CV\Explorer\Serialize",   'StartupDelayInMSec', 'DWord',  0),
  # the search box looks on this PC only, not on the web
  @('U', "$CV\Search",               'BingSearchEnabled',  'DWord',  0),
  @('U', "$CV\Search",               'CortanaConsent',     'DWord',  0),
  @('U', 'Software\Policies\Microsoft\Windows\Explorer', 'DisableSearchBoxSuggestions', 'DWord', 1)
)
# Added below for each real Wi-Fi or cable adapter:
#   PnPCapabilities 24  = Windows may not switch the adapter off to save power
#   TcpAckFrequency 1   = network replies are confirmed at once, not held back
$NetAllowed = @(
  '^M\|SYSTEM\\CurrentControlSet\\Control\\Class\\\{4d36e972-e325-11ce-bfc1-08002be10318\}\\\d{4}\|PnPCapabilities$',
  '^M\|SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters\\Interfaces\\\{[0-9A-Fa-f-]{36}\}\|TcpAckFrequency$'
)

$MaxTasks = @(
  '\Microsoft\Windows\Application Experience\StartupAppTask',
  '\Microsoft\Windows\Application Experience\PcaPatchDbTask',
  '\Microsoft\Windows\Application Experience\MareBackup',
  '\Microsoft\Windows\Autochk\Proxy',
  '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector',
  '\Microsoft\Windows\Feedback\Siuf\DmClient',
  '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload',
  '\Microsoft\Windows\Maintenance\WinSAT',
  '\Microsoft\Windows\Maps\MapsToastTask',
  '\Microsoft\Windows\Maps\MapsUpdateTask',
  '\Microsoft\Windows\Power Efficiency Diagnostics\AnalyzeSystem',
  '\Microsoft\Windows\Windows Error Reporting\QueueReporting'
)

# ---- the new tweak
$NewSettings = @(
  # the news and widgets panels keep a hidden browser open
  @('M', 'SOFTWARE\Policies\Microsoft\Windows\Windows Feeds', 'EnableFeeds', 'DWord', 0),
  @('M', 'SOFTWARE\Policies\Microsoft\Dsh', 'AllowNewsAndInterests', 'DWord', 0)
)
# Added below when this PC needs them:
#   programs and Windows apps in these two lists no longer start by themselves
#     (the same switch as Task Manager > Startup; they still open when wanted)
#   ROB RUN uses the strong graphics card on a PC that has two
#   a laptop on its charger runs at best performance
#   Windows manages its own overflow memory again, if some other tweak had cut it down
$HeavyRx  = '^(?!.*Updat)(Discord|Steam|EpicGamesLauncher|Spotify|Teams|Skype|Zoom|Viber|Overwolf|Medal|RiotClient|EADM|EALauncher|GalaxyClient|Battle\.net|uTorrent|ut|BitTorrent|qBittorrent|iTunesHelper|com\.squirrel\.[\w.]+|(MicrosoftEdgeAutoLaunch|GoogleChromeAutoLaunch|RobloxPlayer|Opera|Brave|CCleaner|Ubisoft)[\w .-]*)$'
$AppRx    = '^(MSTeams|MicrosoftTeams|Microsoft\.YourPhone|Microsoft\.SkypeApp|Microsoft\.549981C3F5F10|Microsoft\.GamingApp|Microsoft\.Copilot|Microsoft\.OutlookForWindows|Microsoft\.MicrosoftOfficeHub|SpotifyAB\.SpotifyMusic)_[a-z0-9]{13}$'
$Approved = "$CV\Explorer\StartupApproved"
$AppTasks = 'Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
$MemKey   = 'SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
$GpuKey   = 'Software\Microsoft\DirectX\UserGpuPreferences'
$SchemeKey= 'SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes'

# ---- one tweak for each kind of PC, on top of the packs that suit it
$LowSettings = @(
  @('U', 'Control Panel\Desktop', 'DragFullWindows', 'String', '0'),
  @('U', "$CV\Explorer\Advanced", 'ListviewShadow', 'DWord', 0)
)
# browsers stop staying open in memory after their window is closed
$RamSettings = @(
  @('M', 'SOFTWARE\Policies\Microsoft\Edge', 'StartupBoostEnabled', 'DWord', 0),
  @('M', 'SOFTWARE\Policies\Microsoft\Edge', 'BackgroundModeEnabled', 'DWord', 0),
  @('M', 'SOFTWARE\Policies\Google\Chrome', 'BackgroundModeEnabled', 'DWord', 0)
)
$TopSettings = @(
  # the graphics card plans its own work (Windows 10 2004 and later), and sound or video playing beside the game does not slow the internet
  @('M', 'SYSTEM\CurrentControlSet\Control\GraphicsDrivers', 'HwSchMode', 'DWord', 2),
  @('M', 'SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile', 'NetworkThrottlingIndex', 'DWord', -1)
)
# a laptop, only while it is on its charger: subgroup, setting, value
$LapPower = @(
  @('54533251-82be-4824-96c1-47b60b740d00', 'bc5038f7-23e0-4960-96da-33abaf5935ec', 100), # CPU maximum speed
  @('54533251-82be-4824-96c1-47b60b740d00', '94d3a615-a899-4ac5-ae2b-e4d8f634367f', 1),   # the fan speeds up before the CPU slows down
  @('501a4d13-42af-4429-9fd1-a8218c268e20', 'ee12f906-d277-404b-b6da-e5fa1a576df5', 0),   # graphics slot power saving off
  @('2a737441-1930-4402-8d77-b2bebba308a3', '48e6b7a6-50f5-4782-a5d4-53bb8f07e226', 0),   # USB power saving off
  @('19cbb8fa-5279-450e-9fac-8a3d5fedd0c1', '12bbebe6-58d6-4636-95bb-3217ef867c1a', 0)    # Wi-Fi power saving off
)
$Base = @('PC_Turbo', 'PC_MAX', 'GAME_MENU')
$Kinds = @{
  new = @{ Pack = 'NEW_TWEAK'; With = $Base }
  low = @{ Pack = 'KIND_LOW';  With = $Base + 'NEW_TWEAK' }
  mid = @{ Pack = 'KIND_MID';  With = $Base }
  top = @{ Pack = 'KIND_TOP';  With = $Base }
  lap = @{ Pack = 'KIND_LAP';  With = $Base + 'NEW_TWEAK' }
  wlp = @{ Pack = 'KIND_WLP';  With = $Base + 'NEW_TWEAK' }
  ram = @{ Pack = 'KIND_RAM';  With = $Base + 'NEW_TWEAK' }
  cpu = @{ Pack = 'KIND_CPU';  With = $Base + 'NEW_TWEAK' }
}

$Packs = @(
  @{ Name = 'PC_Turbo';  Settings = $TurboSettings; Services = @('DiagTrack', 'MapsBroker'); Tasks = $TurboTasks; Plan = $true },
  @{ Name = 'PC_MAX';    Settings = $MaxSettings;   Services = @('PcaSvc', 'TrkWks');        Tasks = $MaxTasks;   Net = $true; Gpu = $true },
  @{ Name = 'GAME_MENU'; Settings = @();            Services = @();                          Tasks = @();         Pause = $true },
  @{ Name = 'NEW_TWEAK'; Settings = $NewSettings;   Services = @();                          Tasks = @();         New = $true },
  @{ Name = 'KIND_LOW';  Settings = $LowSettings;   Services = @();                          Tasks = @() },
  @{ Name = 'KIND_MID';  Settings = @();            Services = @();                          Tasks = @();         New = $true; Only = $Approved, $AppTasks, $GpuKey },
  @{ Name = 'KIND_TOP';  Settings = $TopSettings;   Services = @();                          Tasks = @();         New = $true; Only = @($GpuKey) },
  @{ Name = 'KIND_LAP';  Settings = @();            Services = @();                          Tasks = @();         Lap = $true },
  @{ Name = 'KIND_WLP';  Settings = $LowSettings + $RamSettings; Services = @();             Tasks = @();         Lap = $true },
  @{ Name = 'KIND_RAM';  Settings = $RamSettings;   Services = @('SysMain');                 Tasks = @() },
  @{ Name = 'KIND_CPU';  Settings = $LowSettings;   Services = @('WSearch', 'SysMain');      Tasks = @() }
)

# ---------------------------------------------------------------- helpers
# Runs a Windows command; its text goes to $State.Out and its result to $State.Code.
function Invoke-Tool([string]$Exe, [string[]]$Arguments) {
  $ErrorActionPreference = 'Continue'
  $State.Out  = (& $Exe $Arguments 2>&1 | ForEach-Object { "$_" }) -join "`n"
  $State.Code = $LASTEXITCODE
}

function Write-Log([string]$Text) {
  [IO.File]::AppendAllText($State.Log, ('{0:yyyy-MM-dd HH:mm:ss}  {1}{2}' -f (Get-Date), $Text, "`r`n"))
}

# One failed step is noted and skipped; it never stops the rest.
function Step([string]$What, [scriptblock]$Do) {
  try { & $Do; Write-Log "ok    $What" }
  catch { $State.Failed++; Write-Log "FAIL  $What : $($_.Exception.Message)" }
}

function Open-Hive([string]$Hive) {
  $root = if ($Hive -eq 'U') { 'Users' } else { 'LocalMachine' }
  [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]$root, [Microsoft.Win32.RegistryView]::Registry64)
}
function Get-FullPath([string]$Hive, [string]$Path) { if ($Hive -eq 'U') { "$($State.Sid)\$Path" } else { $Path } }

# Returns: key existed (1/0), kind ('None' when the value is absent), value
function Read-Reg([string]$Hive, [string]$Path, [string]$Name) {
  $key = (Open-Hive $Hive).OpenSubKey((Get-FullPath $Hive $Path))
  if ($null -eq $key) { return @{ Key = 0; Kind = 'None'; Value = $null } }
  try {
    if ($key.GetValueNames() -notcontains $Name) { return @{ Key = 1; Kind = 'None'; Value = $null } }
    return @{ Key = 1; Kind = [string]$key.GetValueKind($Name)
              Value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
  } finally { $key.Close() }
}
function Write-Reg([string]$Hive, [string]$Path, [string]$Name, [string]$Kind, $Value) {
  $key = (Open-Hive $Hive).CreateSubKey((Get-FullPath $Hive $Path))
  try { $key.SetValue($Name, $Value, [Microsoft.Win32.RegistryValueKind]$Kind) } finally { $key.Close() }
}
function Remove-Reg([string]$Hive, [string]$Path, [string]$Name, [bool]$KeyWasThere) {
  $base = Open-Hive $Hive
  $full = Get-FullPath $Hive $Path
  $key = $base.OpenSubKey($full, $true)
  if ($null -eq $key) { return }
  $key.DeleteValue($Name, $false)
  $empty = ($key.ValueCount -eq 0) -and ($key.SubKeyCount -eq 0)
  $key.Close()
  if ($empty -and -not $KeyWasThere) { $base.DeleteSubKey($full, $false) }
}

function ConvertTo-Text([string]$Kind, $Value) {
  switch ($Kind) {
    'None'   { '' }
    'DWord'  { [string]$Value }
    'QWord'  { [string]$Value }
    'Binary' { [Convert]::ToBase64String([byte[]]$Value) }
    'MultiString' { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((@($Value) -join "`n"))) }
    default  { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$Value)) }
  }
}
function ConvertFrom-Text([string]$Kind, [string]$Text) {
  switch ($Kind) {
    'DWord'  { [int]$Text }
    'QWord'  { [long]$Text }
    'Binary' { , [Convert]::FromBase64String($Text) }
    'MultiString' { , [string[]]@([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Text)).Split("`n") | Where-Object { $_ }) }
    default  { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Text)) }
  }
}

# Turns off only the animation and shadow bits, keeps everything else the user has.
function Get-FastMask {
  $now = Read-Reg 'U' 'Control Panel\Desktop' 'UserPreferencesMask'
  $b = [byte[]](0x9E, 0x3E, 0x07, 0x80, 0x12, 0x00, 0x00, 0x00)
  if ($now.Kind -eq 'Binary' -and $now.Value.Length -ge 8) { $b = [byte[]]$now.Value.Clone() }
  $b[0] = $b[0] -band 0xF1
  $b[1] = $b[1] -band 0xD3
  $b[2] = $b[2] -band 0xFB
  $b[4] = $b[4] -band 0xFD
  , $b
}

function Get-ActivePlan {
  Invoke-Tool 'powercfg.exe' @('/getactivescheme')
  [regex]::Match($State.Out, $GuidRx).Value
}
function Test-Plan([string]$Guid) {
  Invoke-Tool 'powercfg.exe' @('/query', $Guid)
  $State.Code -eq 0
}
# What a plan does on the charger, or nothing when this PC does not have that setting.
function Get-OnCharger([string]$Scheme, $p) {
  Invoke-Tool 'powercfg.exe' @('/qh', $Scheme, $p[0], $p[1])
  $n = [regex]::Matches($State.Out, '(?m)0x([0-9a-fA-F]{8})\s*$')
  if ($State.Code -eq 0 -and $n.Count -ge 2) { [Convert]::ToInt64($n[$n.Count - 2].Groups[1].Value, 16) }
}
function Test-TaskOn([string]$Name) {   # $null when the task does not exist
  Invoke-Tool 'schtasks.exe' @('/Query', '/TN', $Name, '/XML')
  if ($State.Code -ne 0) { return $null }
  $State.Out -notmatch '(?s)<Settings>.*<Enabled>\s*false\s*</Enabled>.*</Settings>'
}

function Get-KeyNames([string]$Hive, [string]$Path) {
  $key = (Open-Hive $Hive).OpenSubKey((Get-FullPath $Hive $Path))
  if ($null -eq $key) { return @() }
  try { @($key.GetSubKeyNames()) } finally { $key.Close() }
}
function Get-NetSettings {
  foreach ($k in (Get-KeyNames 'M' $NetClass)) {
    if ($k -notmatch '^\d{4}$') { continue }
    $path = "$NetClass\$k"
    if ((Read-Reg 'M' $path 'ComponentId').Value -notmatch '^(pci|usb)\\') { continue }   # real adapters only
    , @('M', $path, 'PnPCapabilities', 'DWord', 24)
    $id = [string](Read-Reg 'M' $path 'NetCfgInstanceId').Value
    if ($id -match '^\{[0-9A-Fa-f-]{36}\}$' -and (Read-Reg 'M' "$NetPorts\$id" 'TcpAckFrequency').Key) {
      , @('M', "$NetPorts\$id", 'TcpAckFrequency', 'DWord', 1)
    }
  }
}

function Get-ValueNames([string]$Hive, [string]$Path) {
  $key = (Open-Hive $Hive).OpenSubKey((Get-FullPath $Hive $Path))
  if ($null -eq $key) { return @() }
  try { @($key.GetValueNames()) } finally { $key.Close() }
}

# Where Steam put ROB RUN, or nothing.
function Get-GameExe {
  $steam = [string](Read-Reg 'U' 'Software\Valve\Steam' 'SteamPath').Value
  if (-not $steam) { return }
  $steam = $steam.Replace('/', '\')
  $libs = @($steam)
  $list = Join-Path $steam 'steamapps\libraryfolders.vdf'
  if ([IO.File]::Exists($list)) {
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($list), '"path"\s+"([^"]+)"')) { $libs += $m.Groups[1].Value.Replace('\\', '\') }
  }
  foreach ($lib in $libs) {
    $card = Join-Path $lib 'steamapps\appmanifest_4262460.acf'
    if (-not [IO.File]::Exists($card)) { continue }
    $m = [regex]::Match([IO.File]::ReadAllText($card), '"installdir"\s+"([^"]+)"')
    $exe = Join-Path $lib "steamapps\common\$($m.Groups[1].Value)\ROB RUN.exe"
    if ($m.Success -and [IO.File]::Exists($exe)) { return $exe }
  }
}

function Get-NewSettings {
  $off = [byte[]](@(3, 0, 0, 0) + [BitConverter]::GetBytes([DateTime]::Now.ToFileTime()))
  foreach ($place in @(@('U', "$CV\Run", 'Run'), @('M', "$CV\Run", 'Run'), @('M', 'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'Run32'))) {
    foreach ($name in (Get-ValueNames $place[0] $place[1])) {
      if ($name -notmatch $HeavyRx) { continue }
      $now = Read-Reg $place[0] "$Approved\$($place[2])" $name
      if ($now.Kind -eq 'Binary' -and ($now.Value[0] -band 1)) { continue }   # already off
      , @($place[0], "$Approved\$($place[2])", $name, 'Binary', $off)
    }
  }
  foreach ($app in (Get-KeyNames 'U' $AppTasks)) {
    if ($app -notmatch $AppRx) { continue }
    foreach ($task in (Get-KeyNames 'U' "$AppTasks\$app")) {
      $now = Read-Reg 'U' "$AppTasks\$app\$task" 'State'
      if ($now.Kind -eq 'DWord' -and $now.Value -eq 2) { , @('U', "$AppTasks\$app\$task", 'State', 'DWord', 1) }   # 2 = on, 1 = turned off by the user
    }
  }
  $exe = Get-GameExe
  if ($exe) {
    $pref = [string](Read-Reg 'U' $GpuKey $exe).Value
    $pref = if ($pref -match 'GpuPreference=\d+') { $pref -replace 'GpuPreference=\d+', 'GpuPreference=2' } else { $pref + 'GpuPreference=2;' }
    , @('U', $GpuKey, $exe, 'String', $pref)
  }
  if (Test-Laptop) { , @('M', $SchemeKey, 'ActiveOverlayAcPowerScheme', 'String', 'ded574b5-45a0-4f42-8737-46345c09c238') }
  $page = Read-Reg 'M' $MemKey 'PagingFiles'
  if ($page.Kind -eq 'MultiString') {
    $mb = 0; $auto = $false
    foreach ($p in @($page.Value | Where-Object { $_ })) {
      if ($p -match '^[^?].*\s\d+\s+(\d+)\s*$' -and [int]$Matches[1] -gt 0) { $mb += [int]$Matches[1] } else { $auto = $true }
    }
    if (-not $auto -and $mb -lt 8192) { , @('M', $MemKey, 'PagingFiles', 'MultiString', [string[]]@('?:\pagefile.sys')) }
  }
}
# May this saved line be written back? Only things Get-NewSettings can change.
function Test-NewRow([string]$Id) {
  $p = $Id.Split('|')
  if ($p.Count -ne 3) { return $false }
  if ($p[1] -eq "$Approved\Run" -or $p[1] -eq "$Approved\Run32") { return $p[2] -match $HeavyRx }
  if ($p[0] -eq 'U' -and $p[2] -eq 'State' -and $p[1].StartsWith("$AppTasks\")) {
    $k = $p[1].Substring($AppTasks.Length + 1).Split('\')
    return $k.Count -eq 2 -and $k[0] -match $AppRx
  }
  ($p[0] -eq 'U' -and $p[1] -eq $GpuKey -and $p[2] -match '\\ROB RUN\.exe$') -or
  ($p[0] -eq 'M' -and $p[1] -eq $SchemeKey -and $p[2] -eq 'ActiveOverlayAcPowerScheme') -or
  ($p[0] -eq 'M' -and $p[1] -eq $MemKey -and $p[2] -eq 'PagingFiles')
}

# Watts: now, factory, and the most the card maker allows. $null when the card gives no choice.
function Get-GpuPower {
  if (-not [IO.File]::Exists($Smi)) { return $null }
  Invoke-Tool $Smi @('-i', '0', '--query-gpu=power.limit,power.default_limit,power.max_limit', '--format=csv,noheader,nounits')
  if ($State.Code -ne 0) { return $null }
  $n = @()
  foreach ($part in $State.Out.Split("`n")[0].Split(',')) {
    $v = 0.0
    if ([double]::TryParse($part.Trim(), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { $n += $v }
  }
  if ($n.Count -ne 3) { return $null }
  @{ Now = [int][Math]::Floor($n[0]); Factory = [int][Math]::Floor($n[1]); Max = [int][Math]::Floor($n[2]) }
}

# ---------------------------------------------------------------- backup, apply, undo
function Use-Pack($Pack) {
  $dir = Join-Path $env:ProgramData $Pack.Name
  [void][IO.Directory]::CreateDirectory($dir)
  $State.Backup = Join-Path $dir 'backup.txt'
  $State.Log = Join-Path $dir 'log.txt'
}

function Save-Backup($Pack, $All) {
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add("sid`t$($State.Sid)")
  if ($Pack.Plan) {
    $old = Get-ActivePlan
    if (-not $old) { throw 'current power plan not found' }
    if ($old -eq $Plan) { $old = $High }
    $lines.Add("plan`t$old")
  }
  foreach ($s in $All) {
    $r = Read-Reg $s[0] $s[1] $s[2]
    $lines.Add(("reg`t{0}|{1}|{2}`t{3}`t{4}`t{5}" -f $s[0], $s[1], $s[2], $r.Key, $r.Kind, (ConvertTo-Text $r.Kind $r.Value)))
  }
  foreach ($n in $Pack.Services) {
    $r = Read-Reg 'M' "SYSTEM\CurrentControlSet\Services\$n" 'Start'
    if ($r.Kind -ne 'DWord') { continue }
    $d = Read-Reg 'M' "SYSTEM\CurrentControlSet\Services\$n" 'DelayedAutostart'
    $lines.Add("svc`t$n`t$($r.Value)`t$([int]($d.Value -eq 1))")
  }
  foreach ($n in $Pack.Tasks) { if (Test-TaskOn $n) { $lines.Add("task`t$n") } }
  if ($Pack.Lap) {
    $scheme = Get-ActivePlan
    if (-not $scheme) { throw 'current power plan not found' }
    foreach ($p in $LapPower) { $v = Get-OnCharger $scheme $p; if ($null -ne $v) { $lines.Add("pow`t$scheme|$($p[0])|$($p[1])`t$v") } }
  }
  $lines.Add('end')
  $part = "$($State.Backup).part"
  [IO.File]::WriteAllLines($part, $lines)
  if ([IO.File]::ReadAllLines($part).Count -ne $lines.Count) { throw 'backup could not be checked' }
  [IO.File]::Move($part, $State.Backup)
}

# A laptop would get hot and empty its battery, so it keeps its own power settings.
function Test-Laptop { @(Get-WmiObject -Class Win32_Battery -ErrorAction SilentlyContinue).Count -gt 0 }

function Enable-Plan {
  Step 'power plan' {
    if (Test-Laptop) { Write-Log 'skip  this PC has a battery'; return }
    if (-not (Test-Plan $Plan)) {
      Invoke-Tool 'powercfg.exe' @('/duplicatescheme', $Ultimate, $Plan)
      if (-not (Test-Plan $Plan)) { Invoke-Tool 'powercfg.exe' @('/duplicatescheme', $High, $Plan) }
      if (-not (Test-Plan $Plan)) { Invoke-Tool 'powercfg.exe' @('/duplicatescheme', (Get-ActivePlan), $Plan) }
      if (-not (Test-Plan $Plan)) { throw 'plan could not be created' }
    }
    Invoke-Tool 'powercfg.exe' @('/changename', $Plan, 'PC Turbo')
    foreach ($p in $Power) {
      Invoke-Tool 'powercfg.exe' @('/setacvalueindex', $Plan, $p[0], $p[1], [string]$p[2])
      if ($State.Code -ne 0) { Write-Log "skip  power setting $($p[1]) is not on this PC" }
    }
    Invoke-Tool 'powercfg.exe' @('/setactive', $Plan)
    if ($State.Code -ne 0) { throw 'plan could not be turned on' }
  }
}

function Enable-Gpu {
  Step 'graphics card power' {
    if (Test-Laptop) { Write-Log 'skip  this PC has a battery'; return }
    $g = Get-GpuPower
    if ($null -eq $g) { Write-Log 'skip  this card does not let its power be changed'; return }
    if ($g.Max -le $g.Factory) { Write-Log "skip  the card is at its limit already ($($g.Factory) W)"; return }
    Invoke-Tool $Smi @('-i', '0', '-pl', [string]$g.Max)
    $after = Get-GpuPower
    if ($null -eq $after -or $after.Now -lt $g.Max) { throw 'the card did not accept the new power' }
    # The driver forgets this at every restart, so Windows sets it again at sign-in.
    Invoke-Tool 'schtasks.exe' @('/Create', '/TN', $GpuTask, '/TR', "$Smi -i 0 -pl $($g.Max)", '/SC', 'ONLOGON', '/RU', 'SYSTEM', '/RL', 'HIGHEST', '/F')
    if ($State.Code -ne 0) { throw 'the sign-in task could not be made' }
  }
}

# Lets the menu pause search indexing and background downloads without asking for
# administrator again. All four services come back after a restart.
function Enable-Pause {
  Step 'pause task' {
    $do = 'cmd.exe /c net stop WSearch /y & net stop SysMain /y & net stop BITS /y & net stop DoSvc /y'
    Invoke-Tool 'schtasks.exe' @('/Create', '/TN', $PauseTask, '/TR', $do, '/SC', 'ONCE', '/ST', '00:00', '/RL', 'HIGHEST', '/F')
    if ($State.Code -ne 0) { throw "schtasks.exe $($State.Code)" }
  }
}

function Enable-Pack($Pack, $All) {
  if ($Pack.Plan) { Enable-Plan }
  if ($Pack.Gpu) { Enable-Gpu }
  foreach ($s in $All) {
    Step "$($s[2]) $($s[1])" {
      $v = $s[4]
      if ($v -is [string] -and $v -eq 'MASK') { $v = Get-FastMask }
      Write-Reg $s[0] $s[1] $s[2] $s[3] $v
    }
  }
  foreach ($n in $Pack.Services) {
    if ((Read-Reg 'M' "SYSTEM\CurrentControlSet\Services\$n" 'Start').Kind -ne 'DWord') { continue }
    Step "service $n" {
      Invoke-Tool 'sc.exe' @('config', $n, 'start=', 'disabled')
      if ($State.Code -ne 0) { throw "sc.exe $($State.Code)" }
      Invoke-Tool 'sc.exe' @('stop', $n)
    }
  }
  foreach ($n in $Pack.Tasks) {
    if (-not (Test-TaskOn $n)) { continue }
    Step "task $n" {
      Invoke-Tool 'schtasks.exe' @('/Change', '/TN', $n, '/Disable')
      if ($State.Code -ne 0) { throw "schtasks.exe $($State.Code)" }
    }
  }
  if ($Pack.Pause) { Enable-Pause }
  if ($Pack.Lap) {
    foreach ($line in [IO.File]::ReadAllLines($State.Backup)) {
      $f = $line.Split("`t"); if ($f[0] -ne 'pow') { continue }
      $q = $f[1].Split('|'); $want = @($LapPower | Where-Object { $_[1] -eq $q[2] })[0]
      Step "on the charger $($q[2])" {
        Invoke-Tool 'powercfg.exe' @('/setacvalueindex', $q[0], $q[1], $q[2], [string]$want[2])
        if ($State.Code -ne 0) { throw "powercfg.exe $($State.Code)" }
      }
      $scheme = $q[0]
    }
    if ($scheme) { Invoke-Tool 'powercfg.exe' @('/setactive', $scheme) }
  }
  if ($Pack.Plan) { Step 'SSD trim' { Invoke-Tool 'defrag.exe' @('/C', '/L') } }
}

function Disable-Pack($Pack) {
  $known = @{}
  foreach ($s in $Pack.Settings) { $known["$($s[0])|$($s[1])|$($s[2])"] = $true }
  $rows = [IO.File]::ReadAllLines($State.Backup)
  $plan0 = $High
  foreach ($line in $rows) {
    $f = $line.Split("`t")
    if ($f[0] -eq 'sid') { $State.Sid = $f[1] }
    if ($f[0] -eq 'plan') { $plan0 = $f[1] }
  }
  if ($Pack.Plan) {
    Step 'power plan back' {
      Invoke-Tool 'powercfg.exe' @('/setactive', $plan0)
      if ($State.Code -ne 0) { Invoke-Tool 'powercfg.exe' @('/setactive', $High) }
      if ((Get-ActivePlan) -eq $Plan) { throw 'old plan could not be turned on' }
      Invoke-Tool 'powercfg.exe' @('/delete', $Plan)
    }
  }
  if ($Pack.Gpu) {
    Step 'graphics card power back' {
      if ($null -ne (Test-TaskOn $GpuTask)) {
        Invoke-Tool 'schtasks.exe' @('/Delete', '/TN', $GpuTask, '/F')
        if ($State.Code -ne 0) { throw 'the sign-in task could not be removed' }
      }
      $g = Get-GpuPower
      if ($null -ne $g -and $g.Now -ne $g.Factory) { Invoke-Tool $Smi @('-i', '0', '-pl', [string]$g.Factory) }
    }
  }
  if ($Pack.Pause) {
    Step 'pause task back' {
      if ($null -ne (Test-TaskOn $PauseTask)) {
        Invoke-Tool 'schtasks.exe' @('/Delete', '/TN', $PauseTask, '/F')
        if ($State.Code -ne 0) { throw "schtasks.exe $($State.Code)" }
      }
    }
  }
  foreach ($line in $rows) {
    $f = $line.Split("`t")
    if ($f[0] -eq 'reg') {
      # only settings this file changes, whatever the saved list says
      $net = $Pack.Net -and ($f[1] -match $NetAllowed[0] -or $f[1] -match $NetAllowed[1])
      $new = $Pack.New -and (Test-NewRow $f[1])
      if (-not $known[$f[1]] -and -not $net -and -not $new) { continue }
      $p = $f[1].Split('|')
      Step "$($p[2]) back" {
        if ($f[3] -eq 'None') { Remove-Reg $p[0] $p[1] $p[2] ($f[2] -eq '1') }
        else { Write-Reg $p[0] $p[1] $p[2] $f[3] (ConvertFrom-Text $f[3] $f[4]) }
      }
    } elseif ($f[0] -eq 'pow' -and $Pack.Lap) {
      $q = $f[1].Split('|')
      if ($q.Count -ne 3 -or $f[2] -notmatch '^\d{1,10}$' -or $q[0] -notmatch "^$GuidRx$" -or -not @($LapPower | Where-Object { $_[0] -eq $q[1] -and $_[1] -eq $q[2] }).Count) { continue }
      if (-not (Test-Plan $q[0])) { continue }   # that power plan is gone
      Step "on the charger $($q[2]) back" {
        Invoke-Tool 'powercfg.exe' @('/setacvalueindex', $q[0], $q[1], $q[2], $f[2])
        if ($State.Code -ne 0) { throw "powercfg.exe $($State.Code)" }
        if ((Get-ActivePlan) -eq $q[0]) { Invoke-Tool 'powercfg.exe' @('/setactive', $q[0]) }
      }
    } elseif ($f[0] -eq 'svc' -and $Pack.Services -contains $f[1]) {
      Step "service $($f[1]) back" {
        $mode = switch ($f[2]) { '2' { if ($f[3] -eq '1') { 'delayed-auto' } else { 'auto' } } '3' { 'demand' } default { 'disabled' } }
        Invoke-Tool 'sc.exe' @('config', $f[1], 'start=', $mode)
        if ($State.Code -ne 0) { throw "sc.exe $($State.Code)" }
      }
    } elseif ($f[0] -eq 'task' -and $Pack.Tasks -contains $f[1]) {
      Step "task $($f[1]) back" {
        Invoke-Tool 'schtasks.exe' @('/Change', '/TN', $f[1], '/Enable')
        if ($State.Code -ne 0) { throw "schtasks.exe $($State.Code)" }
      }
    }
  }
}

# Which packs a tweak turned on itself; only those go off again with it.
function Get-Note([string]$Name) { Join-Path (Join-Path $env:ProgramData $Name) 'with.txt' }
function Read-Note([string]$Name) { $n = Get-Note $Name; if ([IO.File]::Exists($n)) { [IO.File]::ReadAllLines($n) | Where-Object { $_ } } }
function Write-Note([string]$Name, [string[]]$With) {
  $n = Get-Note $Name
  if ($With.Count -gt 0) { [void][IO.Directory]::CreateDirectory((Split-Path $n)); [IO.File]::WriteAllLines($n, $With) }
  elseif ([IO.File]::Exists($n)) { [IO.File]::Delete($n) }
}

function Set-PackOn($Pack) {   # $true when it was off and is on now
  Use-Pack $Pack
  if ([IO.File]::Exists($State.Backup)) { return $false }
  Write-Log '--- apply (menu)'
  $all = @($Pack.Settings)
  if ($Pack.Net) { $all += @(Get-NetSettings) }
  if ($Pack.New) { $only = $Pack.Only; $all += @(Get-NewSettings | Where-Object { $row = $_; -not $only -or @($only | Where-Object { $row[1] -eq $_ -or $row[1].StartsWith("$_\") }).Count }) }
  # No saved copy, no change.
  try { Save-Backup $Pack $all } catch { $State.Failed++; Write-Log "FAIL  backup : $($_.Exception.Message)"; return $false }
  Enable-Pack $Pack $all
  if ($Pack.New) { $State.Stopped += @($all | Where-Object { $_[1].StartsWith("$Approved\") -or $_[1].StartsWith("$AppTasks\") }).Count }
  if (-not $Pack.Pause) { $State.Restart = 1 }
  $true
}
function Set-PackOff($Pack) {
  Use-Pack $Pack
  if (-not [IO.File]::Exists($State.Backup)) { return }
  Write-Log '--- undo (menu)'
  $before = $State.Failed
  Disable-Pack $Pack
  if ($State.Failed -eq $before) {
    [IO.File]::Delete($State.Backup)
    foreach ($k in $Kinds.Values) { Write-Note $k.Pack @(Read-Note $k.Pack | Where-Object { $_ -ne $Pack.Name }) }
  }
  if (-not $Pack.Pause) { $State.Restart = 1 }
}
function Get-Pack([string]$Name) { $Packs | Where-Object { $_.Name -eq $Name } }

function Start-Tweak([string]$Mode) {
  $on = $Mode -like '*on'
  if ($Mode -notlike '*-*') {   # the PC tweak
    $list = @($Base); if (-not $on) { [array]::Reverse($list) }
    foreach ($n in $list) { if ($on) { [void](Set-PackOn (Get-Pack $n)) } else { Set-PackOff (Get-Pack $n) } }
    return
  }
  $word = $Mode.Split('-')[0]; $kind = $Kinds[$word]
  if (-not $on) {
    Set-PackOff (Get-Pack $kind.Pack)
    $with = @(Read-Note $kind.Pack)
    $list = @($kind.With); [array]::Reverse($list)
    foreach ($n in $list) { if ($with -contains $n) { Set-PackOff (Get-Pack $n) } }
    return
  }
  $with = @(Read-Note $kind.Pack)
  if ($word -ne 'new') {   # another kind of PC was chosen before: its own part goes, and what this one needs too is handed over
    foreach ($o in @('low', 'mid', 'top', 'lap', 'wlp', 'ram', 'cpu')) {
      $old = $Kinds[$o]; if ($o -eq $word) { continue }
      Set-PackOff (Get-Pack $old.Pack)
      $had = @(Read-Note $old.Pack); $list = @($old.With); [array]::Reverse($list)
      foreach ($n in $list) { if ($had -contains $n) { if ($kind.With -contains $n) { $with += $n } else { Set-PackOff (Get-Pack $n) } } }
      Write-Note $old.Pack @()
    }
  }
  foreach ($n in $kind.With) { if (Set-PackOn (Get-Pack $n)) { $with += $n } }
  Write-Note $kind.Pack @($with | Select-Object -Unique)
  [void](Set-PackOn (Get-Pack $kind.Pack))
}

# ---------------------------------------------------------------- start
$AimMark = '#=='+'AIM==#'
if ($env:GM_MODE -eq 'point') {   # a restore point of Windows itself, checked by looking for it afterwards
  $bad = 1
  try {
    $before = @(Get-ComputerRestorePoint -ErrorAction SilentlyContinue | ForEach-Object { $_.SequenceNumber })
    Checkpoint-Computer -Description 'GAME MENU' -RestorePointType MODIFY_SETTINGS -WarningAction SilentlyContinue
    if (@(Get-ComputerRestorePoint | Where-Object { $before -notcontains $_.SequenceNumber }).Count -gt 0) { $bad = 0 }
  } catch { }
  $dir = Join-Path $env:ProgramData 'GAME_MENU'; [void][IO.Directory]::CreateDirectory($dir)
  if ($env:GM_RUN -match '^\d+$') { [IO.File]::WriteAllLines((Join-Path $dir 'result.txt'), @("run=$env:GM_RUN", "failed=$bad", 'restart=0')) }
  return
}
if ($env:GM_MODE -match '^(aim|hud|fps)$') {
  Add-Type -TypeDefinition $GmCode.Substring($GmCode.IndexOf($AimMark) + $AimMark.Length) -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing' -IgnoreWarnings
  if ($env:GM_MODE -eq 'aim') { [GameAim.Overlay]::Run() } elseif ($env:GM_MODE -eq 'hud') { [GameAim.Hud]::Run($env:GM_SELF) } else { [GameAim.Count]::Run() }
  return
}
if ($env:GM_MODE -notmatch '^((new|low|mid|top|lap|wlp|ram|cpu)-)?(on|off)$') {
  try {
    $names = [Reflection.Assembly]::LoadWithPartialName('Accessibility').Location   # lets screen readers find the buttons
    Add-Type -TypeDefinition $GmCode.Replace($AimMark, '') -ReferencedAssemblies 'System.Windows.Forms', 'System.Drawing', $names -IgnoreWarnings
    [GameMenu.App]::Run($env:GM_SELF)
  } catch {
    [void][Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms')
    [void][System.Windows.Forms.MessageBox]::Show("$_", 'GAME MENU')
  }
  return
}
$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal $me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { return }
if ($State.Sid -notmatch '^S-1-[0-9-]+$' -or $null -eq (Open-Hive 'U').OpenSubKey($State.Sid)) { $State.Sid = $me.User.Value }

# main
try { Start-Tweak $env:GM_MODE }
catch { $State.Failed++; if ($State.Log) { Write-Log "FAIL  $($_.Exception.Message)" } }
finally {
  $dir = Join-Path $env:ProgramData 'GAME_MENU'
  [void][IO.Directory]::CreateDirectory($dir)
  [IO.File]::WriteAllLines((Join-Path $dir 'result.txt'), [string[]]@("run=$env:GM_RUN", "failed=$($State.Failed)", "restart=$($State.Restart)", "stopped=$($State.Stopped)"))
}
#==CS==#
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Net.NetworkInformation;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace GameMenu {

// ------------------------------------------------------------------ the games
public class Row {
  public string Name, Value; public char Tone;   // o = off, l = low, g = go
  public string[] Pick; public int Best, Weak, Now = -1; public string Raw, Else;   // Else = what to call anything else. Pick = "words;where|what|value;..." for each choice; Now = the one that the game has, -1 = something else (Raw)
  public Row(string name, string value, char tone) { Name = name; Value = value; Tone = tone; }
  public Row(string name, int best, int weak, params string[] pick) { Name = name; Best = best; Weak = weak; Pick = pick; }
  public string Word(int i) { return Pick[i].Substring(0, Pick[i].IndexOf(';')); }
  public string[] Sets(int i) { string[] a = Pick[i].Split(';'), b = new string[a.Length - 1]; Array.Copy(a, 1, b, 0, b.Length); return b; }
  static string[] OffOn(string where, bool turned) { string off = turned ? "True" : "False", on = turned ? "False" : "True"; return new string[] { "Off;" + where + "|" + off, "On;" + where + "|" + on }; }
  public static Row Switch(string name, string where) { return new Row(name, 0, 0, OffOn(where, false)); }   // off is the fast one
  public static Row Steps(string name, int best, int weak, string where, params string[] words) { string[] p = new string[words.Length]; for (int i = 0; i < p.Length; i++) p[i] = words[i] + ";" + where + "|" + i; return new Row(name, best, weak, p); }
}

public class Game {
  public string Name, Url, Exe, Picture, Where; public string[] Shortcuts, Path, Keeps; public Color Color; public Row[] Rows, Potato, Change; public bool NeedsEpic;   // Change = what the menu can change itself; Rows and Potato = lists to set inside the game (Potato = the plainest picture)

  public static Game[] All(bool dot) {   // dot = an aim dot is on the screen
    int hz = Win.ScreenHz(); string S = "/Script/FortniteGame.FortGameUserSettings|";
    // An aim dot cannot show over a game that owns the whole screen, so with a dot on, a full-size window is the better choice.
    string[] full = new string[] { "Fullscreen;", "Windowed Fullscreen;", "Windowed;" }; for (int i = 0; i < 3; i++) full[i] += S + "FullscreenMode|" + i + ";" + S + "LastConfirmedFullscreenMode|" + i + "|soft" + (i < 2 ? ";" + S + "PreferredFullscreenMode|" + i + "|soft" : "");
    List<int> fps = new List<int>(new int[] { 60, 120, 144, 165, 200, 240 }); if (hz > 30 && !fps.Contains(hz)) { fps.Add(hz); fps.Sort(); }
    string[] limit = new string[fps.Count + 1]; for (int i = 0; i < fps.Count; i++) limit[i] = fps[i] + ";" + S + "FrameRateLimit|" + fps[i] + ".000000"; limit[fps.Count] = "Unlimited;" + S + "FrameRateLimit|0.000000"; int own = Math.Max(0, fps.IndexOf(hz));
    string[] size = new string[6]; for (int i = 0; i < 6; i++) { int p = 50 + i * 10; size[i] = p + "%;ScalabilityGroups|sg.ResolutionQuality|" + p + ";" + S + "NeverUpscaledResolutionQuality|" + p + ".000000|soft"; }
    string[] roblox = new string[11]; for (int i = 0; i < 11; i++) roblox[i] = (i == 0 ? "Auto" : i.ToString()) + ";token|SavedQualityLevel|" + i;
    int[] caps = new int[] { 60, 120, 144, 240 }; string[] cap = Array.ConvertAll<int, string>(caps, delegate(int c) { return c + ";int|FramerateCap|" + c; }); int near = Array.IndexOf(caps, int.Parse(Win.Nearest(hz, 60, 120, 144, 240)));
    Game[] all = new Game[] {
      new Game { Name = "Roblox", Url = "roblox://", Exe = "RobloxPlayerBeta", Color = Color.FromArgb(0xE8, 0x5D, 0x5D), NeedsEpic = false,
        Shortcuts = new string[] { "Roblox Player.lnk" }, Path = new string[] { "Esc", "Settings" },
        Change = new Row[] { new Row("Graphics Quality", 3, 1, roblox), new Row("Maximum Frame Rate", near, near, cap), new Row("Fullscreen", 0, 0, "On;bool|Fullscreen|true", "Off;bool|Fullscreen|false") } },
      new Game { Name = "Rocket League", Url = "com.epicgames.launcher://apps/9773aa1aa54f4f7b80e44bef04986cea:530145df28a24424923f5828cc9031a1:Sugar?action=launch", Exe = "RocketLeague",
        Color = Color.FromArgb(0x4B, 0xA3, 0xE3), NeedsEpic = true,
        Shortcuts = new string[] { "Rocket League\u00AE.url", "Rocket League.url" }, Path = new string[] { "Settings", "Video" },
        Where = "\u0648\u0627\u0644\u0628\u0627\u0642\u064A \u0645\u0646 \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629: FPS \u0639\u0644\u0649 240\u060C \u0648 World Detail \u0648 Particle Detail \u0639\u0644\u0649 Performance",
        Change = new Row[] {
          new Row("Display Mode", dot ? 1 : 0, dot ? 1 : 0, "Fullscreen;SystemSettings|Fullscreen|True;SystemSettings|Borderless|False", "Borderless;SystemSettings|Fullscreen|False;SystemSettings|Borderless|True", "Windowed;SystemSettings|Fullscreen|False;SystemSettings|Borderless|False"),
          Row.Switch("Vertical Sync", "SystemSettings|UseVsync"), Row.Switch("Ambient Occlusion", "SystemSettings|AmbientOcclusion"), Row.Switch("Depth of Field", "SystemSettings|DepthOfField"), Row.Switch("Bloom", "SystemSettings|Bloom"),
          Row.Switch("Light Shafts", "SystemSettings|bAllowLightShafts"), Row.Switch("Lens Flares", "SystemSettings|LensFlares"), Row.Switch("Dynamic Shadows", "SystemSettings|DynamicShadows"), Row.Switch("Motion Blur", "SystemSettings|MotionBlur") } },
      new Game { Name = "Fortnite", Url = "com.epicgames.launcher://apps/fn:4fe75bbc5a674f4f9b356b5c90567da5:Fortnite?action=launch", Exe = "FortniteClient-Win64-Shipping",
        Color = Color.FromArgb(0x9A, 0x7B, 0xF0), NeedsEpic = true,
        Shortcuts = new string[] { "Fortnite.url" }, Path = new string[] { "Settings", "Video" },
        Change = new Row[] {
          new Row("Rendering Mode", 0, 0, "Performance;D3DRHIPreference|PreferredFeatureLevel|es31;D3DRHIPreference|PreferredRHI|dx12|soft", "DirectX 12;D3DRHIPreference|PreferredFeatureLevel|sm6;D3DRHIPreference|PreferredRHI|dx12") { Else = "DirectX 11" },
          new Row("Window Mode", dot ? 1 : 0, dot ? 1 : 0, full), new Row("Frame Rate Limit", own, own, limit), Row.Switch("VSync", S + "bUseVSync"), new Row("3D Resolution", 5, 2, size),
          Row.Steps("View Distance", 1, 0, "ScalabilityGroups|sg.ViewDistanceQuality", "Near", "Medium", "Far", "Epic"), Row.Steps("Textures", 0, 0, "ScalabilityGroups|sg.TextureQuality", "Low", "Medium", "High", "Epic"),
          new Row("Meshes", 0, 0, "Low;PerformanceMode|MeshQuality|0") { Else = "High" }, Row.Steps("NVIDIA Reflex", 2, 2, S + "LatencyTweak2", "Off", "On", "On + Boost") } },
      new Game { Name = "ROB RUN", Url = "steam://rungameid/4262460", Exe = "ROB RUN", Color = Color.FromArgb(0xE9, 0xA2, 0x3B), NeedsEpic = false,
        Shortcuts = new string[] { "ROB RUN.url" }, Path = new string[] { "Settings", "Graphics" },
        Rows = new Row[] {
          new Row("Graphics Quality", "Low", 'l'), new Row("VSync", "Off", 'o'), new Row("Frame Rate", "240", 'g'), new Row("Anti-aliasing", "Disabled", 'o'),
          new Row("Environment Reflections", "Off", 'o'), new Row("Shadows", "Disabled", 'o'), new Row("Grass Draw Distance", "Low", 'l'), new Row("Render Resolution", "0.8", 'l') },
        Potato = new Row[] {
          new Row("Graphics Quality", "Minimum", 'l'), new Row("VSync", "Off", 'o'), new Row("Frame Rate", "240", 'g'), new Row("Render Resolution", "0.6", 'l'),
          new Row("Post-processing", "Off", 'o'), new Row("Anti-aliasing", "Disabled", 'o'), new Row("Grass", "Disabled", 'o'), new Row("Grass Draw Distance", "Low", 'l') } }
    };
    string[] fh = Win.Honor();
    Array.Resize(ref all, all.Length + 1); all[all.Length - 1] = new Game { Name = "For Honor", Url = fh[0], Picture = fh[1], Exe = "forhonor", Color = Color.FromArgb(0x8F, 0xA8, 0xC4), NeedsEpic = fh[0] != null && fh[0].StartsWith("com.epic"),
      Keeps = new string[] { "upc" }, Shortcuts = new string[] { "For Honor.url", "For Honor\u2122.url", "For Honor.lnk", "For Honor\u2122.lnk" }, Path = new string[] { "Esc", "Options" }, Where = "1 \u0648 2 \u0641\u064A Display\u060C \u0648\u0645\u0646 3 \u0625\u0644\u0649 8 \u0641\u064A Graphics",
      Rows = new Row[] {   // in the order the game shows them: two on its Display page, the rest on its Graphics page
        new Row("Display Mode", dot ? "Borderless" : "Fullscreen", 'g'), new Row("V-Sync", "Off", 'o'), new Row("Anti-Aliasing", "FXAA", 'l'), new Row("Dynamic Shadows", "Low", 'l'),
        new Row("Ambient Occlusion", "Off", 'o'), new Row("Dynamic Reflections", "Off", 'o'), new Row("Motion Blur", "Off", 'o'), new Row("Super Sampling", "Off", 'o') },
      Potato = new Row[] {
        new Row("Display Mode", dot ? "Borderless" : "Fullscreen", 'g'), new Row("V-Sync", "Off", 'o'), new Row("Quality Preset", "Low", 'l'), new Row("Render Scaling", "70%", 'l'),
        new Row("Dynamic Shadows", "Off", 'o'), new Row("Ambient Occlusion", "Off", 'o'), new Row("Dynamic Reflections", "Off", 'o'), new Row("Motion Blur", "Off", 'o') } };
    // Reflex only exists on NVIDIA cards.
    if (!File.Exists(Win.Tool("nvidia-smi.exe"))) foreach (Game g in all) if (g.Change != null) g.Change = Array.FindAll(g.Change, delegate(Row r) { return r.Name != "NVIDIA Reflex"; });
    return all;
  }

  // The game's own desktop shortcut, or null.
  public string Shortcut() {
    foreach (string dir in new string[] { Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), Environment.GetFolderPath(Environment.SpecialFolder.CommonDesktopDirectory) })
      foreach (string name in Shortcuts) { string p = System.IO.Path.Combine(dir, name); if (dir.Length > 0 && File.Exists(p)) return p; }
    return null;
  }
}

// ------------------------------------------------------------------ look
static class Look {
  public static readonly Color White = Color.FromArgb(0xF3, 0xF6, 0xFF), Muted = Color.FromArgb(0xB4, 0xC2, 0xDE), Ink = Color.FromArgb(0x07, 0x14, 0x1C),
    Coral = Color.FromArgb(0xFF, 0x7A, 0x59), Amber = Color.FromArgb(0xFF, 0xC9, 0x4D), Mint = Color.FromArgb(0x6F, 0xE0, 0xA8), Grey = Color.FromArgb(0x3A, 0x4B, 0x6B);
  public static Color Edge = Color.FromArgb(46, 190, 210, 255);
  public static float K = 1f;
  public static int S(double v) { return (int)Math.Round(v * K); }
  public static int Ox = 216;   // the page starts to the right of the list
  public static Rectangle R(double x, double y, double w, double h) { return new Rectangle(S(x + Ox), S(y), S(w), S(h)); }
  static readonly Dictionary<int, Font> fonts = new Dictionary<int, Font>();
  public static Font F(int px) { Font f; if (!fonts.TryGetValue(px, out f)) { f = new Font("Segoe UI", px * K, FontStyle.Bold, GraphicsUnit.Pixel); fonts[px] = f; } return f; }
  public static Color Tone(char t) { return t == 'o' ? Coral : t == 'l' ? Amber : Mint; }
  public static GraphicsPath Round(RectangleF r, float d) {
    GraphicsPath p = new GraphicsPath(); d = Math.Min(d * 2, Math.Min(r.Width, r.Height));
    p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p;
  }
  public static void Fill(Graphics g, Rectangle r, int radius, Color c) { using (GraphicsPath p = Round(new RectangleF(r.X, r.Y, r.Width - 1, r.Height - 1), S(radius))) using (SolidBrush b = new SolidBrush(c)) g.FillPath(b, p); }
  public static void Line(Graphics g, Rectangle r, int radius, Color c, float w) { using (GraphicsPath p = Round(new RectangleF(r.X + w / 2, r.Y + w / 2, r.Width - 1 - w, r.Height - 1 - w), S(radius) - w / 2)) using (Pen n = new Pen(c, w)) g.DrawPath(n, p); }
  // Dark glass: the storm shows through it, words on it stay easy to read.
  public static void Glass(Graphics g, Rectangle r, int radius) { Fill(g, r, radius, Color.FromArgb(150, 10, 16, 30)); Line(g, r, radius, Edge, Math.Max(1f, 1.2f * K)); }
  public static void Disc(Graphics g, Rectangle r, Color c) { using (SolidBrush b = new SolidBrush(c)) g.FillEllipse(b, r); }

  public const TextFormatFlags Mid = TextFormatFlags.HorizontalCenter, Start = TextFormatFlags.Left, End = TextFormatFlags.Right;
  static readonly Dictionary<string, Bitmap> words = new Dictionary<string, Bitmap>();
  // Windows itself writes the words, white on black, so Arabic letters join as they should. Returns how solid each point is, and where the ink starts and ends.
  static int[] Write(string s, int px, int w, int h, TextFormatFlags f, out int lo, out int hi) {
    int[] a = new int[w * h]; lo = w; hi = -1;
    using (Bitmap t = new Bitmap(w, h, PixelFormat.Format32bppRgb)) {
      using (Graphics q = Graphics.FromImage(t)) { q.Clear(Color.Black); q.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit; TextRenderer.DrawText(q, s, F(px), new Rectangle(0, 0, w, h), Color.White, Color.Black, f); }
      BitmapData d = t.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb); Marshal.Copy(d.Scan0, a, 0, a.Length); t.UnlockBits(d);
    }
    for (int i = 0; i < a.Length; i++) { int v = a[i] & 0xFFFFFF; if (v == 0) { a[i] = 0; continue; } a[i] = Math.Max(v & 255, Math.Max(v >> 8 & 255, v >> 16)); if (a[i] > 24) { int x = i % w; if (x < lo) lo = x; if (x > hi) hi = x; } }
    return a;
  }
  // Placed by its ink, and made smaller when it would not fit, so no word is ever cut off.
  public static void Text(Graphics g, string s, int px, Rectangle r, Color c, TextFormatFlags align, bool arabic) {
    if (string.IsNullOrEmpty(s) || r.Width < 1 || r.Height < 1) return;
    string key = s + "|" + px + "|" + r.Width + "|" + r.Height + "|" + c.ToArgb() + "|" + (int)align + arabic; Bitmap b;
    if (!words.TryGetValue(key, out b)) {
      if (words.Count > 260) { foreach (Bitmap old in words.Values) old.Dispose(); words.Clear(); }
      TextFormatFlags f = Mid | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine; if (arabic) f |= TextFormatFlags.RightToLeft;
      int w = r.Width * 2 + S(200), lo, hi; int[] a = Write(s, px, w, r.Height, f, out lo, out hi);
      for (int n = 0; n < 4 && hi - lo + 1 > r.Width && px > 9; n++) { px = Math.Max(9, Math.Min(px - 1, px * r.Width / (hi - lo + 1))); a = Write(s, px, w, r.Height, f, out lo, out hi); }
      int ink = Math.Max(0, hi - lo + 1), at = align == Start ? 0 : align == End ? r.Width - ink : (r.Width - ink) / 2; int[] o = new int[r.Width * r.Height];
      for (int y = 0; y < r.Height; y++) for (int x = Math.Max(0, at - 1); x < Math.Min(r.Width, at + ink + 1); x++) { int from = lo + x - at; if (from < 0 || from >= w) continue; int m = a[y * w + from] * c.A / 255; if (m > 0) o[y * r.Width + x] = m << 24 | (c.R * m / 255) << 16 | (c.G * m / 255) << 8 | (c.B * m / 255); }
      b = new Bitmap(r.Width, r.Height, PixelFormat.Format32bppPArgb); BitmapData d = b.LockBits(new Rectangle(0, 0, r.Width, r.Height), ImageLockMode.WriteOnly, PixelFormat.Format32bppPArgb); Marshal.Copy(o, 0, d.Scan0, o.Length); b.UnlockBits(d);
      words[key] = b;
    }
    g.DrawImage(b, new Rectangle(r.X, r.Y, r.Width, r.Height), 0, 0, r.Width, r.Height, GraphicsUnit.Pixel);
  }
}

// One thing to press. The menu draws them all itself, because ordinary buttons would hide the storm.
class Btn {
  public Rectangle R; public string Text, Name; public Color Fill, Ink; public int Px; public bool Arabic = true, Lit, On = true, Show = true; public Action Do; public Action<Graphics, Btn> Art;
  public void Draw(Graphics g, bool over, bool held, bool focus) {
    if (!Show) return;
    if (Art == null) {
      Color c = Lit ? Look.Mint : !On ? Look.Grey : held ? ControlPaint.Dark(Fill, 0.02f) : over ? ControlPaint.Light(Fill, 0.35f) : Fill;
      Look.Fill(g, R, 14, Color.FromArgb(Lit || On ? Fill.A : (byte)200, c)); Look.Text(g, Text, Px, R, On || Lit ? (Lit ? Look.Ink : Ink) : Look.Muted, Look.Mid, Arabic);
    } else { Art(g, this); if (over) Look.Line(g, R, 14, Color.FromArgb(150, 255, 255, 255), Math.Max(1f, 2f * Look.K)); }
    if (focus) Look.Line(g, R, 14, Look.White, Look.S(3));
  }
}

// ------------------------------------------------------------------ the app's own icon: the owner's picture
[ComImport, Guid("00021401-0000-0000-C000-000000000046")] class ShellLink { }
[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")] interface IShellLinkW {
  void GetPath(IntPtr a, int b, IntPtr c, uint d); void GetIDList(out IntPtr a); void SetIDList(IntPtr a);
  void GetDescription(IntPtr a, int b); void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string a);
  void GetWorkingDirectory(IntPtr a, int b); void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string a);
  void GetArguments(IntPtr a, int b); void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string a);
  void GetHotkey(out short a); void SetHotkey(short a); void GetShowCmd(out int a); void SetShowCmd(int a);
  void GetIconLocation(IntPtr a, int b, out int c); void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string a, int b);
  void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string a, uint b); void Resolve(IntPtr a, uint b); void SetPath([MarshalAs(UnmanagedType.LPWStr)] string a);
}
static class Badge {
  const string Data = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUGCQgKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwSExIQEw8QEBD/2wBDAQMDAwQDBAgEBAgQCwkLEBAQEB" +
    "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBD/wAARCACcAJwDAREAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUF" +
    "BAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmq" +
    "KjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAEC" +
    "AxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqK" +
    "mqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD64oAKADBb5R3oAjVrcSeUwZm9hQASC2jJml09ZDEMq8j7FQeuTQB4P8Y/20vg38HjPbWv" +
    "iYa94gjGP7JhTKI3oXHFAHxx8RP+CjPxv8WXBh8FRw+GLTBF1AV8zzAenNAHzp4k+IHijxrqraj4k1tbi5c5OI9ozQBlSfbUYvPKsaN93HO6gCEyWYP+rZ39aAHqbiRHkUBfL+6pOM0ANX7JOyXEzm" +
    "3uYzlRjgmgD2DwP+1b8efh1YC08M+I4NO00YEymPcZwKAPqP4U/wDBR/TLqC30v4t+Dxptu+FOtRPuJPrsoA+x/AvxI8G+P9HW+8CeJ7bWbF1y9tuCyTg/7PUYoA3Yls/Kls40aWNvv2+MGCgAj3pA" +
    "lsHDwRZ8p/X2oAWgAoAKAA/Khc9F6+tAAo3IJARtPqeaAGs5ALAHA68UAcj8UPi74K+C3hqbxL4w1GG1yhMSEgux7fL1oA/ND4//ALb/AMS/itO+k+GNRk0XQgWTfGdr3K9j6igD5tDvueaVzc3Epy" +
    "00vzNn6nmgACSAKWm8w9x0xQBJKdyjAGfXFACxIgXIJDHqCc0AO8yQfdwPwoAHKOVedy5X7uONtADWljc4lUOO1AADHkM8bNs/1a7uKAJFSIn7Tv8A3n/PN/mX8jQB0/gL4j+NPh14gg1/wR4guNM1" +
    "VG3IN5MTAdRt6DNAH6Hfs3/t4eH/AInzx+E/Hix+GPEgASS5PKX5+vagD61BjeCGS32CGUbk2tuUe+7pzQAzcDH5vO3OKAFI2nacZ68UAFAAu6KVLwDKxcMvrmgBHigW63XZbzbn/Vxr0FAHlf7Q37" +
    "Q3hj9n/wAJyXeoSxXWvSof7OsdwzIff0xQB+TXxc+MPjb44+IJ/FvirU5GjifMdkWwkK9sDoaAOEcO7m6Y5WXgHGOnt2oAcnagCRe9ADqAFWgBaAGS/doAjHWgCU9BQA5O1ADmRpEKg7V7sOooAljm" +
    "CmFobprR4GDLcLw2frQB9r/sj/tn3eh6lb/Db4s3bP4avCscN+5yysPu80AfoXFeQ3gWWBlljuowbCVOVKEdSfpQAkMS28K2oYu0ZJZ/UmgB9AAE81xCX2owJJ+lAHHfFX4r6B8GPh/qPxD8SzJttR" +
    "5dru+87nhQq9+aAPx2+M/xP8T/ABg8a33inxJdSSxyvvs7ctxGh6Y/CgDh5YpXWNWHmbemONv19aAHSJNI5Z1y2AC3QH8KABYnHUUAPCsOooAMGgByq21mxwvWgC5aaPqV9bNd2lsZIk+8R1oAoSFi" +
    "/ki2uS+cf6o0ARA4m8hlZZPRhigCbcCSmDletADk7UASL5u8bF3J/EPWgCcOhcLJZB4/7uelAFlUjKM0uZIlIMcI6xt2I+lAH3t+w3+1FcXrWnwO+IGpqt3dqf7LvpW4VR/CWPSgD7ghy5W0jXIUkI" +
    "5/5ae9ADJriG3kMUzEOvUUAPZ4o0eSVwixKZXc9Ai8t+lAH5S/tvftEN8Z/iW3h3w9OV8MeFWMVuob5Lh+NxI6HnNAHzQ1/E3zRqdvQZoAet+ufu0AI93v+6MUAN+0N60AOSYscGgCQNmgB2H2lwcK" +
    "v3h60AexfBu30PVZo7F5kWR/4WPWgD2+XSrXRZ47X/hDba/iA+aRUBKD3oA8X+OXhfR7kf2jo2lCzn6lVHSgDxUi4WJEucb14oAE7UATxMRmgCxEATigC2BLHGZLMBrheVT+8O9ACia4tbqHUNKvnt" +
    "v3iTy3CNhoXTkKD1GTQB+tn7LPxxsPjr8PbadpBH4h0SFYb+LPJVRhW/GgD2SKGCZPMuCN/fNAHgH7anxki+FPwbuLewvTDrviRTFpijgunR/pxQB+QcbC+kYXEpiVnaWSXvuPX9aAFkmSUhljCAcY" +
    "/rQAKfagB34UAKAT0oAUBhzQBKHEa7nBCnvigDqPB/hO48WNPFbfNImCiZ++KAOt0X4fanYeK7BYbg2btkjDY6dc0Aaeu/E/xz4U166s9K13zrW5AVmZc9KAOfufH+v61K6amBMjdWAoA4XURvvpXX" +
    "ABPQmgCvGQzbVOSPSgCSORCzJnletAEiyEdKALVvcNHMt0j4liBCj1B60APQxIJQV3Qsdxi/vt6/hQB7j+xv8AGFvhT8YrAaldm10TWnEOoz9QCchBj8qAP1e1AOs4kgw0UyCWNgeqNyD+VAH5d/8A" +
    "BSH4mX3i/wCNr+CoGA0/wvEvkYPGW64/SgD5M8oLb7Y2yx60APwBDGMc96ABO1AD6AHp2oAcY/NBUHDdqAJFhv40Ec7oU+tAHp3wR1LT9J1ya8uJyHhQuIwM78DNAHoFnq2k6zpmt/EOZXBDGKzi5H" +
    "PQ4oA7vwB8OPAXiPwda3XiWH7LeyFnJfqc80AeUfFrRvCHgG5aLRZVuN5wMc0AecaZ4W0/VtN1PWdWuvIbAMC5xmgDnIraC0SQ27b8HANACeWVVZGxl6AHp2oAli+9QBP/AA0AM864tHS/tWxLaOs6" +
    "j1280Afsv+yv46T4mfA3w14r1WdftM1v5T7jzlMCgD8aviN4v1Tx144v/Eesti6uwA5znpQBziqkJLLIWA60AJuLjcB8p6UAPTtQBJglS3ZetACowKh/4T0NAFqzs7u/uVsrGMPPJ0welAHqXgn9nf" +
    "WtUiGreIL0wW3YA5P5UAeneHfhro/w71WLWr3TYr61dTGpMgB545FAHK+JdXvNN1i90D+wY7DTI3E9mFbIl7mgDej+JlnrWhOpn8uVE2QoBtAwOaAPEtd1k6nPLPMWnCsRk8jNAGK+qz3e6ynzEkP8" +
    "IPBoAgV2TMUcXyH+KgBChX+Mkdh6UAOTtQBNCpYkgdKAJ9pxjFAEZjcMZP4QpU/Q0Aer/D79pr4k/DTwta+EPDVuz2Fnu8tt2M560AeMeI9A1XwvqUujeJtLn0/U7Y/vllUjcD060AUVjktUEmA6S0" +
    "AMKyIxVxgfwigBydqAJofLSQXUqlkjBBHqT0oAW3R8x210ioJwxTnpQB3Pws0NpbyG/MB8+1Y7QT9/6UAfTdhqSWGkRSyia3nfAKlCVoA4zx7qfhTUL2FrbxNOLuEZnhZSqhu2KAPNtc1O7aBhfB7q" +
    "5ziEjnIoA3PBnwZ+IXxD+yyDTm03SkYZkxjep60ARfHXRPBvgOeHwD4adZr/AGAzS+jfWgDxeEuieTMMyofmPrQBMG/KgBWOcUAKnagCxA20n3oAshcjNAEUjkEJnhqACJm2DaTigD9nP2zP2M/BXx" +
    "+8FXWueHNBh07xdpEDzRLGAv2xVGTk+3NAH4oahpdxo895pV6WV9OuHhmDDBVlODxQBSlRzKSrblIytAEYlRMbs/gKALFrbvf3cGmpKYxcyKnTkknigD6j+C/7ImgeOrrxU3jDxoLG+0G3SWC2Ubt+" +
    "5cjFAHefDX4EWFtPb3eoMotdOdyJnbZlQevvQBDe+Nf+Fu/Ey3+GPw/aOG2sJNlzdrEDtwcGgDL/AGm/g3qPgGW3a2tD4gSZVMl0ibPII9fWgDL8J+DrC70DRtV1C2SO5kkVXVjnAzQB9k6J4U0+y8" +
    "Ots1RU0yyszJuEe3nbk/WgD8vfizq2neIvHGtatb3B2QTtHHPnk4OKAOOVXjUI53MOS3rQBIpoAUnHHrQBIlAEikg7uw60AaELI8YKmgCrMf3y/Q0AT2SB7dWbg5NAH9GGszPYA3KAsqlYnA7oxwf0" +
    "oA/Fb/got8PNC+Hn7RmpXOhW6xaXrCLNHGowC5GW/WgD5SMkfzTupLynCr/doARC8eYPOVGJGMigD7N/Zb/ZPTxf4S1Dxz4kAvLrySdHRRwHx1/OgBJLrxD8Cm83XIJ01y6maOUMCRIhOFz9BQB5t8" +
    "Z/jX4vYTaFaXrRK6h42iOMA8t0oA91/YC8JDQ7DVPiTcab9suNQx5bkZII60AfTfxR8ZeALrwRqMfiG0ha7vF2KnBZW7UAfNHgv4a6hq2oWsGrM9to8M3nITxlc5oA9R/aW+Mdj4H+El9b6Fb+VAYB" +
    "b20mMGTjBoA/MaCykuop728kwbxmlx9eaAIUDModhx0H4UASAUAOLCMjIzmgCZA7jhaAFWFw4SRT83SgC7AI4jsIPNAFe7KLIGXqoOaAIrW5ZYQM0Af0gazMJ/NWyj85mGVTscdaAPyd/wCCp+iqni" +
    "Pw14hCE43qxx16cUAfAk6mTdeRNgORhaAJLxImBupI87sBeepoA/WX/gnx4y0TxR8GI/D9k62+q6FzdK3JAPQ0Abf7VS/Dq98J3+ta7a28txo8LZuuASxHGPXmgD8o4Yb3xlr9pplg7PcajeiG2zyX" +
    "Rmxz6cUAfrR8KPg/rHwX8AWvhy0aOZorLzHAO7DuuQPzoA4Xwz8BPE2r6kviz4l3DRWzzO8FsDu38/KMUAeqWHgo37p/alkLMwfLHar/ABJ2P5UAfDf/AAUA+Idpe+INO+Gfh6FRa6PzOB/ePrQB8n" +
    "yFpkgUOVEYwRQAMSD5YHyL90+tACqKAB1JK7RnFAFuCcRABloA0bK4hknVp4xsXvQBNdSQfaN8UQKDvQBk6i4YPKE2ovBNAEcEJWJcwyHPOVXIoA/ow8G34uNHF3Mu6Rgw9xQB8P8A/BR3wJB4m+Du" +
    "u+JIbffPoMiFcDkBjzQB+SCExRpFjIlA/A4oAlOHAt5eMdKAPZP2Yvj5rvwR+IVrf+e39jXbiC/TsVbjP4UAelftk/HTRPGmo2vg74e6i81rEBPeOp4k3ckH6ZoAyv2MPhOPiL48vfFvkbNN0hRjPR" +
    "Xx1H40AfpT4M0fxPJb2rtM8wQlZ95J+QdP0oA7NLeGS8kgKlyMeUp5UGgDD8Za/pXgjw9q/iW4kVr6wtnJUnjOOKAPxV+IHia+8b+N9Z8X6lOXuL+5cMv90A8UAYA46UAKTmgBydqAHjrQArUAXLZt" +
    "q/WgCyGDjAoAhuIiqkFNwZG498cUAfor+yR+y94S8ZfAnw94h8S2Ef2+6VmfeozjPFAH3h4A1ZVvbnSScmVCbZezGgDzv4l+D38bfDD4maPq1r8otnkIPPKjIoA/B2WJre5uoVTcYLqWNc9sGgBk8T" +
    "zL5jDa/pQAwthUPLEfKY/72e9AFy0jfAsLG2aS+eRY2fqzbuMUAfrP+yp8FbT4ffCzSoUjNtdX6ie+UDk55GTQB9G6ZDeTPNFaJ5ETqFyPagCC9uEs1j0i3G+WTO6cdUPagD5Q/b18cf8ACA/CSPw4" +
    "L3br3iMkKAeSooA/MK13JGYps+cDuc+uaAJD7UAIBigCRO1ADx1oAcVJ6CgCdA2zcP4etAFm0bcw6/TFAHc/DXwhe+PPGWk+FNIsjd3d9OhWPoCgPzc/SgD9g/C/h+38GeHdO8OaMAtvZ2yIVHAD4+" +
    "YfnQBuadez2F7HPbcSr0Pt3oA7axsjrGheIHEYaPVrGaJh6sVxQB/Px8U/COpeBPiV4k8ManAYnt72aRQRjIZsigDkjIScdaAJIopjKJIgDtBLUAfTH7B3wGuvi58Sx4r1KMNovh1sz7hxIxzj8qAP" +
    "1X8PaNd6PJJYxon2CDgE/wB3tigDUutUmV/I0KLIPDmgDI1CW00kG6Y+ZcSkGXP8PNAH5Wft5fEC88e/GC60aG63W2hbfKGemetAHzi23djHzADJ9aAEoAKAHp2oAkWgCRO1AFi0SBZ1vbpv3EHDr/" +
    "eJ6UAaY0/UGIeBAlzdfNZ56bBywP4UAfeX7BPwVeKGf4pa7ZeVbsNullhhtw+/j8aAPtBYXlBkHQkkUAARmYNE+JV+6vqO9AHQ+GPEbae82nNKfsjY8psdTnkUAfj3/wAFC5dOb9ovV5tNKkvt81UH" +
    "IPvQB82yqbcKZQfn5Xbz+dAG14R8J+I/GXiOx8L+GbJrrU9QcJFAv8SnqSe1AH62fAH4HzfAz4Z22k6Mw+33SB9TAPKsR09+aAPW9L/t64ito72cwwrkqe8vrmgDSk1CKBGOnOQV4Y4oA8++I3i+38" +
    "PeGNX1rUn8mG3t5C8vo2OKAPxz8V65d+JfEt94nu5GY39zICx7qG4oAyXQ+Zu4w3Q560AMb5DGGBzNnZjvQA7Y2M4oAVe1AEqIzcDH50AO3BCFYHPoBmgCdMwyRzSRiRc/6vP3vc0Ae3fAX4Ua58cf" +
    "G1j4PsoWTShIs1xqY+7aBTkpn36UAfq3o2h6foGj2nhvTYltbHTolijiQcZUYLfj1oAuPLPGdkKbkHQ0APSaO3kE7Al1BCigBI5ZtPaG8nUFZGPy+mTQB+fX7eH7K3iWDxPd/GzwU73lndJu1RANxh" +
    "6YwKAPi7wN4M8W+OtcXw54K0uW7vbttkluyZEXPXPagD9Hv2c/2PpPgJDbeNvEX/E01a9QMXxzAccj2xQB9ZaeLe10ceIZpd7THBhJ/pQBK97aswu/OEIK8Ie1AFRprD7BgXqb5GoA+YP27vGFp4P+" +
    "EV9p8N6rXWplUjUH1xQB+YzWl/awLHcMGjwHGPcUAQRPZ7gzRSt15wcCgCaBpRtubdQ8dtng9s0AOUpIv2hDzITuHpQAIuTQBK0ClkfeVdfuehoAnSeQnECKJu5bpQB0/wAMPhr4n+LfjK28GeC7GW" +
    "XVbtwJ5dp2Rx/xHPTpQB+tXwQ+CnhX4DeBofBuixC4uJEDalej7yyHqM/WgD0WOPyowgfeOzetAC0AG/y1LCLe/wDCKAARgyi7ml3lRxD2oAhvI4LyCaO7s1ngulMc9s4yrqfagDzjw/8ABX4ffC/X" +
    "pfFHgjwnEj3z75Y+MxMe4NAHrFrrCT2kiLCt7NcriXdwE9ABQBiWXh3VMs86EDdlYWOBigC5d6LZNIz3pxuABAPyp+NAHN6lptkt7bW1mpcuflG7g0Afnh+3Lqt94x+LGnfD2wEjmy/4+UydqH+Hmg" +
    "D581f4f694amifxCwTcMCNW3cdqAOk8F3Wg22p6fpvibRY4dOu22SXPBKknjigDD+LXg0eBPGlzaaWxbT9QVZLYf3lPPSgDjAVZgkSMA3TjqaALNtDJLN5KL8/oaAL/wDZk0hME8floOWkzyv09aAP" +
    "Svgn+zl43+O+vw6Lo+lTW+lwuPN1CQFAR+NAH6f/AAZ+B3gv4IaG+ieHbKM64yAT6ttyUI6gHvmgD0OB/s6SOsO8zjEyH+M/3qAEigS2iEKSlwDnJ7Z7UAOoAKACgBdy7GQ/ebpQAbE8oxTdaAMTVt" +
    "B1S9RZdG1UafLDyG/vH6UAYz/EzxB4MAsvizoMp0xvli1S2Bdj6fKKAN2DU7TxJpbT6bdRnRbjDxGSQLLcY7bTyKAOM+I/jCTwroNxqGn+G5Jb2GIrYQqSSzY4OaAPy5+IfxM8Ry+KdV1fWrMx+Jpp" +
    "CLq3dfmhX+HB70AJoeleIfEGkv4j1C4MsoG7ypDn+dAHNae8mr+J7XT7VWa+NyhWLGQAG5oA779qyW2vvEGgNpgSPULO2VbgA8A4HNAHixuIZUa5tdUSa8PBgIC5+nrQB1HgbwF4z+IOoRad4H0C+1" +
    "TV5GAa3aBkjX339KAPtz4IfsB6lDcW/iT4vXypc2+H/sdTkL7Z70AfZWh+H/DehaUNJ8O6NHp1tCoUxRLtdvxFAGlGz/Zo4yNsa52qfvD6mgAoAKACgAoAKABQDKmR0oAJAHudrdKAJobeOaVt4J8r" +
    "7vNAFW5nNvPtMccytwVmQSD8jQBkXngDw1M7eJDaOl5CCybHKop9lHFAHkHx68Va14f+F2o6/plyI72zB8mQrnbQB+c9tIfHurw+M/EyrdareuwmmxjfjpkUAa2tXE2n3Kw2bmKMjG1elAHIajeT+G" +
    "5ZNd0giG9Iz5oHINAHHaZrGpeLtekvdfu5LqaUgMzHtQB+jH7Kn7I/wI8deDh4g8S+DUur2zw8UnmEc+470AfVWi6HoXg6JNE8OaJYWVunyqYoFV8f7w5oA6FbeNYH1DLGe2GY2ZicUAMt2LabNrJx" +
    "9qH8Xb8qAIbdmns4ryQ5llzuPrQA6gAoAKAP/9k=";
  public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GAME_MENU");
  [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
  static Bitmap Round(int size) {
    Bitmap fit = new Bitmap(size, size), done = new Bitmap(size, size);
    using (Image photo = Image.FromStream(new MemoryStream(Convert.FromBase64String(Data)))) using (Graphics g = Graphics.FromImage(fit)) {
      g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.DrawImage(photo, new Rectangle(-1, -1, size + 2, size + 2)); }
    using (Graphics g = Graphics.FromImage(done)) using (TextureBrush t = new TextureBrush(fit, WrapMode.Clamp)) { g.SmoothingMode = SmoothingMode.AntiAlias; g.FillEllipse(t, 0, 0, size - 1, size - 1); }
    fit.Dispose(); return done;
  }
  public static Icon Window() { using (Bitmap b = Round(64)) return Icon.FromHandle(b.GetHicon()); }
  static byte[] IconFile() {
    int[] sizes = new int[] { 16, 24, 32, 48, 64, 96, 128, 256 }; List<byte[]> pics = new List<byte[]>();
    foreach (int s in sizes) using (Bitmap b = Round(s)) using (MemoryStream m = new MemoryStream()) { b.Save(m, System.Drawing.Imaging.ImageFormat.Png); pics.Add(m.ToArray()); }
    using (MemoryStream all = new MemoryStream()) using (BinaryWriter w = new BinaryWriter(all)) {
      w.Write((short)0); w.Write((short)1); w.Write((short)sizes.Length); int at = 6 + 16 * sizes.Length;
      for (int i = 0; i < sizes.Length; i++) {
        w.Write((byte)(sizes[i] % 256)); w.Write((byte)(sizes[i] % 256)); w.Write((short)0); w.Write((short)1); w.Write((short)32);
        w.Write(pics[i].Length); w.Write(at); at += pics[i].Length;
      }
      foreach (byte[] b in pics) w.Write(b);
      w.Flush(); return all.ToArray();
    }
  }
  // Opened from where it was saved: keeps a copy in the user's own app folder and puts one icon with the
  // picture on the desktop. Opened from that icon: nothing left to do.
  static bool Linked(string app) {
    try {
      object sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
      foreach (string f in Directory.GetFiles(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "*.lnk")) try {
        object l = sh.GetType().InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { f });
        if (string.Equals(l.GetType().InvokeMember("TargetPath", BindingFlags.GetProperty, null, l, null) as string, app, StringComparison.OrdinalIgnoreCase)) return true;
      } catch { }
    } catch { }
    return false;
  }
  public static void Settle(string self) {
    string app = Path.Combine(Dir, "GAME_MENU.bat"), pic = Path.Combine(Dir, "menu.ico");
    if (string.Equals(Path.GetFullPath(self), app, StringComparison.OrdinalIgnoreCase)) return;
    Directory.CreateDirectory(Dir); File.WriteAllBytes(pic, IconFile()); if (!File.Exists(app) || Newer.Of(File.ReadAllBytes(app)) <= Newer.Version) File.WriteAllBytes(app, File.ReadAllBytes(self));
    if (Linked(app)) return;   // he may have given the icon another name: no second one
    IShellLinkW l = (IShellLinkW)new ShellLink();
    l.SetPath(app); l.SetWorkingDirectory(Dir); l.SetIconLocation(pic, 0); l.SetDescription("GAME MENU");
    ((System.Runtime.InteropServices.ComTypes.IPersistFile)l).Save(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "\u0645\u0646\u064A\u0648 \u0627\u0644\u0623\u0644\u0639\u0627\u0628.lnk"), true);
  }
}

// ------------------------------------------------------------------ Windows calls
static class Win {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint PrivateExtractIcons(string file, int index, int cx, int cy, IntPtr[] icons, int[] ids, uint count, uint flags);
  [DllImport("user32.dll")] public static extern bool ReleaseCapture();
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int how);
  [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
  [StructLayout(LayoutKind.Sequential)] public struct Mem {
    public uint Size, Load; public ulong Total, Free, a, b, c, d, e; }
  [DllImport("kernel32.dll")] public static extern bool GlobalMemoryStatusEx(ref Mem m);

  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern int GetDeviceCaps(IntPtr dc, int what);
  // How many pictures a second the main screen shows; Windows says 0 or 1 when it does not know.
  public static int ScreenHz() {
    IntPtr dc = GetDC(IntPtr.Zero); int hz = GetDeviceCaps(dc, 116); ReleaseDC(IntPtr.Zero, dc);
    return hz < 30 ? 60 : hz == 59 ? 60 : hz == 119 ? 120 : hz == 143 ? 144 : hz == 239 ? 240 : hz;
  }
  public static string Nearest(int hz, params int[] offered) {
    int best = offered[0];
    foreach (int o in offered) if (Math.Abs(o - hz) < Math.Abs(best - hz)) best = o;
    return best.ToString();
  }
  public static string Tool(string exe) { return Path.Combine(Environment.SystemDirectory, exe); }
  // Runs a Windows command without a window and waits for it, at most so long.
  public static int Run(string exe, string args, int ms) {
    try {
      ProcessStartInfo i = new ProcessStartInfo(Tool(exe), args); i.UseShellExecute = false; i.CreateNoWindow = true;
      using (Process p = Process.Start(i)) return p.WaitForExit(ms) ? p.ExitCode : -1;
    } catch { return -1; }
  }
  // ---- programs in the way
  static Dictionary<string, bool> Running() {
    Dictionary<string, bool> d = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
    foreach (Process p in Process.GetProcesses()) { try { d[p.ProcessName] = true; } catch { } p.Dispose(); }
    return d;
  }
  // Closes the ones that are open, all in one go. Without force a program may still ask to save.
  public static void End(bool force, params string[] names) {
    Dictionary<string, bool> open = Running(); string args = force ? "/f" : "";
    foreach (string n in names) if (open.ContainsKey(n)) args += " /im \"" + n + ".exe\"";
    if (args.Length > 3) Run("taskkill.exe", args, 6000);
  }
  // Ends what was asked to close but stayed hidden. One that still shows a window may hold unsaved work, so it stays.
  public static void EndHidden(params string[] names) {
    foreach (string n in names) {
      Process[] all = Process.GetProcessesByName(n); bool seen = false;
      foreach (Process p in all) { try { if (p.MainWindowHandle != IntPtr.Zero) seen = true; } catch { } }
      if (!seen) foreach (Process p in all) { try { p.Kill(); } catch { } }
    }
  }
  // Helpers of Steam, Epic and cloud drives keep working, but the game goes first.
  public static void Quiet() {
    foreach (string n in new string[] { "steamwebhelper", "EpicWebHelper", "OneDrive", "GoogleDriveFS", "Dropbox" })
      foreach (Process p in Process.GetProcessesByName(n)) { try { p.PriorityClass = ProcessPriorityClass.BelowNormal; } catch { } }
  }

  // The aim dot lives in its own small process, so it stays when the menu closes.
  public static void StartDot(string self) {
    try {
      ProcessStartInfo i = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell\\v1.0\\powershell.exe"),
        "-NoProfile -Command \"$t=[IO.File]::ReadAllText($env:GM_SELF,[Text.Encoding]::UTF8); $p=$t.Split([string[]]@(('#=='+'PS==#'),('#=='+'CS==#')),[StringSplitOptions]::None); $GmCode=$p[2]; . ([ScriptBlock]::Create($p[1]))\"");
      i.UseShellExecute = false; i.CreateNoWindow = true; i.EnvironmentVariables["GM_SELF"] = self; i.EnvironmentVariables["GM_MODE"] = "aim"; Process.Start(i).Dispose();
    } catch { }
  }

  // For Honor can come from Steam, Ubisoft or Epic: whichever is on this PC. [0] = how to open it, [1] = its program, for the picture
  public static string[] Honor() {
    string[] honor = new string[2]; string dir = null;
    try {
      string steam = null; using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey("Software\\Valve\\Steam")) if (k != null) steam = k.GetValue("SteamPath") as string;
      if (steam != null) {
        steam = steam.Replace('/', '\\'); List<string> libs = new List<string>(); libs.Add(steam); string list = Path.Combine(steam, "steamapps\\libraryfolders.vdf");
        if (File.Exists(list)) foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(File.ReadAllText(list), "\"path\"\\s+\"([^\"]+)\"")) libs.Add(m.Groups[1].Value.Replace("\\\\", "\\"));
        foreach (string l in libs) { string card = Path.Combine(l, "steamapps\\appmanifest_304390.acf"); if (!File.Exists(card)) continue; honor[0] = "steam://rungameid/304390"; System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(File.ReadAllText(card), "\"installdir\"\\s+\"([^\"]+)\""); if (m.Success) dir = Path.Combine(Path.Combine(l, "steamapps\\common"), m.Groups[1].Value); break; }
      }
    } catch { }
    if (honor[0] == null) try {
      using (Microsoft.Win32.RegistryKey r = Microsoft.Win32.RegistryKey.OpenBaseKey(Microsoft.Win32.RegistryHive.LocalMachine, Microsoft.Win32.RegistryView.Registry32)) using (Microsoft.Win32.RegistryKey k = r.OpenSubKey("SOFTWARE\\Ubisoft\\Launcher\\Installs\\569")) if (k != null) { honor[0] = "uplay://launch/569/0"; dir = k.GetValue("InstallDir") as string; }
    } catch { }
    if (honor[0] == null) try {
      string items = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Epic\\EpicGamesLauncher\\Data\\Manifests");
      if (Directory.Exists(items)) foreach (string f in Directory.GetFiles(items, "*.item")) {
        string t = File.ReadAllText(f); if (!System.Text.RegularExpressions.Regex.IsMatch(t, "\"DisplayName\"\\s*:\\s*\"FOR HONOR", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) continue;
        string app = Part(t, "AppName"), space = Part(t, "CatalogNamespace"), item = Part(t, "CatalogItemId"); if (app == null) continue; honor[0] = "com.epicgames.launcher://apps/" + (space != null && item != null ? space + "%3A" + item + "%3A" : "") + app + "?action=launch&silent=true"; dir = Part(t, "InstallLocation"); break;
      }
    } catch { }
    try { if (dir != null) { string exe = Path.Combine(dir, "forhonor.exe"); if (File.Exists(exe)) honor[1] = exe; } } catch { }
    if (honor[1] == null) try {
      string steam = null; using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey("Software\\Valve\\Steam")) if (k != null) steam = k.GetValue("SteamPath") as string;
      if (steam != null) {
        string art = Path.Combine(steam.Replace('/', '\\'), "appcache\\librarycache"), own = Path.Combine(art, "304390"); string[] f = new string[0];
        if (Directory.Exists(own)) f = Directory.GetFiles(own, "library_600x900*.jpg", SearchOption.AllDirectories); if (f.Length == 0 && Directory.Exists(art)) f = Directory.GetFiles(art, "304390_library_600x900*.jpg"); if (f.Length > 0) honor[1] = f[0];
      }
    } catch { }
    return honor;
  }
  public static string Part(string text, string name) { System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(text, "\"" + name + "\"\\s*:\\s*\"([^\"]*)\""); return m.Success && m.Groups[1].Value.Length > 0 ? m.Groups[1].Value.Replace("\\\\", "\\") : null; }

  // ---- how many pictures a second the main screen shows
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Mode {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
    public short Spec, Driver, Size, Extra; public int Fields, X, Y, Turn, Fixed; public short Color, Duplex, YRes, TT, Collate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
    public short LogPixels; public int Bits, Width, Height, Flags, Hz, a, b, c, d, e, f, g, h;
  }
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettings(string device, int index, ref Mode m);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ChangeDisplaySettingsEx(string device, ref Mode m, IntPtr window, uint how, IntPtr more);
  static bool Read(int index, ref Mode m) { m = new Mode(); m.Size = (short)Marshal.SizeOf(typeof(Mode)); return EnumDisplaySettings(Screen.PrimaryScreen.DeviceName, index, ref m); }
  public static int Rate() { Mode m = new Mode(); return Read(-1, ref m) && m.Hz >= 30 ? m.Hz : 0; }
  // The fastest one Windows lists for this screen at the size it has now.
  public static List<int> Rates() {   // every speed this screen offers at the size it has now
    List<int> l = new List<int>(); Mode now = new Mode(), m = new Mode(); if (!Read(-1, ref now)) return l; for (int i = 0; i < 9999 && Read(i, ref m); i++) if (m.Width == now.Width && m.Height == now.Height && (m.Flags & 2) == 0 && m.Hz >= 50 && !l.Contains(m.Hz)) l.Add(m.Hz); l.Sort(); l.Reverse(); return l;
  }
  public static int BestRate() {
    Mode now = new Mode(), m = new Mode(); if (!Read(-1, ref now)) return 0;
    int best = now.Hz;
    for (int i = 0; i < 9999 && Read(i, ref m); i++)
      if (m.Width == now.Width && m.Height == now.Height && m.Bits == now.Bits && (m.Flags & 2) == 0 && m.Hz > best) best = m.Hz;
    return best;
  }
  // keep = false: only until the next restart or change. keep = true: Windows remembers it.
  public static bool SetRate(int hz, bool keep) {
    Mode m = new Mode(); string dev = Screen.PrimaryScreen.DeviceName;
    if (!Read(-1, ref m)) return false;
    m.Hz = hz; m.Fields = 0x5C0000;   // size, colours and speed
    if (ChangeDisplaySettingsEx(dev, ref m, IntPtr.Zero, 2, IntPtr.Zero) != 0) return false;   // 2 = only asks if it would work
    if (ChangeDisplaySettingsEx(dev, ref m, IntPtr.Zero, keep ? 1u : 0u, IntPtr.Zero) != 0) return false;
    Mode saved = new Mode();
    if (keep && Read(-2, ref saved) && saved.Hz != hz) ChangeDisplaySettingsEx(dev, ref m, IntPtr.Zero, 0x40000001u, IntPtr.Zero);
    return true;
  }

  // ---- the graphics card: false only when the one card found is the small one inside the processor
  static readonly System.Text.RegularExpressions.Regex Inside = new System.Text.RegularExpressions.Regex(
    "Intel(?!.*Arc)|Radeon\\s*(\\(TM\\))?\\s*((RX )?Vega \\d+ Graphics|R[2-7] Graphics|\\d{3}M|HD \\d{4}[DG]|Graphics)", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
  static readonly System.Text.RegularExpressions.Regex Maker = new System.Text.RegularExpressions.Regex("NVIDIA|GeForce|Quadro|Radeon|AMD|Arc", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
  public static bool RealCard(string[] names) {
    bool inside = false;
    foreach (string n in names) { if (Inside.IsMatch(n)) inside = true; else if (Maker.IsMatch(n)) return true; }
    return !inside;
  }
  public static bool HasRealCard() {
    List<string> names = new List<string>();
    try {
      using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey("SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}"))
        for (int i = 0; k != null && i < 16; i++) {
          using (Microsoft.Win32.RegistryKey c = k.OpenSubKey(i.ToString("0000"))) {
            string n = c == null ? null : c.GetValue("DriverDesc") as string; if (n != null) names.Add(n);
          }
        }
    } catch { return true; }
    return RealCard(names.ToArray());
  }
  public static bool DiskFull() {
    try { return new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)).AvailableFreeSpace < 10L * 1024 * 1024 * 1024; } catch { return false; }
  }
  public static Mem Memory() { Mem m = new Mem(); m.Size = (uint)Marshal.SizeOf(typeof(Mem)); GlobalMemoryStatusEx(ref m); return m; }

  // The picture Windows shows for a shortcut, read from the user's own PC.
  public static Icon IconOf(string shortcut, int size) {
    try {
      string file = null; int index = 0;
      if (shortcut == null) return null;
      if (shortcut.EndsWith(".jpg", StringComparison.OrdinalIgnoreCase)) {
        using (Image all = Image.FromFile(shortcut)) using (Bitmap b = new Bitmap(size, size, PixelFormat.Format32bppArgb)) {   // the middle of a tall picture
          int side = Math.Min(all.Width, all.Height); using (Graphics g = Graphics.FromImage(b)) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(all, new Rectangle(0, 0, size, size), new Rectangle((all.Width - side) / 2, (all.Height - side) / 4, side, side), GraphicsUnit.Pixel); }
          return Icon.FromHandle(b.GetHicon());
        }
      }
      if (shortcut.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) file = shortcut;
      else if (shortcut.EndsWith(".url", StringComparison.OrdinalIgnoreCase)) {
        foreach (string line in File.ReadAllLines(shortcut)) {
          if (line.StartsWith("IconFile=")) file = line.Substring(9).Trim();
          if (line.StartsWith("IconIndex=")) int.TryParse(line.Substring(10), out index);
        }
      } else {
        object sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        object link = sh.GetType().InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, sh, new object[] { shortcut });
        file = (string)link.GetType().InvokeMember("TargetPath", BindingFlags.GetProperty, null, link, null);
      }
      if (file == null || !File.Exists(file)) return null;
      IntPtr[] h = new IntPtr[1]; int[] id = new int[1];
      if (PrivateExtractIcons(file, index, size, size, h, id, 1, 0) == 0 || h[0] == IntPtr.Zero) return null;
      return Icon.FromHandle(h[0]);
    } catch { return null; }
  }
}


// ------------------------------------------------------------------ a picture that both drawing systems of Windows can use, so the storm costs little
class Slab : IDisposable {
  [StructLayout(LayoutKind.Sequential)] struct Info { public int Size, W, H; public short Planes, Bits; public int Comp, Image, Xp, Yp, Used, Important, Colors; }
  [StructLayout(LayoutKind.Sequential)] struct Mix { public byte Op, Flags, Alpha, Format; }
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr CreateDIBSection(IntPtr dc, ref Info i, uint use, out IntPtr bits, IntPtr section, uint off);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern bool BitBlt(IntPtr to, int x, int y, int w, int h, IntPtr from, int fx, int fy, uint op);
  [DllImport("gdi32.dll")] public static extern bool GdiFlush();
  [DllImport("msimg32.dll")] static extern bool AlphaBlend(IntPtr to, int x, int y, int w, int h, IntPtr from, int fx, int fy, int fw, int fh, Mix m);
  public readonly int W, H; public readonly IntPtr Dc, Bits; readonly IntPtr bmp, old; public readonly Bitmap Pic; public readonly Graphics G;
  public Slab(int w, int h) {
    W = w; H = h; Info i = new Info(); i.Size = 40; i.W = w; i.H = -h; i.Planes = 1; i.Bits = 32;
    Dc = CreateCompatibleDC(IntPtr.Zero); IntPtr b; bmp = CreateDIBSection(Dc, ref i, 0, out b, IntPtr.Zero, 0); Bits = b; old = SelectObject(Dc, bmp);
    Pic = new Bitmap(w, h, w * 4, PixelFormat.Format32bppPArgb, Bits); G = Graphics.FromImage(Pic); G.SmoothingMode = SmoothingMode.AntiAlias;
  }
  public void Copy(IntPtr to, int x, int y, int w, int h, int fx, int fy) { BitBlt(to, x, y, w, h, Dc, fx, fy, 0x00CC0020); }
  public void Over(IntPtr to, int x, int y, int w, int h, int fx, int fy, int alpha) {
    if (alpha <= 0) return; Mix m = new Mix(); m.Alpha = (byte)Math.Min(255, alpha); m.Format = 1; AlphaBlend(to, x, y, w, h, Dc, fx, fy, w, h, m);
  }
  public int[] Take() { G.Flush(); GdiFlush(); int[] a = new int[W * H]; Marshal.Copy(Bits, a, 0, a.Length); return a; }
  public void Put(int[] a) { Marshal.Copy(a, 0, Bits, a.Length); }
  public void Dispose() { G.Dispose(); Pic.Dispose(); SelectObject(Dc, old); DeleteObject(bmp); DeleteDC(Dc); }
}

// ------------------------------------------------------------------ the storm behind the menu
class Storm {
  const int N = 420; const float Slant = -0.16f;
  readonly int w, h, wide, cityH; readonly float k; readonly Random r = new Random(); readonly Slab sky, lit, glow, bolt, city;
  readonly float[] x = new float[N], y = new float[N], v = new float[N], len = new float[N]; readonly int[] tone = new int[N];
  readonly float[] sx = new float[40], sy = new float[40], svx = new float[40], svy = new float[40], life = new float[40]; int spark;
  double time, wait = 1.2, since = 99; int boltX;

  public Storm(int width, int height, float scale) {
    w = width; h = height; k = scale; wide = w * 3 / 2; cityH = (int)(230 * k);
    sky = new Slab(wide, h); lit = new Slab(wide, h); bolt = new Slab(w, h); glow = new Slab((int)(900 * k), (int)(620 * k)); city = new Slab(w, cityH);
    Clouds(); City();
    using (GraphicsPath p = new GraphicsPath()) {
      p.AddEllipse(0, 0, glow.W, glow.H);
      using (PathGradientBrush b = new PathGradientBrush(p)) { b.CenterColor = Color.FromArgb(230, 176, 190, 255); b.SurroundColors = new Color[] { Color.FromArgb(0, 90, 110, 220) }; b.FocusScales = new PointF(0.06f, 0.06f); glow.G.FillPath(b, p); }
    }
    for (int i = 0; i < N; i++) Fall(i, true);
  }

  // Heavy black clouds from soft random spots of five sizes; the second picture is the same sky lit from inside.
  void Clouds() {
    int cw = wide / 4 + 1, ch = h / 4 + 1; float[] n = new float[cw * ch]; float amp = 0.5f, sum = 0;
    for (int o = 0, step = 72; o < 5; o++, step /= 2, amp *= 0.55f) {
      int gw = cw / step + 3, gh = ch * 2 / step + 3; float[] g = new float[gw * gh]; for (int i = 0; i < g.Length; i++) g[i] = (float)r.NextDouble();
      sum += amp;
      for (int py = 0; py < ch; py++) { float fy = py * 2f / step; int y0 = (int)fy; fy -= y0; fy = fy * fy * (3 - 2 * fy);
        for (int px = 0; px < cw; px++) { float fx = px / (float)step; int x0 = (int)fx; fx -= x0; fx = fx * fx * (3 - 2 * fx);
          float a = g[y0 * gw + x0], b = g[y0 * gw + x0 + 1], c = g[(y0 + 1) * gw + x0], d = g[(y0 + 1) * gw + x0 + 1];
          n[py * cw + px] += amp * ((a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy); } }
    }
    int[] dark = new int[cw * ch], bright = new int[cw * ch];
    for (int py = 0; py < ch; py++) { float t = py / (float)ch, high = 1f - 0.72f * t;
      for (int px = 0; px < cw; px++) {
        float c = Math.Max(0, Math.Min(1, (n[py * cw + px] / sum - 0.30f) * 2.3f)); c = c * c * (3 - 2 * c);
        dark[py * cw + px] = Rgb(5 + c * high * 30, 7 + c * high * 36, 14 + c * high * 52);
        bright[py * cw + px] = Rgb(30 + c * high * 150, 36 + c * high * 158, 66 + c * high * 186);
      } }
    Stretch(dark, cw, ch, sky); Stretch(bright, cw, ch, lit);
  }
  static int Rgb(float a, float b, float c) { return unchecked((int)0xFF000000) | (int)Math.Min(255, a) << 16 | (int)Math.Min(255, b) << 8 | (int)Math.Min(255, c); }
  void Stretch(int[] small, int cw, int ch, Slab to) {
    using (Slab s = new Slab(cw, ch)) {
      s.Put(small); to.G.InterpolationMode = InterpolationMode.HighQualityBilinear; to.G.PixelOffsetMode = PixelOffsetMode.HighQuality;
      to.G.DrawImage(s.Pic, new Rectangle(-3, -3, to.W + 8, to.H + 8));
    }
    int[] a = to.Take();   // a little grain, so the dark does not turn into stripes
    for (int i = 0; i < a.Length; i++) { int g = r.Next(4) - 1, c = a[i]; a[i] = Rgb(Math.Max(0, (c >> 16 & 255) + g), Math.Max(0, (c >> 8 & 255) + g), Math.Max(0, (c & 255) + g)); }
    to.Put(a);
  }
  void City() {
    for (int row = 0; row < 2; row++) {
      int px = -r.Next(30); Color wall = row == 0 ? Color.FromArgb(255, 9, 13, 23) : Color.FromArgb(255, 3, 5, 10);
      using (SolidBrush b = new SolidBrush(wall)) while (px < w) {
        int bw = (int)(r.Next(46, 118) * k), bh = (int)((row == 0 ? r.Next(110, 225) : r.Next(46, 150)) * k), top = cityH - bh;
        city.G.SmoothingMode = SmoothingMode.None; city.G.FillRectangle(b, px, top, bw, bh);
        if (r.Next(3) == 0) city.G.FillRectangle(b, px + bw / 3, top - (int)(18 * k), Math.Max(2, (int)(3 * k)), (int)(18 * k));
        for (int wy = top + (int)(12 * k); wy < cityH - 4; wy += (int)(15 * k)) for (int wx = px + (int)(9 * k); wx < px + bw - (int)(10 * k); wx += (int)(13 * k))
          if (r.Next(100) < 7) using (SolidBrush l = new SolidBrush(Color.FromArgb(row == 0 ? 90 : 150, 255, 196, 110))) city.G.FillRectangle(l, wx, wy, Math.Max(2, (int)(4 * k)), Math.Max(3, (int)(6 * k)));
        px += bw + (row == 0 ? r.Next(-6, 8) : r.Next(4, 60));
      }
    }
  }

  void Fall(int i, bool anywhere) {
    int deep = i % 3;   // far, middle, near
    len[i] = (deep == 0 ? 11 : deep == 1 ? 19 : 32) * k * (0.8f + 0.5f * (float)r.NextDouble());
    v[i] = (deep == 0 ? 520 : deep == 1 ? 820 : 1250) * k * (0.9f + 0.25f * (float)r.NextDouble()); tone[i] = deep == 0 ? 46 : deep == 1 ? 84 : 132;
    x[i] = (float)(r.NextDouble() * (w - Slant * h)); y[i] = anywhere ? (float)(r.NextDouble() * h) : -len[i] * (float)r.NextDouble();
  }

  // ---- lightning
  public void Strike() {
    boltX = r.Next(w / 10, w * 9 / 10); since = 0; wait = 2.8 + r.NextDouble() * 3.8;
    bolt.G.CompositingMode = CompositingMode.SourceCopy; bolt.G.Clear(Color.Transparent); bolt.G.CompositingMode = CompositingMode.SourceOver;
    PointF[] main = Crooked(new PointF(boltX, -12), new PointF(boltX + r.Next(-170, 170) * k, h * (0.70f + 0.16f * (float)r.NextDouble())), 120 * k, 6);
    for (int i = 0; i < 5; i++) {
      PointF a = main[r.Next(main.Length / 8, main.Length * 3 / 4)]; float side = r.Next(2) == 0 ? -1 : 1;
      PointF[] arm = Crooked(a, new PointF(a.X + side * r.Next(70, 230) * k, a.Y + r.Next(60, 210) * k), 46 * k, 4); Glow(arm, 0.5f);
      if (i < 2) { PointF c = arm[arm.Length / 2]; Glow(Crooked(c, new PointF(c.X + side * r.Next(20, 90) * k, c.Y + r.Next(40, 120) * k), 22 * k, 3), 0.32f); }
    }
    Glow(main, 1f);
  }
  PointF[] Crooked(PointF a, PointF b, float sway, int times) {
    List<PointF> p = new List<PointF>(); p.Add(a); p.Add(b);
    for (int t = 0; t < times; t++, sway *= 0.53f) for (int i = p.Count - 1; i > 0; i--)
      p.Insert(i, new PointF((p[i].X + p[i - 1].X) / 2 + ((float)r.NextDouble() - 0.5f) * sway, (p[i].Y + p[i - 1].Y) / 2 + ((float)r.NextDouble() - 0.5f) * sway * 0.35f));
    return p.ToArray();
  }
  void Glow(PointF[] p, float s) {
    float[] wide = new float[] { 20, 10, 5, 2.2f }; int[] see = new int[] { 20, 44, 120, 255 };
    for (int i = 0; i < 4; i++) using (Pen pen = new Pen(i == 3 ? Color.FromArgb((int)(255 * Math.Min(1, s + 0.3f)), 250, 252, 255) : Color.FromArgb((int)(see[i] * Math.Min(1, s + 0.2f)), 150, 172, 255), Math.Max(1f, wide[i] * k * (i == 3 ? s * 0.7f + 0.3f : s)))) {
      pen.LineJoin = LineJoin.Round; bolt.G.DrawLines(pen, p); }
  }
  // Two quick blinks and a slow fade: never more than two in a second, so it stays easy on the eyes.
  float Light() { double t = since; return t < 0.07 ? 1f : t < 0.13 ? 0.32f : t < 0.21 ? 0.88f : t > 1.6 ? 0f : 0.88f * (float)Math.Exp(-(t - 0.21) / 0.19); }

  public void Paint(Slab f, double dt) {
    time += dt; since += dt; wait -= dt; if (wait <= 0) Strike();
    float light = Light(); int off = (int)((wide - w) * (0.5 - 0.5 * Math.Cos(time * 0.035)));
    sky.Copy(f.Dc, 0, 0, w, h, off, 0);
    if (light > 0.01f) {
      lit.Over(f.Dc, 0, 0, w, h, off, 0, (int)(light * 120));
      glow.Over(f.Dc, boltX - glow.W / 2, -glow.H / 3, glow.W, glow.H, 0, 0, (int)(light * 215));
      bolt.Over(f.Dc, 0, 0, w, h, 0, 0, (int)(Math.Min(1f, light * 1.3f) * 255));
    }
    city.Over(f.Dc, 0, h - cityH, w, cityH, 0, 0, 255); Slab.GdiFlush();
    float lift = 1f + light * 0.9f;
    for (int i = 0; i < N; i++) {
      y[i] += v[i] * (float)dt; x[i] += v[i] * Slant * (float)dt; if (y[i] - len[i] > h) Fall(i, false);
      int l = (int)len[i];
      for (int j = 0; j < l; j++) {
        int py = (int)y[i] - j; if (py < 0 || py >= h) continue;
        float fx = x[i] - j * Slant; int px = (int)Math.Floor(fx); float part = fx - px; int a = (int)(tone[i] * lift * (l - j) / l);
        if (px >= 0 && px < w) Add(f.Bits, (py * w + px) * 4, (int)(a * (1 - part))); if (px + 1 >= 0 && px + 1 < w) Add(f.Bits, (py * w + px + 1) * 4, (int)(a * part));
      }
    }
  }
  static void Add(IntPtr bits, int at, int a) {
    if (a <= 0) return; int c = Marshal.ReadInt32(bits, at);
    int rr = Math.Min(255, (c >> 16 & 255) + (a * 176 >> 8)), gg = Math.Min(255, (c >> 8 & 255) + (a * 200 >> 8)), bb = Math.Min(255, (c & 255) + (a * 244 >> 8));
    Marshal.WriteInt32(bits, at, unchecked((int)0xFF000000) | rr << 16 | gg << 8 | bb);
  }
  // Rain bursting on the top edges of the menu's plates.
  public void Splash(Slab f, List<Rectangle> plates, double dt) {
    Slab.GdiFlush(); int fresh = plates.Count == 0 ? 0 : 5;
    for (int n = 0; n < fresh; n++) {
      Rectangle p = plates[r.Next(plates.Count)]; int i = spark = (spark + 1) % 40; sx[i] = p.X + 16 * k + (float)r.NextDouble() * (p.Width - 32 * k); sy[i] = p.Y;
      svx[i] = ((float)r.NextDouble() - 0.5f) * 130 * k; svy[i] = -(40 + 90 * (float)r.NextDouble()) * k; life[i] = 0.24f;
    }
    int size = Math.Max(1, (int)Math.Round(1.4 * k));
    for (int i = 0; i < 40; i++) {
      if (life[i] <= 0) continue; life[i] -= (float)dt; svy[i] += 620 * k * (float)dt; sx[i] += svx[i] * (float)dt; sy[i] += svy[i] * (float)dt;
      int a = (int)(230 * Math.Max(0, life[i] / 0.24f));
      for (int q = 0; q < size * size + 1; q++) { int px = (int)sx[i] + q % (size + 1), py = (int)sy[i] + q / (size + 1); if (px >= 0 && px < w && py >= 0 && py < h) Add(f.Bits, (py * w + px) * 4, a); }
    }
  }
}

// ------------------------------------------------------------------ the games' own settings files: the same ones that their settings menus write
// Only on a press. Every old value is written down first, so it can go back exactly. Never used for ROB RUN.
static class Files {
  static string Folder(Environment.SpecialFolder f, params string[] more) { string p = Environment.GetFolderPath(f); foreach (string m in more) p = Path.Combine(p, m); return p; }
  public static string Of(string game) {
    if (game == "Fortnite") return Folder(Environment.SpecialFolder.LocalApplicationData, "FortniteGame", "Saved", "Config", "WindowsClient", "GameUserSettings.ini");
    if (game == "Rocket League") {   // Documents can be in OneDrive or not: the one that the game wrote last
      string tail = "My Games\\Rocket League\\TAGame\\Config\\TASystemSettings.ini", home = Environment.GetEnvironmentVariable("USERPROFILE") ?? "", drive = Environment.GetEnvironmentVariable("OneDrive") ?? Path.Combine(home, "OneDrive"), found = null; DateTime last = DateTime.MinValue;
      foreach (string d in new string[] { Folder(Environment.SpecialFolder.MyDocuments), Path.Combine(home, "Documents"), Path.Combine(drive, "Documents") }) { string x = Path.Combine(d, tail); if (File.Exists(x) && File.GetLastWriteTimeUtc(x) > last) { found = x; last = File.GetLastWriteTimeUtc(x); } }
      return found ?? Folder(Environment.SpecialFolder.MyDocuments, tail);
    }
    if (game == "Roblox") {
      string dir = Folder(Environment.SpecialFolder.LocalApplicationData, "Roblox"), best = null; DateTime when = DateTime.MinValue;
      if (Directory.Exists(dir)) foreach (string f in Directory.GetFiles(dir, "GlobalBasicSettings_*.xml"))
        if (System.Text.RegularExpressions.Regex.IsMatch(Path.GetFileName(f), "^GlobalBasicSettings_\\d+\\.xml$") && File.GetLastWriteTime(f) > when) { best = f; when = File.GetLastWriteTime(f); }
      return best ?? Path.Combine(dir, "GlobalBasicSettings_13.xml");
    }
    return null;
  }
  static string Undo(string game) { return Path.Combine(Badge.Dir, "undo_" + game.Replace(" ", "") + ".txt"); }
  public static bool CanUndo(string game) { return File.Exists(Undo(game)); }

  // The text and the way it was saved (some games write two bytes a letter).
  static string Load(string file, out Encoding how) {
    byte[] b = File.ReadAllBytes(file);
    if (b.Length > 1 && b[0] == 0xFF && b[1] == 0xFE) { how = new UnicodeEncoding(false, true); return how.GetString(b, 2, b.Length - 2); }
    if (b.Length > 1 && b[0] == 0xFE && b[1] == 0xFF) { how = new UnicodeEncoding(true, true); return how.GetString(b, 2, b.Length - 2); }
    if (b.Length > 2 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) { how = new UTF8Encoding(true); return how.GetString(b, 3, b.Length - 3); }
    how = new UTF8Encoding(false, true); try { return how.GetString(b); } catch { how = Encoding.GetEncoding(28591); return how.GetString(b); }   // 28591 keeps every byte as it is
  }
  static void Save(string file, string text, Encoding how) {
    byte[] a = how.GetPreamble(), b = how.GetBytes(text), all = new byte[a.Length + b.Length]; a.CopyTo(all, 0); b.CopyTo(all, a.Length);
    FileAttributes was = File.GetAttributes(file); bool locked = (was & FileAttributes.ReadOnly) != 0;
    if (locked) File.SetAttributes(file, was & ~FileAttributes.ReadOnly);
    try { File.WriteAllBytes(file, all); } finally { if (locked) File.SetAttributes(file, was); }
  }

  // ---- "[section] key=value" files. Null = the key is not there.
  static bool Find(List<string> l, string section, string key, out int line, out int end) {
    line = -1; end = -1; bool inside = false;
    for (int i = 0; i < l.Count; i++) {
      string t = l[i].Trim();
      if (t.StartsWith("[") && t.EndsWith("]")) { if (inside) break; inside = string.Equals(t.Substring(1, t.Length - 2), section, StringComparison.OrdinalIgnoreCase); if (inside) end = i + 1; continue; }
      if (!inside) continue;
      if (t.Length > 0) end = i + 1;
      int e = t.IndexOf('='); if (e > 0 && string.Equals(t.Substring(0, e).Trim(), key, StringComparison.OrdinalIgnoreCase)) line = i;   // the last one counts
    }
    return line >= 0;
  }
  static string Ini(string text, string section, string key, string value, bool set, int drop, bool add, out string old) {
    List<string> l = new List<string>(text.Split('\n')); int at, end; old = null; string cr = text.Contains("\r\n") ? "\r" : "";
    if (Find(l, section, key, out at, out end)) {
      string raw = l[at], tail = raw.EndsWith("\r") ? "\r" : ""; int e = raw.IndexOf('='); old = raw.Substring(e + 1).TrimEnd('\r').Trim();
      if (drop > 0) {
        l.RemoveAt(at);
        if (drop == 2 && !Find(l, section, key, out at, out end) && end > 0 && l[end - 1].Trim().StartsWith("[") && end >= 2 && l[end - 2].Trim().Length == 0) {   // the whole part was ours: heading and empty line go too
          l.RemoveRange(end - 2, 2); int z = l.Count - 1; if (z >= 0 && l[z].EndsWith("\r")) l[z] = l[z].TrimEnd('\r');
        }
      } else if (set) l[at] = raw.Substring(0, e + 1) + value + tail;
    } else if (set && drop == 0 && add) {
      if (end < 0) {
        bool open = l[l.Count - 1].Length > 0; if (open) l[l.Count - 1] += cr; int n = open ? l.Count : l.Count - 1;   // open = the file does not end with an empty line
        l.Insert(n, cr); l.Insert(n + 1, "[" + section + "]" + cr); l.Insert(n + 2, key + "=" + value + (open ? "" : cr));
      }
      else l.Insert(end, key + "=" + value + cr);
    }
    return string.Join("\n", l.ToArray());
  }
  // ---- Roblox: <int name="FramerateCap">144</int>
  static string Xml(string text, string tag, string key, string value, bool set, bool drop, out string old) {
    System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(text, "(<(token|int|bool|float) name=\"" + key + "\">)([^<]*)(</\\2>)"); old = m.Success ? m.Groups[3].Value : null;
    if (m.Success && drop) { int a = m.Index, b = a + m.Length; while (a > 0 && (text[a - 1] == ' ' || text[a - 1] == '\t')) a--; if (b < text.Length && text[b] == '\r') b++; if (b < text.Length && text[b] == '\n') b++; return text.Remove(a, b - a); }
    if (m.Success && set) return text.Substring(0, m.Groups[3].Index) + value + text.Substring(m.Groups[3].Index + m.Groups[3].Length);
    if (!m.Success && set && !drop) { int at = text.IndexOf("</Properties>"); if (at < 0) return text; while (at > 0 && (text[at - 1] == ' ' || text[at - 1] == '\t')) at--; return text.Insert(at, "\t\t\t<" + tag + " name=\"" + key + "\">" + value + "</" + tag + ">" + (text.Contains("\r\n") ? "\r\n" : "\n")); }
    return text;
  }
  static bool HasPart(string text, string section) { int a, b; Find(new List<string>(text.Split('\n')), section, "", out a, out b); return b >= 0; }
  static string One(string game, string text, string[] p, string value, bool set, int drop, out string old) {
    if (game == "Roblox") return Xml(text, p[0], p[1], value, set, drop > 0, out old);
    return Ini(text, p[0], p[1], value, set, drop, game == "Fortnite", out old);   // Fortnite leaves out what is at its default, so a missing line may be added
  }
  static bool Same(string a, string b) {
    if (a == null || b == null) return false; double x, y; System.Globalization.CultureInfo c = System.Globalization.CultureInfo.InvariantCulture;
    if (double.TryParse(a, System.Globalization.NumberStyles.Float, c, out x) && double.TryParse(b, System.Globalization.NumberStyles.Float, c, out y)) return Math.Abs(x - y) < 0.01;
    return string.Equals(a.Trim(), b.Trim(), StringComparison.OrdinalIgnoreCase);
  }

  // What does the game have now? False = its settings file is not on this PC.
  public static bool Read(Game g) {
    string file = Of(g.Name), text = null; Encoding how; try { if (file != null && File.Exists(file)) text = Load(file, out how); } catch { }
    if (g.Change != null) foreach (Row r in g.Change) {
      r.Now = -1; r.Raw = null; if (text == null) continue;
      for (int i = 0; i < r.Pick.Length && r.Now < 0; i++) {
        bool same = true; foreach (string s in r.Sets(i)) { string[] p = s.Split('|'); string old; if (p.Length > 3) continue; One(g.Name, text, p, null, false, 0, out old); if (!Same(old, p[2])) same = false; if (r.Raw == null) r.Raw = old; }   // the fourth word marks what is only written along
        if (same) r.Now = i;
      }
    }
    return text != null;
  }
  // "" = done, otherwise what is in the way: "open", "none" or "fail"
  public static string Write(Game g, List<string> sets) {
    string file = Of(g.Name); if (Process.GetProcessesByName(g.Exe).Length > 0) return "open"; if (file == null || !File.Exists(file)) return "none";
    try {
      Encoding how; string text = Load(file, out how), start = text; Dictionary<string, string> note = Notes(g.Name);
      foreach (string s in sets) {
        string[] p = s.Split('|'); string old, id = p[0] + "|" + p[1]; bool part = g.Name == "Roblox" || HasPart(text, p[0]); One(g.Name, text, p, null, false, 0, out old); if (Same(old, p[2])) continue;
        string next = One(g.Name, text, p, p[2], true, 0, out old);
        if (next != text && !note.ContainsKey(id)) note[id] = old != null ? "=" + old : part ? "-" : "--";   // - = the line was not there, -- = the whole part was not there
        text = next;
      }
      if (text != start) {
        Directory.CreateDirectory(Badge.Dir); List<string> l = new List<string>(); foreach (KeyValuePair<string, string> n in note) l.Add(n.Key + "|" + n.Value);
        File.WriteAllLines(Undo(g.Name), l.ToArray()); Save(file, text, how);
      }
      return "";
    } catch { return "fail"; }
  }
  static Dictionary<string, string> Notes(string game) {
    Dictionary<string, string> d = new Dictionary<string, string>();
    if (CanUndo(game)) foreach (string l in File.ReadAllLines(Undo(game))) { string[] p = l.Split(new char[] { '|' }, 3); if (p.Length == 3) d[p[0] + "|" + p[1]] = p[2]; }
    return d;
  }
  public static string Back(Game g) {
    string file = Of(g.Name); if (Process.GetProcessesByName(g.Exe).Length > 0) return "open"; if (file == null || !File.Exists(file)) return "none";
    try {
      Encoding how; string text = Load(file, out how);
      List<KeyValuePair<string, string>> l = new List<KeyValuePair<string, string>>(Notes(g.Name)); l.Reverse();   // last in, first out
      foreach (KeyValuePair<string, string> n in l) { string old; int drop = n.Value == "-" ? 1 : n.Value == "--" ? 2 : 0; text = One(g.Name, text, n.Key.Split('|'), drop > 0 ? null : n.Value.Substring(1), true, drop, out old); }
      Save(file, text, how); File.Delete(Undo(g.Name)); return "";
    } catch { return "fail"; }
  }
}

// ------------------------------------------------------------------ updates: the word at the top shows only when a newer menu is out, and only a press installs it
static class Newer {
  public const int Version = 13;
  public const string Feed = "https://raw.githubusercontent.com/odayraaad-ai/game-menu/main/";   // the folder on the internet with version.txt ("number sha256") and GAME_MENU.bat. Empty = not connected yet
  static byte[] Get(string name) {
    try { System.Net.ServicePointManager.SecurityProtocol |= (System.Net.SecurityProtocolType)3072; } catch { }
    using (System.Net.WebClient w = new System.Net.WebClient()) return w.DownloadData(Feed + name + "?t=" + DateTime.UtcNow.Ticks);
  }
  static int Newest(out string hash) {
    System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(Encoding.ASCII.GetString(Get("version.txt")), "^\\s*(\\d{1,6})\\s+([0-9a-fA-F]{64})\\s*$"); hash = m.Success ? m.Groups[2].Value : null; return m.Success ? int.Parse(m.Groups[1].Value) : 0;
  }
  public static int Check() { if (Feed.Length == 0) return -1; try { string h; int v = Newest(out h); return h == null ? -1 : v > Version ? 1 : 0; } catch { return -1; } }   // 1 = a newer one is out, 0 = this is the newest, -1 = could not look
  // The version written in a menu file, 0 = no menu, or one from before updates.
  public static int Of(byte[] b) { string t = Encoding.ASCII.GetString(b); if (!t.StartsWith("@echo off") || !t.Contains("title GAME MENU")) return 0; System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(t, "const int Version = (\\d+);"); return m.Success ? int.Parse(m.Groups[1].Value) : 0; }
  // Null = something went wrong and nothing was changed. Otherwise the new file, ready to open.
  public static string Install(string self) {
    try {
      string hash, app = Path.Combine(Badge.Dir, "GAME_MENU.bat"), had = ""; int v = Newest(out hash); if (v <= Version) return null; byte[] b = Get("GAME_MENU.bat");
      using (System.Security.Cryptography.SHA256 s = System.Security.Cryptography.SHA256.Create()) had = BitConverter.ToString(s.ComputeHash(b)).Replace("-", "");
      if (!string.Equals(had, hash, StringComparison.OrdinalIgnoreCase) || Of(b) != v) return null;
      Directory.CreateDirectory(Badge.Dir); File.WriteAllBytes(app, b);
      if (!string.Equals(Path.GetFullPath(self), app, StringComparison.OrdinalIgnoreCase)) try { File.WriteAllBytes(self, b); } catch { }   // the file it was opened from, so that the old one does not come back
      return app;
    } catch { return null; }
  }
}

// An own drawing for For Honor, for a PC where the game's own picture is not found: a steel helm before two swords, at sunset.
static class Knight {
  static Color C(int rgb) { return Color.FromArgb(255, rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255); }
  static LinearGradientBrush Mix(RectangleF r, float angle, float[] at, params int[] rgb) {
    LinearGradientBrush b = new LinearGradientBrush(r, Color.Black, Color.White, angle); ColorBlend m = new ColorBlend(); m.Positions = at; m.Colors = Array.ConvertAll<int, Color>(rgb, C); b.InterpolationColors = m; return b;
  }
  static GraphicsPath Curve(params float[] p) { GraphicsPath g = new GraphicsPath(); PointF[] q = new PointF[p.Length / 2]; for (int i = 0; i < q.Length; i++) q[i] = new PointF(p[2 * i], p[2 * i + 1]); g.AddBeziers(q); g.CloseFigure(); return g; }
  static PointF[] Poly(params float[] p) { PointF[] q = new PointF[p.Length / 2]; for (int i = 0; i < q.Length; i++) q[i] = new PointF(p[2 * i], p[2 * i + 1]); return q; }
  static PointF[] Flip(PointF[] p) { return Array.ConvertAll<PointF, PointF>(p, delegate(PointF a) { return new PointF(100 - a.X, a.Y); }); }

  public static Bitmap Draw(int size) {
    Bitmap pic = new Bitmap(size, size, PixelFormat.Format32bppArgb);
    using (Graphics g = Graphics.FromImage(pic)) {
      g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.ScaleTransform(size / 100f, size / 100f);
      // the sky, the sun and the hills
      using (GraphicsPath card = new GraphicsPath()) {
        card.AddRectangle(new RectangleF(-1, -1, 102, 102));
        using (Brush b = Mix(new RectangleF(-1, -1, 102, 102), 90, new float[] { 0, .4f, .68f, .88f, .92f, 1 }, 0x24103A, 0x9C1F3C, 0xF26A35, 0xFFC45E, 0x1A0C22, 0x1A0C22)) g.FillPath(b, card);
        using (GraphicsPath e = new GraphicsPath()) { e.AddEllipse(2, 14, 96, 96); using (PathGradientBrush b = new PathGradientBrush(e)) { b.CenterColor = Color.FromArgb(235, 255, 232, 160); b.SurroundColors = new Color[] { Color.FromArgb(0, 255, 160, 70) }; g.FillPath(b, card); } }
        using (GraphicsPath hill = Curve(-2, 86, 14, 76, 26, 80, 40, 88, 60, 92, 78, 74, 102, 82, 102, 90, 102, 96, 102, 104, 70, 104, 30, 104, -2, 104)) using (SolidBrush d = new SolidBrush(C(0x1A0C22))) g.FillPath(d, hill);
      }
      // the two swords
      for (int i = -1; i < 2; i += 2) {
        GraphicsState s = g.Save(); g.TranslateTransform(50, 56); g.RotateTransform(40 * i);
        using (SolidBrush l = new SolidBrush(C(0xF2F6FC)), d = new SolidBrush(C(0x93A1B7)), y = new SolidBrush(C(0xFFC94D)), n = new SolidBrush(C(0x5B2B1E))) using (Pen o = new Pen(C(0x1B1424), 1.6f)) {
          o.LineJoin = LineJoin.Round; PointF[] blade = Poly(-3.4f, 27, -3.4f, -46, 0, -55, 3.4f, -46, 3.4f, 27);
          g.DrawPolygon(o, blade); g.FillPolygon(l, Poly(-3.4f, 27, -3.4f, -46, 0, -55, 0, 27)); g.FillPolygon(d, Poly(3.4f, 27, 3.4f, -46, 0, -55, 0, 27));
          g.FillRectangle(n, -2.2f, 30, 4.4f, 11); g.DrawRectangle(o, -10, 26, 20, 5); g.FillRectangle(y, -10, 26, 20, 5); g.DrawEllipse(o, -3.6f, 40, 7.2f, 7.2f); g.FillEllipse(y, -3.6f, 40, 7.2f, 7.2f);
        }
        g.Restore(s);
      }
      // the feathers
      using (GraphicsPath f = Curve(46, 22, 40, 6, 54, -1, 68, 4, 82, 9, 89, 22, 86, 38, 80, 27, 72, 23, 64, 23, 58, 23, 54, 24, 46, 22)) using (Brush b = Mix(new RectangleF(40, 0, 50, 40), 35, new float[] { 0, .5f, 1 }, 0xFF6A55, 0xE02438, 0x7C0F2A)) using (Pen o = new Pen(C(0x2A0A18), 2)) { o.LineJoin = LineJoin.Round; g.DrawPath(o, f); g.FillPath(b, f); }
      using (Pen p = new Pen(Color.FromArgb(120, 255, 190, 170), 1.3f)) { p.StartCap = p.EndCap = LineCap.Round; g.DrawBezier(p, 51, 17, 54, 8, 64, 7, 74, 14); g.DrawBezier(p, 56, 19, 62, 13, 72, 14, 80, 22); }
      // the helm
      using (GraphicsPath h = Curve(50, 17, 63, 17, 70, 21, 71, 32, 72, 40, 73, 46, 73, 53, 73, 68, 63, 80, 50, 87, 37, 80, 27, 68, 27, 53, 27, 46, 28, 40, 29, 32, 30, 21, 37, 17, 50, 17)) {
        using (Pen o = new Pen(C(0x171420), 3.4f)) { o.LineJoin = LineJoin.Round; g.DrawPath(o, h); }
        using (Brush b = Mix(new RectangleF(26, 0, 48, 100), 0, new float[] { 0, .16f, .36f, .56f, .82f, 1 }, 0x414C5F, 0x8E9CB1, 0xF6FAFF, 0xBCC8D8, 0x6D7B90, 0x2E3748)) g.FillPath(b, h);
        using (Region was = g.Clip) {
          g.SetClip(h); using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(20, 55, 60, 34), Color.FromArgb(0, 20, 16, 34), Color.FromArgb(150, 20, 16, 34), 90f)) g.FillRectangle(b, 20, 56, 60, 32);
          using (Brush b = Mix(new RectangleF(26, 0, 48, 100), 0, new float[] { 0, .35f, .6f, 1 }, 0xA8651B, 0xFFE08A, 0xF0AE36, 0x7A4312)) g.FillPolygon(b, Poly(20, 34, 50, 45, 80, 34, 80, 43.5f, 50, 55.5f, 20, 43.5f));
          using (SolidBrush k = new SolidBrush(Color.FromArgb(70, 16, 12, 28))) { g.FillPolygon(k, Poly(20, 43.5f, 50, 55.5f, 80, 43.5f, 80, 46, 50, 58, 20, 46)); g.FillPolygon(k, Poly(50, 15, 80, 15, 80, 34, 50, 45)); g.FillPolygon(k, Poly(50, 58, 80, 46, 80, 92, 50, 92)); }
          g.Clip = was;
        }
        using (SolidBrush k = new SolidBrush(C(0x100C18))) {
          PointF[] eye = Poly(30, 48.5f, 46.5f, 56, 46.5f, 60.8f, 30, 55); g.FillPolygon(k, eye); g.FillPolygon(k, Flip(eye));
          foreach (PointF d in Poly(34.5f, 62, 39.5f, 65, 44.5f, 68)) { PointF[] slot = Poly(d.X - 1.2f, d.Y, d.X + 1.2f, d.Y + .8f, d.X + 1.2f, d.Y + 9, d.X - 1.2f, d.Y + 8.2f); g.FillPolygon(k, slot); g.FillPolygon(k, Flip(slot)); }
        }
        using (Pen p = new Pen(Color.FromArgb(150, 255, 255, 255), 1.4f)) { p.StartCap = p.EndCap = LineCap.Round; g.DrawBezier(p, 33, 34, 34, 25, 38, 21, 44, 20); }
      }
    }
    return pic;
  }
}

// ------------------------------------------------------------------ the window
public partial class MenuForm : Form {
  const int W = 1080, H = 788, TileW = 196, TileH = 496, TileY = 114, Top0 = 104, NewY = 112, CheckY = 716, PHome = 0, PGame = 1, PAim = 2, PTweak = 3;
  readonly string self, data = Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);
  readonly Game[] games = Game.All(GameAim.Dot.Running()); readonly Icon[] icons; readonly Slab frame, ui; readonly Storm storm; readonly Stopwatch clock = Stopwatch.StartNew(); double last, cost;
  readonly List<Btn> top = new List<Btn>(), home = new List<Btn>(), sheet = new List<Btn>(), aim = new List<Btn>(), tweaks = new List<Btn>(), asks = new List<Btn>(); readonly List<Rectangle> plates = new List<Rectangle>(), cards = new List<Rectangle>(), none = new List<Rectangle>();
  Btn tweakOn, tweakOff, newOn, newOff; readonly Btn potato, fix, unfix, dotOn, coverYes, coverNo; Btn over, held, focus; readonly List<Btn> arrows = new List<Btn>(); Btn renew; readonly Btn[] kindOn = new Btn[7], kindOff = new Btn[7]; bool latest, here;   // here = the game's settings file is on this PC
  int page; bool dirty = true, cover, quiet, plain; Game shown; string big = "", small = "", foot = ""; int dots; Icon coverIcon; Color coverColor = Look.Mint; bool coverBusy;
  string net = "...", check = ""; Color netColor = Look.Muted, checkColor = Look.Muted; int ram; volatile bool closing;
  readonly System.Windows.Forms.Timer beat = new System.Windows.Forms.Timer(), count = new System.Windows.Forms.Timer(), film = new System.Windows.Forms.Timer();
  readonly bool realCard = Win.HasRealCard(), diskFull = Win.DiskFull(), battery = (SystemInformation.PowerStatus.BatteryChargeStatus & BatteryChargeStatus.NoSystemBattery) == 0; int rate, faster, left, oldRate; bool trying; Action yes, no;   // faster = a higher speed this screen offers, or 0
  int[] dot = GameAim.Dot.Read(); bool dotLive; double dotSince = -99;   // the dot needs a moment to come up
  bool hello = true, struck; double born = -1, turned = -9;   // the greeting: born = when it began, turned = when it made room for the games

  public MenuForm(string selfPath) {
    self = selfPath; Rectangle area = Screen.PrimaryScreen.WorkingArea;
    using (Graphics g = Graphics.FromHwnd(IntPtr.Zero)) Look.K = Math.Min(g.DpiX / 96f * (float)Skin.Sizes[Skin.Now[3]], Math.Min(area.Width / (float)(W + Side), area.Height / (float)H));
    Text = "GAME MENU"; try { Icon = Badge.Window(); } catch { } FormBorderStyle = FormBorderStyle.None; AutoScaleMode = AutoScaleMode.None; KeyPreview = true; BackColor = Color.FromArgb(6, 9, 16);
    SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.Opaque, true);
    StartPosition = FormStartPosition.Manual; ClientSize = new Size(Look.S(W + Side), Look.S(H)); Location = new Point(area.X + (area.Width - Width) / 2, area.Y + (area.Height - Height) / 2);
    frame = new Slab(ClientSize.Width, ClientSize.Height); ui = new Slab(ClientSize.Width, ClientSize.Height); storm = new Storm(ClientSize.Width, ClientSize.Height, Look.K);
    icons = new Icon[games.Length]; for (int i = 0; i < games.Length; i++) { icons[i] = Win.IconOf(games[i].Shortcut(), Look.S(124)) ?? Win.IconOf(games[i].Picture, Look.S(124)); if (icons[i] == null && games[i].Name == "For Honor") try { using (Bitmap k = Knight.Draw(Look.S(124))) icons[i] = Icon.FromHandle(k.GetHicon()); } catch { } }

    Make(top, "\u00D7", Look.Grey, Look.White, 34, 24, 26, 52, 52, delegate { Close(); }).Name = "Close"; Make(top, "\u2013", Look.Grey, Look.White, 22, 84, 26, 52, 52, delegate { WindowState = FormWindowState.Minimized; }).Name = "Minimize"; foreach (Btn b in top) b.Arabic = false;
    renew = Make(home, "\u062A\u062D\u062F\u064A\u062B", Look.Amber, Look.Ink, 34, W / 2 - 210, 626, 420, 74, delegate { Renew(); }); renew.Name = "Update"; renew.Show = false;
    BuildSide(); sizeWas = Skin.Now[3]; BuildTools(); Dress();
    for (int i = 0; i < games.Length; i++) {
      Game g = games[i]; int x = TileX(i);
      Make(home, "\u0627\u0644\u0639\u0628", Look.Mint, Look.Ink, 34, x + 14, TileY + 298, TileW - 28, 94, delegate { Launch(g); }).Name = "Play " + g.Name;
      Make(home, "\u0627\u0644\u0625\u0639\u062F\u0627\u062F\u0627\u062A", Look.Grey, Look.White, 23, x + 14, TileY + 406, TileW - 28, 72, delegate { ShowSheet(g); }).Name = "Settings " + g.Name;
    }
    for (int i = 0; i < 7; i++) { int n = i; Pair(i, Look.Coral, delegate { Choose(n); }, delegate { Tweak(Kinds[n] + "-off"); }, out kindOn[i], out kindOff[i]); }
    Pair(7, Look.Coral, delegate { if (Has("NEW_TWEAK")) TryRate(delegate { Hide(true); }); else Tweak("new-on"); }, delegate { Tweak("new-off"); }, out newOn, out newOff);
    Pair(8, Look.Amber, delegate { Tweak("on"); }, delegate { Tweak("off"); }, out tweakOn, out tweakOff);

    for (int i = 0; i < 9; i++) { int n = i; Btn less = Make(sheet, "", Look.Grey, Look.White, 20, 0, 0, 1, 1, delegate { Step(n, -1); }), more = Make(sheet, "", Look.Grey, Look.White, 20, 0, 0, 1, 1, delegate { Step(n, 1); }); less.Art = more.Art = DrawArrow; arrows.Add(less); arrows.Add(more); }
    fix = Make(sheet, "", Look.Coral, Look.Ink, 28, 792, 300, 248, 76, delegate { All(false); });
    potato = Make(sheet, "", Look.Amber, Look.Ink, 23, 792, 388, 248, 56, delegate { if (shown.Change != null) All(true); else { plain = !plain; ShowSheet(shown); } });
    Make(sheet, "\u0627\u0644\u0639\u0628", Look.Mint, Look.Ink, 32, 792, 456, 248, 84, delegate { Launch(shown); });
    unfix = Make(sheet, "\u0631\u062C\u0651\u0639 \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u064A", Look.Grey, Look.White, 22, 792, 552, 248, 56, delegate { Unfix(); });
    Make(sheet, "\u0631\u062C\u0648\u0639", Look.Grey, Look.White, 23, 792, 640, 248, 60, delegate { page = PHome; Speak(); });

    for (int i = 0; i < GameAim.Dot.Shapes; i++) { int n = i; Btn b = Make(aim, "", Look.Grey, Look.White, 20, 444 + i % 6 * 103, 140 + i / 6 * 84, 97, 78, delegate { dot[0] = n; Pick(); }); b.Name = "Shape " + (i + 1); b.Art = DrawShape; }
    for (int i = 0; i < GameAim.Dot.Colors.Length; i++) { int n = i; Btn b = Make(aim, "", Look.Grey, Look.White, 20, 444 + i * 108, 436, 72, 72, delegate { dot[1] = n; Pick(); }); b.Name = "Colour " + (i + 1); b.Art = DrawColour; }
    string[] sizes = new string[] { "\u0635\u063A\u064A\u0631", "\u0648\u0633\u0637", "\u0643\u0628\u064A\u0631" };
    for (int i = 0; i < 3; i++) { int n = i; Make(aim, sizes[i], Look.Grey, Look.White, 23, 444 + i * 208, 556, 196, 60, delegate { dot[2] = n; Pick(); }); }
    dotOn = Make(aim, "", Look.Mint, Look.Ink, 32, 24, 572, 400, 120, delegate { dot[3] = dotLive ? 0 : 1; Pick(); });

    coverYes = Make(asks, "", Look.Mint, Look.Ink, 26, 560, 516, 300, 76, delegate { Action a = yes; if (a != null) a(); }); coverNo = Make(asks, "", Look.Grey, Look.White, 26, 220, 516, 300, 76, delegate { Action a = no; if (a != null) a(); else Hide(true); });

    for (int i = 0; i < games.Length; i++) plates.Add(Look.R(TileX(i), TileY, TileW, TileH)); for (int i = 0; i < 9; i++) cards.Add(Tile(i));
    beat.Interval = 450; beat.Tick += delegate { dots = (dots + 1) % 4; if (cover && coverBusy) dirty = true; bool live = GameAim.Dot.Running(); if (live != dotLive && (live ? dot[3] == 1 : clock.Elapsed.TotalSeconds > dotSince + 9)) { dotLive = live; Speeds(); dirty = true; } }; beat.Start();
    count.Interval = 1000; count.Tick += delegate { if (--left > 0) { small = LeftText(); dirty = true; } else { Action a = no; if (a != null) a(); } };
    film.Interval = 30; film.Tick += delegate { Film(); };
    dotLive = GameAim.Dot.Running(); RefreshTweak(); DotButtons(); Judge(Win.Memory()); Film(); film.Start();
    Shown += delegate { IntPtr con = Win.GetConsoleWindow(); if (con != IntPtr.Zero) Win.ShowWindow(con, 0); Activate(); Watch(); News(); Helper(); try { Badge.Settle(self); } catch { } };
    FormClosed += delegate { closing = true; Quit(); film.Stop(); if (trying) Win.SetRate(oldRate, false); };
  }
  static int TileX(int i) { return W - 24 - TileW - i * (TileW + 13); }   // first game on the right
  Btn Make(List<Btn> to, string text, Color fill, Color ink, int px, int x, int y, int w, int h, Action act) { Btn b = new Btn(); b.Text = text; b.Fill = fill; b.Ink = ink; b.Px = px; b.R = Look.R(x, y, w, h); b.Do = act; to.Add(b); return b; }

  // ---------------------------------------------------------------- pressing
  internal List<Btn> Active() { List<Btn> a = new List<Btn>(); if (hello) return a; if (cover) a.AddRange(asks); else { a.AddRange(top); a.AddRange(page == PHome ? home : page == PGame ? sheet : page == PTweak ? tweaks : page == PTool ? hub : page == PSub ? sub : aim); } return a.FindAll(delegate(Btn b) { return b.Show; }); }
  Btn At(Point p) { foreach (Btn b in Active()) if (b.R.Contains(p)) return b; return null; }
  void Over(Btn b) { if (b == over) return; over = b; Cursor = b != null && b.On ? Cursors.Hand : Cursors.Default; dirty = true; }
  protected override void OnMouseMove(MouseEventArgs e) { Over(At(e.Location)); base.OnMouseMove(e); }
  protected override void OnMouseLeave(EventArgs e) { Over(null); base.OnMouseLeave(e); }
  protected override void OnMouseDown(MouseEventArgs e) {
    base.OnMouseDown(e); if (e.Button != MouseButtons.Left) return; if (hello) { Welcome(); return; } focus = null; held = At(e.Location); dirty = true;
    if (held == null) { Win.ReleaseCapture(); Win.SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero); }   // anywhere else moves the window
  }
  protected override void OnMouseUp(MouseEventArgs e) { base.OnMouseUp(e); Btn b = held; held = null; dirty = true; if (b != null && b == At(e.Location) && b.On && b.Do != null) b.Do(); }
  protected override bool ProcessDialogKey(Keys k) {
    if (hello) { Welcome(); return true; }
    if (k == Keys.Tab || k == (Keys.Tab | Keys.Shift)) { List<Btn> a = Active(); if (a.Count > 0) { int i = a.IndexOf(focus); focus = a[(i + (k == Keys.Tab ? 1 : a.Count - 1) + (i < 0 && k != Keys.Tab ? 1 : 0)) % a.Count]; dirty = true; } return true; }
    if (k == Keys.Enter || k == Keys.Space) { if (focus != null && Active().Contains(focus) && focus.On) focus.Do(); return true; }
    if (k == Keys.Escape && !coverBusy && !trying) { if (cover) { Action a = no; if (a != null) a(); else Hide(true); } else if (page == PSub) sub[0].Do(); else if (page != PHome) { page = PHome; Speak(); } return true; }
    return base.ProcessDialogKey(k);
  }
  void News() { Thread t = new Thread(delegate() { while (!closing) { int n = Newer.Check(); if (n >= 0) Later(delegate { renew.Show = n == 1; latest = n == 0; dirty = true; }); if (n == 1) return; for (int i = 0; i < 1200 && !closing; i++) Thread.Sleep(500); } }); t.IsBackground = true; t.Start(); }
  void Renew() {
    Cover("\u0646\u062D\u062F\u0651\u062B \u0627\u0644\u0645\u0646\u064A\u0648", "\u0644\u062D\u0638\u0629", true, Look.Amber, null, null, null, null);
    Thread t = new Thread(delegate() {
      string app = Newer.Install(self); Later(delegate {
        if (app == null) { Cover("\u0645\u0627 \u062A\u062D\u062F\u0651\u062B", "\u0634\u064A\u0643 \u0639\u0644\u0649 \u0627\u0644\u0646\u062A \u0648\u062C\u0631\u0651\u0628 \u0645\u0631\u0629 \u062B\u0627\u0646\u064A\u0629", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); return; }
        try { ProcessStartInfo i = new ProcessStartInfo(app); i.UseShellExecute = true; Process.Start(i); } catch { } Close();
      });
    });
    t.IsBackground = true; t.Start();
  }
  void Speak() { over = held = focus = null; dirty = true; }
  void Welcome() { hello = false; turned = clock.Elapsed.TotalSeconds; Speak(); }
  void Hide(bool all) { cover = false; Speak(); }

  // Screen readers and helpers find every button by its name.
  protected override AccessibleObject CreateAccessibilityInstance() { return new Whole(this); }
  class Whole : ControlAccessibleObject {
    readonly MenuForm f; public Whole(MenuForm form) : base(form) { f = form; }
    public override int GetChildCount() { return f.Active().Count; }
    public override AccessibleObject GetChild(int i) { List<Btn> a = f.Active(); return i >= 0 && i < a.Count ? new Key(f, a[i], this) : null; }
    public override AccessibleObject HitTest(int x, int y) { Btn b = f.At(f.PointToClient(new Point(x, y))); return b == null ? this : (AccessibleObject)new Key(f, b, this); }
  }
  class Key : AccessibleObject {
    readonly MenuForm f; readonly Btn b; readonly AccessibleObject up; public Key(MenuForm form, Btn btn, AccessibleObject parent) { f = form; b = btn; up = parent; }
    public override string Name { get { return b.Name ?? b.Text; } set { } }
    public override AccessibleRole Role { get { return AccessibleRole.PushButton; } }
    public override AccessibleObject Parent { get { return up; } }
    public override Rectangle Bounds { get { return f.RectangleToScreen(b.R); } }
    public override AccessibleStates State { get { return b.On ? AccessibleStates.Focusable : AccessibleStates.Unavailable; } }
    public override string DefaultAction { get { return "Press"; } }
    public override void DoDefaultAction() { if (b.On && b.Do != null) f.Later(b.Do); }
  }

  // ---------------------------------------------------------------- drawing
  protected override void OnPaintBackground(PaintEventArgs e) { }
  protected override void OnPaint(PaintEventArgs e) { Throw(e.Graphics); }
  void Throw(Graphics g) { IntPtr dc = g.GetHdc(); frame.Copy(dc, 0, 0, frame.W, frame.H, 0, 0); g.ReleaseHdc(dc); }
  void Film() {
    if (WindowState == FormWindowState.Minimized) { last = clock.Elapsed.TotalSeconds; return; }
    double now = clock.Elapsed.TotalSeconds, dt = Math.Min(0.1, now - last); last = now;
    double t = 0;
    if (hello) {
      if (born < 0 && IsHandleCreated && Visible) born = now; if (born >= 0) t = now - born;
      if (t > 0.45 && !struck) { struck = true; storm.Strike(); } if (t > HelloEnd) Welcome();
    }
    if (dirty) { dirty = false; Page(); }
    storm.Paint(frame, dt); if (tint != null) tint.Over(frame.Dc, 0, 0, frame.W, frame.H, 0, 0, 255); if (hello) BlendHello(t); else ui.Over(frame.Dc, 0, 0, frame.W, frame.H, 0, 0, (int)(255 * Math.Max(0, Math.Min(1, (now - turned) / 0.35)))); storm.Splash(frame, cover || hello ? none : page == PHome ? plates : page == PTweak ? cards : none, dt); Slab.GdiFlush(); Shine(); Slab.GdiFlush();
    if (IsHandleCreated) using (Graphics g = CreateGraphics()) Throw(g);
    cost = cost * 0.95 + (clock.Elapsed.TotalSeconds - now) * 0.05; int want = quiet ? 220 : cost > 0.022 ? 62 : 30; if (film.Interval != want) film.Interval = want;   // a slow PC gets fewer pictures, and a starting game nearly none
  }
  void Page() {
    Graphics g = ui.G; g.CompositingMode = CompositingMode.SourceCopy; g.Clear(Color.Transparent); g.CompositingMode = CompositingMode.SourceOver; g.SmoothingMode = SmoothingMode.AntiAlias;
    if (hello) DrawHello(g); else if (cover) DrawCover(g);
    else {
      DrawSideBack(g); Pill(g, 146, "\u0627\u0644\u0646\u062A: " + net, netColor, 180); Pill(g, 334, "\u0627\u0644\u0631\u0627\u0645: " + (ram > 0 ? ram + "%" : "..."), ram >= 85 ? Look.Coral : ram >= 70 ? Look.Amber : Look.Mint, 122);
      if (page == PHome) DrawHome(g); else if (page == PGame) DrawSheet(g); else if (page == PTweak) DrawTweaks(g); else if (page == PTool) DrawHub(g); else if (page == PSub) DrawSub(g); else DrawAim(g);
    }
    foreach (Btn b in Active()) b.Draw(g, b == over && b.On, b == held && b == over, b == focus);
    g.Flush(); Slab.GdiFlush();
  }
  static void Pill(Graphics g, int x, string text, Color c, int w) { Look.Glass(g, Look.R(x, 26, w, 52), 14); Look.Disc(g, Look.R(x + w - 28, 43, 18, 18), c); Look.Text(g, text, 19, Look.R(x + 6, 26, w - 40, 52), Look.White, Look.End, true); }
  void DrawPicture(Graphics g, Game game, Rectangle r) {
    Icon icon = icons[Array.IndexOf(games, game)]; if (icon != null) { using (Bitmap b = icon.ToBitmap()) g.DrawImage(b, r); return; }
    Look.Disc(g, r, Color.FromArgb(200, 8, 12, 22)); Look.Text(g, game.Name.Substring(0, 1), 46, r, Look.White, Look.Mid, false);
  }
  // A plate whose top glows in the game's own colour.
  void Plate(Graphics g, Game game, Rectangle r, int head) {
    Look.Glass(g, r, 20); Rectangle h = new Rectangle(r.X, r.Y, r.Width, Look.S(head)); Region was = g.Clip;
    using (GraphicsPath p = Look.Round(new RectangleF(r.X, r.Y, r.Width - 1, r.Height - 1), Look.S(20))) using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(h.X, h.Y - 1, h.Width, h.Height + 2), Color.FromArgb(235, game.Color), Color.FromArgb(70, game.Color), LinearGradientMode.Vertical)) { g.SetClip(h); g.FillPath(b, p); g.Clip = was; }
  }
  void Foot(Graphics g) { Look.Glass(g, Look.R(24, CheckY, W - 48, 48), 14); Look.Disc(g, Look.R(W - 24 - 40, CheckY + 15, 18, 18), checkColor); Look.Text(g, "\u0641\u062D\u0635 \u0627\u0644\u062C\u0647\u0627\u0632: " + check, 20, Look.R(240, CheckY, W - 248 - 72, 48), Look.White, Look.End, true); }
  void DrawHome(Graphics g) {
    for (int i = 0; i < games.Length; i++) {
      int x = TileX(i); Plate(g, games[i], Look.R(x, TileY, TileW, TileH), 208); DrawPicture(g, games[i], Look.R(x + (TileW - 124) / 2, TileY + 42, 124, 124)); Look.Text(g, games[i].Name, 25, Look.R(x + 8, TileY + 222, TileW - 16, 56), Look.White, Look.Mid, false);
    }
    Foot(g);
  }
  // ---- the tweaks
  static readonly string[] Kinds = { "lap", "wlp", "low", "ram", "cpu", "mid", "top" },
    KindNames = { "\u0644\u0627\u0628\u062A\u0648\u0628", "\u0644\u0627\u0628\u062A\u0648\u0628 \u0636\u0639\u064A\u0641", "\u0628\u064A\u0633\u064A \u0636\u0639\u064A\u0641 \u0643\u062B\u064A\u0631", "\u0628\u064A\u0633\u064A \u0631\u0627\u0645\u0647 \u0642\u0644\u064A\u0644", "\u0628\u064A\u0633\u064A \u0645\u0639\u0627\u0644\u062C\u0647 \u0636\u0639\u064A\u0641", "\u0628\u064A\u0633\u064A \u0648\u0633\u0637", "\u0628\u064A\u0633\u064A \u0642\u0648\u064A", "\u062A\u0648\u064A\u0643 \u062C\u062F\u064A\u062F", "\u062A\u0648\u064A\u0643 \u0627\u0644\u0643\u0645\u0628\u064A\u0648\u062A\u0631" },
    KindDoes = { "\u0623\u0633\u0631\u0639 \u0648\u0647\u0648 \u0639\u0644\u0649 \u0627\u0644\u0634\u0627\u062D\u0646", "\u0642\u0648\u064A\u060C \u0648\u064A\u0641\u0636\u0651\u064A \u0627\u0644\u0631\u0627\u0645 \u0628\u0639\u062F", "\u064A\u0648\u0642\u0641 \u0643\u0644 \u0634\u064A \u064A\u0633\u062D\u0628", "\u0642\u0648\u064A\u060C \u064A\u0641\u0636\u0651\u064A \u0627\u0644\u0631\u0627\u0645 \u0644\u0644\u0639\u0628\u0629", "\u0642\u0648\u064A\u060C \u064A\u0631\u064A\u0651\u062D \u0627\u0644\u0645\u0639\u0627\u0644\u062C \u0644\u0644\u0639\u0628\u0629", "\u064A\u0648\u0642\u0641 \u0627\u0644\u0628\u0631\u0627\u0645\u062C \u0627\u0644\u0632\u0627\u064A\u062F\u0629", "\u064A\u0641\u062A\u062D \u0642\u0648\u0629 \u0627\u0644\u0643\u0631\u062A \u0648\u0627\u0644\u0646\u062A", "\u0648\u064A\u0631\u0641\u0639 \u0633\u0631\u0639\u0629 \u0627\u0644\u0634\u0627\u0634\u0629", "\u0623\u0639\u0644\u0649 \u0633\u0631\u0639\u0629 \u0644\u0644\u062C\u0647\u0627\u0632" };
  static readonly Color[] KindColors = { Color.FromArgb(0x5B, 0xB8, 0xF5), Color.FromArgb(0xFF, 0x7A, 0x59), Color.FromArgb(0xFF, 0x7A, 0x59), Color.FromArgb(0xFF, 0x7A, 0x59), Color.FromArgb(0xFF, 0x7A, 0x59), Color.FromArgb(0xFF, 0xC9, 0x4D), Color.FromArgb(0x6F, 0xE0, 0xA8), Color.FromArgb(0xB4, 0xA6, 0xFF), Color.FromArgb(0xB4, 0xA6, 0xFF) };
  static Rectangle Tile(int i) { return Look.R(W - 24 - 334 - i % 3 * 349, NewY + i / 3 * 200, 334, 190); }   // three in a row, the first on the right
  void Pair(int i, Color c, Action on, Action off, out Btn a, out Btn b) {
    int x = W - 24 - 334 - i % 3 * 349, y = NewY + i / 3 * 200 + 120; a = Make(tweaks, "", c, Look.Ink, 24, x + 122, y, 198, 56, on); b = Make(tweaks, "\u0631\u062C\u0651\u0639", Look.Grey, Look.White, 20, x + 14, y, 98, 56, off);
  }
  static string Kind(string mode) { int i = Array.IndexOf(Kinds, mode.Split('-')[0]); return i < 0 ? "" : KindNames[i]; }
  // Which of the four this PC is, from its battery, memory, processor and graphics card.
  int Mine() {
    double gb = Win.Memory().Total / 1073741824.0; int threads = Environment.ProcessorCount; bool little = gb < 9, slow = threads <= 4;
    if (battery) return little || slow ? 1 : 0;
    return !realCard || little && slow ? 2 : little ? 3 : slow ? 4 : gb > 24 && threads >= 12 ? 6 : 5;
  }
  void Choose(int i) {
    if (Has("KIND_" + Kinds[i].ToUpper())) { TryRate(delegate { Hide(true); }); return; }
    if (i < 2 && !battery) { Cover("\u0647\u0630\u0627 \u0644\u0644\u0627\u0628\u062A\u0648\u0628 \u0628\u0633", "\u062C\u0647\u0627\u0632\u0643 \u0643\u0645\u0628\u064A\u0648\u062A\u0631 \u0645\u0643\u062A\u0628\u064A\u060C \u0627\u062E\u062A\u0631 \u0648\u0627\u062D\u062F \u0645\u0646 \u0627\u0644\u0628\u0627\u0642\u064A", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); return; }
    int fit = Mine(); if (i == 6 && fit > 0 && fit < 5) { Cover("\u0647\u0630\u0627 \u0644\u0644\u062C\u0647\u0627\u0632 \u0627\u0644\u0642\u0648\u064A", "\u062C\u0647\u0627\u0632\u0643 \u0623\u0646\u0633\u0628 \u0644\u0647 \u00AB" + KindNames[fit] + "\u00BB", false, Look.Coral, null, "\u0634\u063A\u0651\u0644\u0647 \u0643\u0630\u0627", delegate { Tweak("top-on"); }, "\u0631\u062C\u0648\u0639"); return; }
    Tweak(Kinds[i] + "-on");
  }
  // After a tweak for this kind of PC: the games' own settings too, if he wants. What it changed goes back with the tweak.
  string GamesNote() { return Path.Combine(Badge.Dir, "kind_games.txt"); }
  void AskGames(bool weak, Action then) {
    Cover("\u0646\u0636\u0628\u0637 \u0625\u0639\u062F\u0627\u062F\u0627\u062A \u0623\u0644\u0639\u0627\u0628\u0643 \u0628\u0639\u062F\u061F", weak ? "\u0641\u0648\u0631\u062A \u0646\u0627\u064A\u062A \u0648\u0631\u0648\u0643\u064A\u062A \u0644\u064A\u0642 \u0648\u0631\u0648\u0628\u0644\u0648\u0643\u0633 \u0639\u0644\u0649 \u0648\u0636\u0639 \u0627\u0644\u0628\u0637\u0627\u0637\u0633" : "\u0641\u0648\u0631\u062A \u0646\u0627\u064A\u062A \u0648\u0631\u0648\u0643\u064A\u062A \u0644\u064A\u0642 \u0648\u0631\u0648\u0628\u0644\u0648\u0643\u0633 \u0639\u0644\u0649 \u0623\u062D\u0633\u0646 \u0634\u064A", false, Look.Mint, null, "\u0627\u0636\u0628\u0637\u0647\u0627", delegate {
      List<string> done = new List<string>(); string open = "";
      foreach (Game g in games) if (g.Change != null) {
        bool had = Files.CanUndo(g.Name); List<string> s = new List<string>(); foreach (Row r in g.Change) s.AddRange(r.Sets(weak ? r.Weak : r.Best)); string what = Files.Write(g, s);
        if (what == "open") open += (open.Length > 0 ? " \u0648 " : "") + g.Name; if (what == "" && !had && Files.CanUndo(g.Name)) done.Add(g.Name);
      }
      try { if (done.Count > 0) File.WriteAllLines(GamesNote(), done.ToArray()); } catch { }
      if (open.Length > 0) Cover("\u0645\u0627 \u0636\u0628\u0637\u0646\u0627 " + open, "\u0645\u0641\u062A\u0648\u062D\u0629 \u0627\u0644\u062D\u064A\u0646. \u0633\u0643\u0651\u0631\u0647\u0627 \u0648\u0627\u0636\u0628\u0637\u0647\u0627 \u0645\u0646 \u0627\u0644\u0625\u0639\u062F\u0627\u062F\u0627\u062A", false, Look.Amber, null, "\u0643\u0645\u0651\u0644", then, null); else then();
    }, "\u0644\u0627"); no = then;
  }
  void GamesBack() { try { if (!File.Exists(GamesNote())) return; foreach (string n in File.ReadAllLines(GamesNote())) foreach (Game g in games) if (g.Name == n) Files.Back(g); File.Delete(GamesNote()); } catch { } }
  void DrawKind(Graphics g, Rectangle r, int i) {   // a laptop, memory, a processor, lightning, or a gauge that shows how strong
    Color c = KindColors[i]; float u = Look.K, x = r.X + r.Width / 2f, y = r.Y + r.Height / 2f;
    using (Pen p = new Pen(c, 4.5f * u)) using (SolidBrush b = new SolidBrush(c)) {
      p.StartCap = p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round;
      if (i < 2) { using (GraphicsPath q = Look.Round(new RectangleF(x - 27 * u, y - 24 * u, 54 * u, 36 * u), 6 * u)) g.DrawPath(p, q); g.DrawLine(p, x - 37 * u, y + 22 * u, x + 37 * u, y + 22 * u); return; }
      if (i == 3) { g.DrawRectangle(p, x - 34 * u, y - 16 * u, 68 * u, 28 * u); for (int k = 0; k < 3; k++) g.FillRectangle(b, x - 25 * u + k * 19 * u, y - 8 * u, 12 * u, 12 * u); for (int k = 0; k < 6; k++) g.DrawLine(p, x - 28 * u + k * 11.2f * u, y + 14 * u, x - 28 * u + k * 11.2f * u, y + 21 * u); return; }
      if (i == 4) { g.DrawRectangle(p, x - 20 * u, y - 20 * u, 40 * u, 40 * u); g.FillRectangle(b, x - 9 * u, y - 9 * u, 18 * u, 18 * u); for (int k = -1; k < 2; k++) { float d = k * 12 * u; g.DrawLine(p, x + d, y - 22 * u, x + d, y - 30 * u); g.DrawLine(p, x + d, y + 22 * u, x + d, y + 30 * u); g.DrawLine(p, x - 22 * u, y + d, x - 30 * u, y + d); g.DrawLine(p, x + 22 * u, y + d, x + 30 * u, y + d); } return; }
      if (i > 6) { g.FillPolygon(b, new PointF[] { new PointF(x + 6 * u, y - 30 * u), new PointF(x - 18 * u, y + 5 * u), new PointF(x - 2 * u, y + 5 * u), new PointF(x - 8 * u, y + 30 * u), new PointF(x + 18 * u, y - 7 * u), new PointF(x + 2 * u, y - 7 * u) }); return; }
      using (Pen dim = new Pen(Color.FromArgb(70, 255, 255, 255), 8 * u)) { dim.StartCap = dim.EndCap = LineCap.Round; g.DrawArc(dim, x - 32 * u, y - 20 * u, 64 * u, 64 * u, 180, 180); }
      p.Width = 8 * u; int turn = i == 2 ? 34 : i == 5 ? 90 : 158; g.DrawArc(p, x - 32 * u, y - 20 * u, 64 * u, 64 * u, 180, turn); p.Width = 4.5f * u; double a = Math.PI * (180 + turn) / 180; p.Color = Look.White;
      g.DrawLine(p, x, y + 12 * u, x + (float)(Math.Cos(a) * 21 * u), y + 12 * u + (float)(Math.Sin(a) * 21 * u)); b.Color = Look.White; g.FillEllipse(b, x - 5 * u, y + 7 * u, 10 * u, 10 * u);
    }
  }
  void DrawTweaks(Graphics g) {
    int mine = Mine();
    for (int i = 0; i < 9; i++) {
      Rectangle r = Tile(i), t; Func<int, int, int, int, Rectangle> at = delegate(int x, int y, int w, int h) { return new Rectangle(r.X + Look.S(x), r.Y + Look.S(y), Look.S(w), Look.S(h)); };
      Look.Fill(g, r, 18, Color.FromArgb(185, 12, 18, 36)); Look.Line(g, r, 18, i == mine ? KindColors[i] : Color.FromArgb(70, 255, 255, 255), Math.Max(1f, (i == mine ? 3f : 1f) * Look.K));
      DrawKind(g, at(14, 10, 88, i == mine ? 76 : 100), i); Look.Text(g, KindNames[i], 27, at(106, 14, 214, 46), Look.White, Look.End, true); Look.Text(g, KindDoes[i], 19, at(106, 64, 214, 36), Color.FromArgb(0xDD, 0xE4, 0xFF), Look.End, true);
      if (i == mine) { t = at(8, 88, 100, 25); Look.Fill(g, t, 12, KindColors[i]); Look.Text(g, "\u0646\u0641\u0633 \u062C\u0647\u0627\u0632\u0643", 15, t, Look.Ink, Look.Mid, true); }
    }
    Foot(g);
  }
  // ---- the start: his words, his Discord name and the pictures of the games, one after the other
  const double HelloEnd = 5.2;
  Rectangle HelloPart(int i) { int was = Look.Ox; Look.Ox = Side / 2; try { return HelloIn(i); } finally { Look.Ox = was; } }
  Rectangle HelloIn(int i) {
    if (i == 0) return Look.R(0, 88, W, 178); if (i == 1) return Look.R(0, 266, W, 104); if (i == 2) return Look.R(W / 2 - 190, 388, 380, 78);
    int n = games.Length, all = n * 152 + (n - 1) * 16; return Look.R((W + all) / 2 - 152 - (i - 3) * 168, 514, 152, 152);
  }
  void DrawHello(Graphics g) {
    Look.Ox = Side / 2; try { DrawHelloIn(g); } finally { Look.Ox = Side; }
  }
  void DrawHelloIn(Graphics g) {
    Glow(g, "\u0646\u0648\u0631\u062A", 124, 88, 178, Look.White); Glow(g, "\u0644\u0627 \u062A\u0646\u0633\u0649 \u0627\u0644\u0635\u0644\u0627\u0629 \u0639\u0644\u0649 \u0627\u0644\u0646\u0628\u064A", 64, 266, 104, Look.Amber);
    Rectangle c = HelloPart(2); Look.Fill(g, c, 39, Color.FromArgb(240, 84, 98, 236)); Look.Line(g, c, 39, Color.FromArgb(190, 206, 214, 255), Math.Max(1f, 2f * Look.K)); Look.Text(g, "Discord:  8go6", 34, c, Look.White, Look.Mid, false);
    for (int i = 0; i < games.Length; i++) {
      Rectangle r = HelloPart(3 + i), pic = r; pic.Inflate(-Look.S(14), -Look.S(14)); Look.Fill(g, r, 26, Color.FromArgb(205, 9, 14, 26)); DrawPicture(g, games[i], pic); Look.Line(g, r, 26, Color.FromArgb(235, games[i].Color), Math.Max(1f, 3f * Look.K));
    }
  }
  static void Glow(Graphics g, string s, int px, int y, int h, Color c) {
    for (int i = 0; i < 12; i++) { double a = i * Math.PI / 6, d = i % 2 == 0 ? 6 : 3; Look.Text(g, s, px, Look.R(20 + Math.Cos(a) * d, y + 8 + Math.Sin(a) * d, W - 40, h - 16), Color.FromArgb(24, 40, 60, 150), Look.Mid, true); }
    Look.Text(g, s, px, Look.R(20, y + 8, W - 40, h - 16), c, Look.Mid, true);
  }
  void BlendHello(double t) {
    double gone = Math.Max(0, Math.Min(1, 1 - (t - HelloEnd + 0.35) / 0.35));
    for (int i = 0; i < 3 + games.Length; i++) {
      double p = Math.Max(0, Math.Min(1, (t - (i < 3 ? 0.45 + i * 0.4 : 1.6 + (i - 3) * 0.14)) / 0.4)), soft = 1 - (1 - p) * (1 - p) * (1 - p); Rectangle r = HelloPart(i);
      ui.Over(frame.Dc, r.X, r.Y + Look.S((1 - soft) * 26), r.Width, r.Height, r.X, r.Y, (int)(255 * soft * gone));
    }
  }
  Rectangle Line(int i, int n) { int step = n > 8 ? 68 : 76; return Look.R(24, Top0 + i * step, 728, step - 10); }
  static Rectangle Box(Rectangle row, int from, int to) { return new Rectangle(row.X + Look.S(from), row.Y + Look.S(6), Look.S(to - from), row.Height - Look.S(12)); }
  void DrawArrow(Graphics g, Btn b) {   // the arrows left and right of what the game has now
    int i = arrows.IndexOf(b); bool more = i % 2 == 1; if (shown.Change == null) return; Row r = shown.Change[i / 2]; if (r.Pick.Length < 2) return; float x = more ? b.R.Right - Look.S(27) : b.R.X + Look.S(27), y = b.R.Y + b.R.Height / 2f, u = Look.K * (more ? 1 : -1);
    using (Pen p = new Pen(r.Now >= 0 && (r.Now == r.Best || r.Now == r.Weak) ? Look.Ink : Look.White, 4.6f * Look.K)) { p.StartCap = p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round; g.DrawLines(p, new PointF[] { new PointF(x - 5 * u, y - 10 * Look.K), new PointF(x + 5 * u, y), new PointF(x - 5 * u, y + 10 * Look.K) }); }
  }
  void DrawSheet(Graphics g) {
    if (shown.Change != null) for (int i = 0; i < shown.Change.Length; i++) {
      Row r = shown.Change[i]; Rectangle l = Line(i, shown.Change.Length), v = Box(l, 420, 720); Look.Glass(g, l, 14); Look.Text(g, r.Name, 27, new Rectangle(l.X + Look.S(22), l.Y, Look.S(384), l.Height), Look.White, Look.Start, false);
      int at = here ? r.Now : r.Best; double num; string word = at >= 0 ? r.Word(at) : r.Raw == null ? "..." : r.Else ?? (double.TryParse(r.Raw, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out num) ? num.ToString("0.##", System.Globalization.CultureInfo.InvariantCulture) : r.Raw); bool best = here && at >= 0 && at == r.Best, weak = here && at >= 0 && at == r.Weak;
      Look.Fill(g, v, 11, best ? Look.Mint : weak ? Look.Amber : here ? Color.FromArgb(255, 72, 90, 126) : Look.Grey); Look.Text(g, word, 24, new Rectangle(v.X + Look.S(52), v.Y, v.Width - Look.S(104), v.Height), best || weak ? Look.Ink : Look.White, Look.Mid, false);
    }
    Row[] rows = plain ? shown.Potato : shown.Rows; if (shown.Change == null) for (int i = 0; i < rows.Length; i++) {
      Row r = rows[i]; Rectangle l = Line(i, rows.Length), m = new Rectangle(l.X + Look.S(16), l.Y + (l.Height - Look.S(42)) / 2, Look.S(42), Look.S(42)), v = Box(l, 524, 716); Look.Glass(g, l, 14); Look.Disc(g, m, Look.White); Look.Text(g, (i + 1).ToString(), 24, m, Look.Ink, Look.Mid, false);
      Look.Text(g, r.Name, 28, new Rectangle(l.X + Look.S(76), l.Y, Look.S(436), l.Height), Look.White, Look.Start, false); Look.Fill(g, v, 10, Look.Tone(r.Tone)); Look.Text(g, r.Value, 24, v, Look.Ink, Look.Mid, false);
    }
    Plate(g, shown, Look.R(776, Top0, 280, 610), 132); DrawPicture(g, shown, Look.R(870, Top0 + 20, 92, 92)); Look.Text(g, shown.Name, 28, Look.R(784, Top0 + 138, 264, 46), Look.White, Look.Mid, false);
    if (!fix.Show) {
      Look.Text(g, "\u0633\u0648\u0651\u0647\u0627 \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629 \u0645\u0646:", 20, Look.R(784, 288, 264, 34), Look.Muted, Look.Mid, true); Look.Fill(g, Look.R(792, 326, 248, 52), 12, Color.FromArgb(200, 4, 7, 14)); Look.Text(g, string.Join("  \u203A  ", shown.Path), 20, Look.R(792, 325, 248, 52), Look.White, Look.Mid, false);
    }
    Look.Glass(g, Look.R(24, CheckY + 12, W - 48, 48), 14); Look.Text(g, foot, 20, Look.R(40, CheckY + 12, W - 80, 48), Look.White, Look.Mid, true);
  }
  static void Tick(Graphics g, Rectangle r, Color c) { using (Pen p = new Pen(c, r.Width * .13f)) { p.StartCap = p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round; g.DrawLines(p, new PointF[] { new PointF(r.X + r.Width * .27f, r.Y + r.Height * .53f), new PointF(r.X + r.Width * .43f, r.Y + r.Height * .69f), new PointF(r.X + r.Width * .74f, r.Y + r.Height * .34f) }); } }

  // ---- aim dots
  void DrawAim(Graphics g) {
    Rectangle v = Look.R(24, Top0, 400, 452);   // a wall and a floor, light and dark, to see how the dot stands out
    using (GraphicsPath p = Look.Round(new RectangleF(v.X, v.Y, v.Width - 1, v.Height - 1), Look.S(20))) {
      Region was = g.Clip; g.SetClip(p);
      using (LinearGradientBrush b = new LinearGradientBrush(v, Color.FromArgb(255, 122, 146, 172), Color.FromArgb(255, 206, 190, 160), LinearGradientMode.Vertical)) g.FillRectangle(b, v);
      using (SolidBrush b = new SolidBrush(Color.FromArgb(255, 88, 78, 66))) g.FillRectangle(b, v.X, v.Y + v.Height * 62 / 100, v.Width, v.Height);
      using (SolidBrush b = new SolidBrush(Color.FromArgb(255, 52, 58, 70))) { g.FillRectangle(b, v.X, v.Y + v.Height * 24 / 100, v.Width * 30 / 100, v.Height * 38 / 100); g.FillRectangle(b, v.X + v.Width * 66 / 100, v.Y + v.Height * 10 / 100, v.Width * 34 / 100, v.Height * 52 / 100); }
      g.Clip = was;
    }
    Look.Line(g, v, 20, Look.Edge, Math.Max(1f, 2f * Look.K)); GameAim.Dot.Draw(g, dot[0], GameAim.Dot.Colors[dot[1]], (dot[2] == 0 ? 3.4f : dot[2] == 1 ? 5f : 6.8f) * Look.K, v.X + v.Width / 2, v.Y + v.Height / 2); g.SmoothingMode = SmoothingMode.AntiAlias;
    Look.Text(g, "\u0627\u0644\u0634\u0643\u0644", 24, Look.R(444, Top0 - 4, 612, 38), Look.White, Look.End, true); Look.Text(g, "\u0627\u0644\u0644\u0648\u0646", 24, Look.R(444, 396, 612, 38), Look.White, Look.End, true); Look.Text(g, "\u0627\u0644\u062D\u062C\u0645", 24, Look.R(444, 516, 612, 38), Look.White, Look.End, true);
    Look.Glass(g, Look.R(444, 632, 612, 60), 14); Look.Text(g, "\u0645\u0627 \u0637\u0644\u0639\u062A \u0641\u064A \u0627\u0644\u0644\u0639\u0628\u0629\u061F \u062E\u0644\u0647\u0627 Borderless \u0628\u062F\u0644 Fullscreen", 20, Look.R(460, 632, 580, 60), Look.White, Look.Mid, true);
    Look.Glass(g, Look.R(24, CheckY - 8, W - 48, 48), 14); Look.Text(g, "\u0641\u064A \u0631\u0648\u0628 \u0631\u0627\u0646\u060C \u0627\u0644\u0645\u0633\u0645\u0648\u062D \u0628\u0627\u0644\u0627\u0633\u0645 \u0647\u0648 Crosshair X. \u0647\u0630\u064A \u0645\u0648 \u0645\u0630\u0643\u0648\u0631\u0629", 20, Look.R(40, CheckY - 8, W - 80, 48), Look.Amber, Look.Mid, true);
  }
  void DrawShape(Graphics g, Btn b) {
    int i = int.Parse(b.Name.Substring(6)) - 1; bool on = dot[0] == i; Look.Glass(g, b.R, 14); if (on) Look.Line(g, b.R, 14, Look.Mint, Math.Max(2f, 4f * Look.K));
    GameAim.Dot.Draw(g, i, GameAim.Dot.Colors[dot[1]], 2.3f * Look.K, b.R.X + b.R.Width / 2, b.R.Y + b.R.Height / 2); g.SmoothingMode = SmoothingMode.AntiAlias;
  }
  void DrawColour(Graphics g, Btn b) {
    int i = int.Parse(b.Name.Substring(7)) - 1; Rectangle r = b.R; if (dot[1] == i) { Look.Disc(g, r, Look.White); r.Inflate(-Look.S(5), -Look.S(5)); Look.Disc(g, r, Look.Ink); r.Inflate(-Look.S(4), -Look.S(4)); } else r.Inflate(-Look.S(9), -Look.S(9));
    Look.Disc(g, r, GameAim.Dot.Colors[i]);
  }
  void Pick() {
    GameAim.Dot.Write(dot); bool live = GameAim.Dot.Running();
    if (dot[3] == 1 && !live) { Win.StartDot(self); dotLive = true; dotSince = clock.Elapsed.TotalSeconds; } else if (dot[3] == 0) dotLive = false;
    DotButtons(); Speeds(); dirty = true;
  }
  void DotButtons() { dotOn.Text = dotLive ? "\u0634\u064A\u0644\u0647\u0627 \u0645\u0646 \u0627\u0644\u0634\u0627\u0634\u0629" : "\u062D\u0637\u0647\u0627 \u0639\u0644\u0649 \u0627\u0644\u0634\u0627\u0634\u0629"; dotOn.Fill = dotLive ? Look.Coral : Look.Mint; foreach (Btn b in aim) if (b.Px == 23 && b.R.Y == Look.S(556)) { bool on = Array.IndexOf(new string[] { "\u0635\u063A\u064A\u0631", "\u0648\u0633\u0637", "\u0643\u0628\u064A\u0631" }, b.Text) == dot[2]; b.Fill = on ? Look.White : Look.Grey; b.Ink = on ? Look.Ink : Look.White; } }

  void Sign(Graphics g, Rectangle r) {
    Func<double, double, PointF> at = delegate(double x, double y) { return new PointF((float)(r.X + r.Width * x), (float)(r.Y + r.Height * y)); };
    if (coverBusy) { using (SolidBrush b = new SolidBrush(Look.Ink)) g.FillPolygon(b, new PointF[] { at(.56, .16), at(.28, .55), at(.47, .55), at(.42, .85), at(.72, .43), at(.52, .43) }); return; }
    if (coverColor == Look.Coral) using (Pen p = new Pen(Look.Ink, r.Width * .1f)) { p.StartCap = p.EndCap = LineCap.Round; g.DrawLine(p, at(.5, .24), at(.5, .56)); g.DrawLine(p, at(.5, .75), at(.5, .755)); } else Tick(g, r, Look.Ink);
  }
  void DrawCover(Graphics g) {
    Look.Ox = Side / 2; using (SolidBrush b = new SolidBrush(Color.FromArgb(150, 3, 5, 11))) g.FillRectangle(b, 0, 0, ui.W, ui.H);
    Rectangle pic = Look.R((W - 128) / 2, 176, 128, 128); Look.Disc(g, pic, coverColor);
    if (coverIcon != null) using (Bitmap b = coverIcon.ToBitmap()) g.DrawImage(b, Look.R((W - 76) / 2, 202, 76, 76)); else Sign(g, pic);
    Look.Text(g, big, 42, Look.R(20, 330, W - 40, 70), Look.White, Look.Mid, true); Look.Text(g, small, 25, Look.R(20, 398, W - 40, 50), Look.Muted, Look.Mid, true);
    if (coverBusy) for (int i = 0; i < 3; i++) Look.Disc(g, Look.R(W / 2 - 44 + i * 34, 466, 20, 20), i < dots ? Look.White : Look.Grey);
    Look.Ox = Side;
  }

  // ---------------------------------------------------------------- actions
  void ShowSheet(Game g) {
    if (g != shown) { plain = false; foot = null; } shown = g; page = PGame; bool can = g.Change != null, all = can, weak = can; here = Files.Read(g); int n = can ? g.Change.Length : g.Rows.Length;
    if (can) foreach (Row r in g.Change) { if (!here || r.Now != r.Best) all = false; if (!here || r.Now != r.Weak) weak = false; }
    for (int i = 0; i < 9; i++) {   // the left arrow, and the rest of the box for the next choice. Lines that only the game can change say so when pressed.
      Btn less = arrows[2 * i], more = arrows[2 * i + 1]; less.Show = can && i < n && g.Change[i].Pick.Length > 1; more.Show = i < n; if (i >= n) continue;
      Rectangle l = Line(i, n); less.R = Box(l, 420, 474); more.R = can ? Box(l, less.Show ? 474 : 420, 720) : l; string name = can ? g.Change[i].Name : g.Rows[i].Name; less.Name = name + " back"; more.Name = name + (can ? " next" : "");
    }
    fix.Show = can; fix.Lit = all; fix.On = !all; fix.Text = all ? "\u0645\u0636\u0628\u0648\u0637\u0629" : "\u0627\u0636\u0628\u0637\u0647\u0627 \u0644\u064A"; potato.Lit = can && weak && !all; potato.On = !potato.Lit;
    potato.Text = plain && !can ? "\u0627\u0644\u0648\u0636\u0639 \u0627\u0644\u0639\u0627\u062F\u064A" : "\u0648\u0636\u0639 \u0627\u0644\u0628\u0637\u0627\u0637\u0633"; potato.Fill = plain && !can ? Look.Muted : Look.Amber; unfix.Show = Files.CanUndo(g.Name);
    if (foot == null || !can) foot = !can ? (g.Name == "ROB RUN" ? "\u0631\u0648\u0628 \u0631\u0627\u0646 \u062A\u0645\u0646\u0639 \u062A\u063A\u064A\u064A\u0631 \u0645\u0644\u0641\u0627\u062A\u0647\u0627\u060C \u0641\u063A\u064A\u0651\u0631\u0647\u0627 \u0645\u0646 \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629 \u0628\u0627\u0644\u062A\u0631\u062A\u064A\u0628" : g.Where) : !here ? "\u0627\u0641\u062A\u062D " + g.Name + " \u0645\u0631\u0629 \u0623\u0648\u0644\u060C \u0648\u0628\u0639\u062F\u0647\u0627 \u062A\u0642\u062F\u0631 \u062A\u063A\u064A\u0651\u0631\u0647\u0627 \u0645\u0646 \u0647\u0646\u0627" : g.Where ?? "\u0627\u0636\u063A\u0637 \u0639\u0644\u0649 \u0627\u0644\u0633\u0647\u0645 \u0648\u063A\u064A\u0651\u0631 \u0627\u0644\u0644\u064A \u062A\u0628\u064A\u0647";
    Speak();
  }
  // One arrow pressed: the next or the previous choice goes into the game's own settings.
  void Step(int i, int way) {
    if (shown.Change == null) { Cover("\u0647\u0630\u064A \u0645\u0646 \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629", shown.Name == "ROB RUN" ? "\u0631\u0648\u0628 \u0631\u0627\u0646 \u062A\u0645\u0646\u0639 \u062A\u063A\u064A\u064A\u0631 \u0645\u0644\u0641\u0627\u062A\u0647\u0627\u060C \u0641\u0645\u0627 \u0623\u0644\u0645\u0633\u0647\u0627" : "\u063A\u064A\u0651\u0631\u0647\u0627 \u0645\u0646 " + string.Join(" \u203A ", shown.Path), false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); return; }
    Row r = shown.Change[i]; int n = r.Pick.Length, to = r.Now < 0 ? r.Best : (r.Now + way + n) % n; Put(new List<string>(r.Sets(to)));
  }
  void All(bool weak) { List<string> s = new List<string>(); foreach (Row r in shown.Change) s.AddRange(r.Sets(weak ? r.Weak : r.Best)); Put(s); }
  void Put(List<string> sets) {
    string what = Files.Write(shown, sets); if (what == "open") { Ask(delegate { Put(sets); }); return; } if (InTheWay(what)) return;
    foot = "\u062A\u063A\u064A\u0651\u0631\u062A\u060C \u0648\u062A\u0634\u062A\u063A\u0644 \u0623\u0648\u0644 \u0645\u0627 \u062A\u0641\u062A\u062D " + shown.Name; Btn was = focus, at = over; ShowSheet(shown); focus = was; over = at;   // the next press goes on from the same arrow
  }
  // A game writes its settings when it closes, so it has to be closed first. Only on his press.
  void Ask(Action then) {
    Game g = shown; Cover(g.Name + " \u0645\u0641\u062A\u0648\u062D\u0629", "\u0644\u0627\u0632\u0645 \u062A\u062A\u0633\u0643\u0651\u0631 \u0639\u0634\u0627\u0646 \u0623\u063A\u064A\u0651\u0631 \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u0647\u0627", false, Look.Coral, null, "\u0633\u0643\u0651\u0631\u0647\u0627 \u0648\u063A\u064A\u0651\u0631", delegate {
      Cover("\u0646\u0633\u0643\u0651\u0631 " + g.Name, "\u0644\u062D\u0638\u0629", true, Look.Amber, null, null, null, null);
      Thread t = new Thread(delegate() {
        Win.End(false, g.Exe); for (int i = 0; i < 16 && Open(g); i++) Thread.Sleep(500); if (Open(g)) { Win.End(true, g.Exe); for (int i = 0; i < 8 && Open(g); i++) Thread.Sleep(500); }
        Thread.Sleep(1200); bool still = Open(g); Later(delegate { cover = false; if (still) Cover("\u0633\u0643\u0651\u0631 " + g.Name + " \u0628\u0646\u0641\u0633\u0643", "\u0645\u0627 \u0642\u062F\u0631\u062A \u0623\u0633\u0643\u0651\u0631\u0647\u0627\u060C \u0648\u0628\u0639\u062F\u0647\u0627 \u0627\u0636\u063A\u0637 \u0645\u0631\u0629 \u062B\u0627\u0646\u064A\u0629", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); else then(); Speak(); });
      });
      t.IsBackground = true; t.Start();
    }, "\u0631\u062C\u0648\u0639");
  }
  static bool Open(Game g) { return System.Diagnostics.Process.GetProcessesByName(g.Exe).Length > 0; }
  bool InTheWay(string what) {
    if (what == "") return false;
    if (what == "open") { Ask(delegate { Unfix(); }); return true; }
    if (what == "none") Cover("\u0627\u0641\u062A\u062D " + shown.Name + " \u0645\u0631\u0629 \u0623\u0648\u0644", "\u0645\u0627 \u0644\u0642\u064A\u062A \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u0647\u0627 \u0641\u064A \u0647\u0630\u0627 \u0627\u0644\u062C\u0647\u0627\u0632", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639");
    else Cover("\u0645\u0627 \u062A\u063A\u064A\u0651\u0631\u062A", "\u0645\u0627 \u0642\u062F\u0631\u062A \u0623\u063A\u064A\u0651\u0631 \u0625\u0639\u062F\u0627\u062F\u0627\u062A " + shown.Name, false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639");
    return true;
  }
  void Unfix() { if (InTheWay(Files.Back(shown))) return; foot = "\u0631\u062C\u0639\u062A \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u0643 \u0645\u062B\u0644 \u0642\u0628\u0644"; ShowSheet(shown); }

  void Cover(string bigText, string smallText, bool busy, Color color, Icon icon, string yesText, Action onYes, string noText) {
    big = bigText; small = smallText; coverBusy = busy; coverColor = color; coverIcon = icon; yes = onYes; no = null; dots = 0; coverYes.Show = yesText != null; coverNo.Show = noText != null;
    Look.Ox = Side / 2; if (yesText != null) { coverYes.Text = yesText; coverYes.R = Look.R(noText != null ? 560 : 390, 516, 300, 76); } if (noText != null) { coverNo.Text = noText; coverNo.R = Look.R(yesText != null ? 220 : 390, 516, 300, 76); }
    Look.Ox = Side; cover = true; Speak();
  }
  void Later(Action a) { try { if (!closing && IsHandleCreated) BeginInvoke(a); } catch (InvalidOperationException) { } }
  void Say(string text) { Later(delegate { small = text; dirty = true; }); }
  // ---------------------------------------------------------------- the PC check: the one thing that holds games back most
  void Judge(Win.Mem m) {
    int gb = (int)Math.Round(m.Total / 1073741824.0); string t; Color c = Look.Coral;
    if (SystemInformation.PowerStatus.PowerLineStatus == PowerLineStatus.Offline) t = "\u0648\u0635\u0651\u0644 \u0627\u0644\u0634\u0627\u062D\u0646\u060C \u0627\u0644\u0623\u0644\u0639\u0627\u0628 \u062A\u0628\u0637\u0623 \u0639\u0644\u0649 \u0627\u0644\u0628\u0637\u0627\u0631\u064A\u0629";
    else if (gb > 0 && gb < 12) t = "\u0627\u0644\u0631\u0627\u0645 " + gb + " \u0642\u064A\u0642\u0627\u060C \u0648\u0631\u0648\u0628 \u0631\u0627\u0646 \u062A\u0628\u064A 12 \u0639\u0644\u0649 \u0627\u0644\u0623\u0642\u0644";
    else if (!realCard) t = "\u0643\u0631\u062A \u0627\u0644\u0634\u0627\u0634\u0629 \u062F\u0627\u062E\u0644\u064A\u060C \u0644\u0627 \u062A\u062A\u0648\u0642\u0639 FPS \u0639\u0627\u0644\u064A";
    else if (diskFull) t = "\u0642\u0631\u0635 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0634\u0628\u0647 \u0645\u0644\u064A\u0627\u0646\u060C \u0641\u0636\u0651\u064A \u0645\u0633\u0627\u062D\u0629";
    else if (faster > 0) { t = "\u0634\u0627\u0634\u062A\u0643 \u0639\u0644\u0649 " + rate + "\u060C \u0648\u062A\u0642\u062F\u0631 \u062A\u0648\u0635\u0644 " + faster; c = Look.Amber; }
    else if (m.Load >= 80) { t = "\u0627\u0644\u0631\u0627\u0645 \u0645\u0644\u064A\u0627\u0646\u060C \u0633\u0643\u0651\u0631 \u0628\u0631\u0627\u0645\u062C"; c = Look.Amber; }
    else { t = "\u0627\u0644\u0631\u0627\u0645 " + gb + " \u0642\u064A\u0642\u0627\u060C \u0643\u0627\u0641\u064A \u0644\u0644\u0623\u0644\u0639\u0627\u0628"; c = Look.Mint; }
    if (t != check || c != checkColor) { check = t; checkColor = c; dirty = true; }
  }

  // ---------------------------------------------------------------- the screen's own speed
  string RateFile() { return Path.Combine(Badge.Dir, "screen.txt"); }
  string LeftText() { return "\u0625\u0630\u0627 \u0645\u0627 \u0636\u063A\u0637\u062A\u060C \u062A\u0631\u062C\u0639 \u0644\u062D\u0627\u0644\u0647\u0627 \u0628\u0639\u062F " + left; }
  void AskRate(Action then) {
    if (faster == 0) { then(); return; }
    Cover("\u0634\u0627\u0634\u062A\u0643 \u062A\u0642\u062F\u0631 \u0623\u0633\u0631\u0639", "\u0627\u0644\u062D\u064A\u0646 " + rate + "\u060C \u0648\u062A\u0642\u062F\u0631 \u062A\u0648\u0635\u0644 " + faster, false, Look.Amber, null, "\u0627\u0631\u0641\u0639\u0647\u0627", delegate { TryRate(then); }, "\u0644\u0627");
    no = then;
  }
  // Tried first and kept only after a press, so a screen that goes black comes back by itself.
  void TryRate(Action then) {
    int now = rate, best = faster;
    if (!Win.SetRate(best, false)) { Cover("\u0645\u0627 \u0636\u0628\u0637\u062A", "\u0634\u0627\u0634\u062A\u0643 \u0628\u0642\u062A \u0645\u062B\u0644 \u0642\u0628\u0644", false, Look.Coral, null, null, null, "\u062A\u0645\u0627\u0645"); no = then; return; }
    trying = true; oldRate = now; left = 15;
    Cover("\u062A\u0634\u0648\u0641 \u0627\u0644\u0634\u0627\u0634\u0629 \u0632\u064A\u0646\u061F", LeftText(), false, Look.Mint, null, "\u0625\u064A\u0647\u060C \u062E\u0644\u0651\u0647\u0627", delegate {
      count.Stop(); trying = false; Win.SetRate(best, true);
      try {
        Directory.CreateDirectory(Path.GetDirectoryName(RateFile()));
        if (!File.Exists(RateFile())) File.WriteAllText(RateFile(), now + " " + best);
        else File.WriteAllText(RateFile(), File.ReadAllText(RateFile()).Split(' ')[0] + " " + best);   // the very first speed is the one to go back to
      } catch { }
      Speeds(); then();
    }, "\u0644\u0627\u060C \u0631\u062C\u0651\u0639\u0647\u0627");
    no = delegate { count.Stop(); trying = false; Win.SetRate(now, false); Speeds(); then(); };
    count.Start();
  }
  void RateBack() {
    try {
      if (!File.Exists(RateFile())) return;
      string[] p = File.ReadAllText(RateFile()).Trim().Split(' '); int was, set;
      if (p.Length == 2 && int.TryParse(p[0], out was) && int.TryParse(p[1], out set) && Win.Rate() == set) Win.SetRate(was, true);
      File.Delete(RateFile()); Speeds();
    } catch { }
  }
  // The settings lists name the screen's speed, so they follow it.
  void Speeds() {
    Game[] f = Game.All(dotLive); for (int i = 0; i < games.Length; i++) { games[i].Rows = f[i].Rows; games[i].Potato = f[i].Potato; games[i].Change = f[i].Change; }
    RefreshTweak(); DotButtons(); Judge(Win.Memory()); if (page == PGame && shown != null && !cover) ShowSheet(shown); dirty = true;
  }

  static readonly string[] Browsers = new string[] { "chrome", "msedge", "firefox", "opera", "brave" },
    // asked to close; downloads and phone emulators eat the internet and the processor
    Heavy = new string[] { "RobloxStudioBeta", "ms-teams", "Teams", "Skype", "uTorrent", "qbittorrent", "BitTorrent", "HD-Player", "dnplayer", "AndroidEmulatorEx", "AndroidEmulatorEn", "MEmu", "Nox" },
    // closed at once: shops of other games, clip recorders, moving wallpapers, Windows panels
    Extras = new string[] { "EADesktop", "upc", "Battle.net", "GalaxyClient", "RiotClientServices", "Overwolf", "Medal", "NVIDIA Share", "NVIDIA Overlay", "wallpaper32", "wallpaper64", "Lively", "Widgets", "WidgetService", "PhoneExperienceHost", "GameBar", "GameBarFTServer" };

  void Launch(Game g) {
    if (g.Name == "For Honor") { g.Url = Win.Honor()[0]; g.NeedsEpic = g.Url != null && g.Url.StartsWith("com.epic"); if (g.Url == null && g.Shortcut() == null) { Cover("\u0645\u0627 \u0644\u0642\u064A\u062A " + g.Name, "\u0646\u0632\u0651\u0644 \u0627\u0644\u0644\u0639\u0628\u0629 \u0623\u0648\u0644\u060C \u0648\u0628\u0639\u062F\u0647\u0627 \u0627\u0636\u063A\u0637 \u0627\u0644\u0639\u0628", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); return; } }
    Cover("\u0646\u0641\u062A\u062D " + g.Name, "\u0646\u0633\u0643\u0651\u0631 \u0627\u0644\u0645\u062A\u0635\u0641\u062D \u0648\u0646\u0641\u0636\u064A \u0627\u0644\u0631\u0627\u0645", true, g.Color, IconFor(g), null, null, null);
    int[] own = Ready(g); bool web = own[2] == 1;
    quiet = true;   // the storm nearly stops, so the PC is free for the game
    Thread t = new Thread(delegate() {
      bool strong = Has("NEW_TWEAK");
      // Browsers are asked politely, so they keep their tabs for next time.
      if (!web) Win.End(false, Browsers);
      if (g.Name != "Roblox") Win.End(false, "RobloxPlayerBeta");
      // Epic keeps downloading in the background, so it only stays for its own games.
      if (!g.NeedsEpic) Win.End(true, "EpicGamesLauncher");
      if (strong) {
        Say("\u0646\u0633\u0643\u0651\u0631 \u0643\u0644 \u0628\u0631\u0646\u0627\u0645\u062C \u062B\u0642\u064A\u0644");
        Win.End(false, Heavy); Win.End(true, g.Keeps == null ? Extras : Array.FindAll(Extras, delegate(string x) { return Array.IndexOf(g.Keeps, x) < 0; })); Thread.Sleep(2500);
        if (!web) Win.EndHidden(Browsers); Win.EndHidden(Heavy); Win.Quiet();
      }
      Say("\u0646\u0648\u0642\u0641 \u0634\u063A\u0644 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0641\u064A \u0627\u0644\u062E\u0644\u0641\u064A\u0629");
      if (Has("GAME_MENU")) Win.Run("schtasks.exe", "/Run /TN \"GAME_MENU pause\"", 4000);
      if (Has("PC_Turbo")) Win.Run("powercfg.exe", "/setactive 7c0de5a1-3b2f-4d6e-9a41-5e0f2c8b7d19", 4000);
      Thread.Sleep(900);
      Say("\u0644\u062D\u0638\u0629 \u0648\u062A\u0641\u062A\u062D \u0627\u0644\u0644\u0639\u0628\u0629");
      bool ok = Open(g.Shortcut()) || Open(g.Url);
      if (!ok) { Later(delegate { quiet = false; Cover("\u0645\u0627 \u0644\u0642\u064A\u062A " + g.Name, "\u062A\u0623\u0643\u062F \u0625\u0646 \u0627\u0644\u0644\u0639\u0628\u0629 \u0645\u0648\u062C\u0648\u062F\u0629 \u0641\u064A \u062C\u0647\u0627\u0632\u0643", false, Look.Coral, null, null, null, "\u0631\u062C\u0648\u0639"); }); return; }
      Thread.Sleep(7000);
      if (strong) Win.Quiet();   // Steam may have opened its helpers only now
      Later(delegate { Close(); });   // nothing of the menu stays running next to the game
    });
    t.IsBackground = true; t.Start();
  }
  static bool Open(string what) {
    if (what == null) return false;
    try { ProcessStartInfo i = new ProcessStartInfo(what); i.UseShellExecute = true; if (what.IndexOf("://") < 0 && File.Exists(what)) i.WorkingDirectory = Path.GetDirectoryName(what); Process.Start(i); return true; } catch { return false; }
  }

  bool Has(string pack) { return File.Exists(Path.Combine(Path.Combine(data, pack), "backup.txt")); }
  static void Light(Btn b, bool lit, string text) { b.Text = text; b.Lit = lit; b.On = !lit; }
  void RefreshTweak() {
    string on = "\u0634\u063A\u0651\u0644 \u0627\u0644\u062A\u0648\u064A\u0643", lit = "\u0634\u063A\u0627\u0644 \u0627\u0644\u062D\u064A\u0646";
    bool a = Has("PC_Turbo"), b = Has("PC_MAX"), c = Has("GAME_MENU"), fresh = Has("NEW_TWEAK");
    rate = Win.Rate(); faster = Win.BestRate(); if (rate == 0 || faster <= rate + 5) faster = 0;
    Light(tweakOn, a && b && c, a && b && c ? lit : on); tweakOff.Show = a || b || c;
    Light(newOn, fresh && faster == 0, !fresh ? on : faster > 0 ? "\u0627\u0631\u0641\u0639 \u0627\u0644\u0634\u0627\u0634\u0629" : lit);
    for (int i = 0; i < Kinds.Length; i++) { bool k = Has("KIND_" + Kinds[i].ToUpper()); Light(kindOn[i], k && faster == 0, !k ? "\u0634\u063A\u0651\u0644" : faster > 0 ? "\u0627\u0631\u0641\u0639 \u0627\u0644\u0634\u0627\u0634\u0629" : "\u0634\u063A\u0627\u0644 \u0627\u0644\u062D\u064A\u0646"); kindOff[i].Show = k || File.Exists(Path.Combine(Path.Combine(data, "KIND_" + Kinds[i].ToUpper()), "with.txt")); }
    newOff.Show = fresh || File.Exists(Path.Combine(Path.Combine(data, "NEW_TWEAK"), "with.txt")); dirty = true;
  }
  string lastKind = "";
  void Tweak(string mode) {
    bool on = mode.EndsWith("on"), fresh = mode.Contains("-"); string run = DateTime.Now.Ticks.ToString();
    Cover(!on ? "\u0646\u0631\u062C\u0651\u0639 \u0643\u0644 \u0634\u064A \u0645\u062B\u0644 \u0642\u0628\u0644" : fresh ? (mode.StartsWith("new-") ? "\u0646\u0631\u0643\u0651\u0628 \u0627\u0644\u062A\u0648\u064A\u0643 \u0627\u0644\u062C\u062F\u064A\u062F" : "\u0646\u0631\u0643\u0651\u0628 \u062A\u0648\u064A\u0643 " + Kind(mode)) : "\u0646\u0633\u0631\u0651\u0639 \u0627\u0644\u0643\u0645\u0628\u064A\u0648\u062A\u0631",
      "\u0627\u0636\u063A\u0637 Yes \u0648\u0627\u0633\u062A\u0646\u0649 \u062F\u0642\u064A\u0642\u0629 \u0623\u0648 \u062F\u0642\u064A\u0642\u062A\u064A\u0646", true, Look.Amber, null, null, null, null);
    lastKind = !fresh ? "" : mode.StartsWith("new-") ? "\u062A\u0648\u064A\u0643 \u062C\u062F\u064A\u062F" : "\u062A\u0648\u064A\u0643 " + Kind(mode);
    Thread t = new Thread(delegate() {
      bool started = false;
      try {
        ProcessStartInfo i = new ProcessStartInfo(self, mode + " " + WindowsIdentity.GetCurrent().User.Value + " " + run);
        i.UseShellExecute = true; i.Verb = "runas"; i.WindowStyle = ProcessWindowStyle.Hidden;
        using (Process p = Process.Start(i)) if (p != null) p.WaitForExit(600000);
        started = true;
      } catch { }
      Dictionary<string, string> r = started ? Result(run) : null;
      Later(delegate {
        if (fresh && !on && r != null) { RateBack(); if (!mode.StartsWith("new-")) GamesBack(); }
        RefreshTweak(); Judge(Win.Memory());
        Action end = delegate { Finish(on, fresh, started, r); }; if (on && r != null && !mode.StartsWith("new-") && mode.Contains("-")) { Action last = end; end = delegate { AskGames(!mode.StartsWith("lap-") && !mode.StartsWith("mid-") && !mode.StartsWith("top-"), last); }; }
        if (fresh && on && r != null) AskRate(end); else end();
      });
    });
    t.IsBackground = true; t.Start();
  }
  Dictionary<string, string> Result(string run) {
    Dictionary<string, string> d = new Dictionary<string, string>();
    try { foreach (string l in File.ReadAllLines(Path.Combine(Path.Combine(data, "GAME_MENU"), "result.txt"))) { int k = l.IndexOf('='); if (k > 0) d[l.Substring(0, k)] = l.Substring(k + 1); } } catch { }
    return d.ContainsKey("run") && d["run"] == run ? d : null;
  }
  // "4 programs" in Arabic, which has its own words for one and two
  static string Programs(int n) { return n == 1 ? "\u0628\u0631\u0646\u0627\u0645\u062C \u0648\u0627\u062D\u062F" : n == 2 ? "\u0628\u0631\u0646\u0627\u0645\u062C\u064A\u0646" : n + (n < 11 ? " \u0628\u0631\u0627\u0645\u062C" : " \u0628\u0631\u0646\u0627\u0645\u062C"); }
  void Finish(bool on, bool fresh, bool started, Dictionary<string, string> r) {
    string no = "\u0631\u062C\u0648\u0639";
    if (!started) { Cover("\u0645\u0627 \u062A\u063A\u064A\u0651\u0631 \u0634\u064A", "\u062C\u0631\u0651\u0628 \u0645\u0631\u0629 \u062B\u0627\u0646\u064A\u0629 \u0648\u0627\u0636\u063A\u0637 Yes", false, Look.Coral, null, null, null, no); return; }
    if (r == null) { Cover("\u0645\u0627 \u0636\u0628\u0637", "\u0635\u0648\u0651\u0631 \u0627\u0644\u0634\u0627\u0634\u0629 \u0639\u0634\u0627\u0646 \u0646\u0635\u0644\u0651\u062D\u0647\u0627", false, Look.Coral, null, null, null, no); return; }
    int failed; int.TryParse(r["failed"], out failed); Diary.Add((on ? "\u0627\u0634\u062A\u063A\u0644 " : "\u0631\u062C\u0639 ") + (fresh ? lastKind : "\u062A\u0648\u064A\u0643 \u0627\u0644\u0643\u0645\u0628\u064A\u0648\u062A\u0631"));
    string title = on ? "\u062A\u0645! \u062C\u0647\u0627\u0632\u0643 \u0639\u0644\u0649 \u0623\u0639\u0644\u0649 \u0633\u0631\u0639\u0629" : "\u062A\u0645! \u0631\u062C\u0639 \u0643\u0644 \u0634\u064A \u0645\u062B\u0644 \u0642\u0628\u0644";
    int stopped = 0; if (r.ContainsKey("stopped")) int.TryParse(r["stopped"], out stopped);
    if (on && fresh) title = "\u062A\u0645! \u0627\u0644\u062A\u0648\u064A\u0643 \u0634\u063A\u0627\u0644";
    if (failed > 0) title = "\u062A\u0645\u060C \u0628\u0633 " + failed + " \u0623\u0634\u064A\u0627\u0621 \u0645\u0627 \u0636\u0628\u0637\u062A";
    Color c = failed > 0 ? Look.Amber : Look.Mint;
    if (r["restart"] == "1")
      Cover(title, (on && stopped > 0 ? "\u0648\u0642\u0641\u0646\u0627 " + Programs(stopped) + ". " : "") + "\u0644\u0627\u0632\u0645 \u0625\u0639\u0627\u062F\u0629 \u062A\u0634\u063A\u064A\u0644. \u0627\u062D\u0641\u0638 \u0634\u063A\u0644\u0643 \u0623\u0648\u0644", false, c, null, "\u0623\u0639\u062F \u0627\u0644\u062A\u0634\u063A\u064A\u0644", delegate { Win.Run("shutdown.exe", "/r /t 0", 5000); }, "\u0628\u0639\u062F\u064A\u0646");
    else Cover(title, "", false, c, null, null, null, no);
  }

  // Shows how the internet and memory are doing, so it is clear where lag comes from.
  void Watch() {
    Thread t = new Thread(delegate() {
      List<long> last = new List<long>();
      while (!closing) {
        long ms = -1;
        try { using (Ping p = new Ping()) { PingReply a = p.Send("1.1.1.1", 1000); if (a != null && a.Status == IPStatus.Success) ms = a.RoundtripTime; } } catch { }
        last.Add(ms); if (last.Count > 8) last.RemoveAt(0);
        int lost = 0, n = 0; long sum = 0, min = long.MaxValue, max = 0;
        foreach (long v in last) if (v < 0) lost++; else { n++; sum += v; min = Math.Min(min, v); max = Math.Max(max, v); }
        Win.Mem m = Win.Memory(); int load = (int)m.Load;
        string text; Color c;
        if (n == 0) { text = last.Count < 3 ? "..." : "\u0645\u0642\u0637\u0648\u0639"; c = last.Count < 3 ? Look.Muted : Look.Coral; }
        else {
          long avg = sum / n;
          if (lost > 1 || avg > 120 || max - min > 80) { text = "\u0636\u0639\u064A\u0641"; c = Look.Coral; }
          else if (lost > 0 || avg > 60 || max - min > 30) { text = "\u0648\u0633\u0637"; c = Look.Amber; }
          else { text = "\u0645\u0645\u062A\u0627\u0632"; c = Look.Mint; }
          text += " " + avg;
        }
        Later(delegate { if (net != text || ram != load) dirty = true; net = text; netColor = c; ram = load; Judge(m); Heard((int)ms); });
        Thread.Sleep(1000);
      }
    });
    t.IsBackground = true; t.Start();
  }

}

// ------------------------------------------------------------------ the tools: ten doors, and the page behind each
class Lib { public string Name, Url, From; public Game Known; public long Last; public bool Own; }
class Boot { public string Name, Key; public bool On, Mine; }

static class Shelf {   // the games on this PC: from Steam, from Epic, and the ones added by hand
  public static readonly string Mine = Path.Combine(Badge.Dir, "my_games.txt"), Recent = Path.Combine(Badge.Dir, "recent.txt"), Set = Path.Combine(Badge.Dir, "profiles.txt");
  static string Field(string t, string name) { System.Text.RegularExpressions.Match m = System.Text.RegularExpressions.Regex.Match(t, "\"" + name + "\"\\s+\"([^\"]*)\""); return m.Success ? m.Groups[1].Value : null; }
  public static string Plain(string n) { StringBuilder b = new StringBuilder(); foreach (char c in n.ToLowerInvariant()) if (char.IsLetterOrDigit(c)) b.Append(c); return b.ToString(); }
  static string[] Lines(string file) { try { return File.ReadAllLines(file); } catch { return new string[0]; } }
  static void Keep(string file, List<string> l) { try { Directory.CreateDirectory(Badge.Dir); File.WriteAllLines(file, l.ToArray()); } catch { } }
  public static List<Lib> All(Game[] games) {
    List<Lib> l = new List<Lib>();
    try {
      string steam = null; using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey("Software\\Valve\\Steam")) if (k != null) steam = k.GetValue("SteamPath") as string;
      if (steam != null) {
        steam = steam.Replace('/', '\\'); List<string> dirs = new List<string>(); dirs.Add(steam); string list = Path.Combine(steam, "steamapps\\libraryfolders.vdf");
        if (File.Exists(list)) foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(File.ReadAllText(list), "\"path\"\\s+\"([^\"]+)\"")) { string d = m.Groups[1].Value.Replace("\\\\", "\\"); if (!dirs.Exists(delegate(string x) { return string.Equals(x, d, StringComparison.OrdinalIgnoreCase); })) dirs.Add(d); }
        foreach (string d in dirs) { string apps = Path.Combine(d, "steamapps"); if (!Directory.Exists(apps)) continue; foreach (string f in Directory.GetFiles(apps, "appmanifest_*.acf")) try { string t = File.ReadAllText(f), n = Field(t, "name"), id = Field(t, "appid"); int no; if (n == null || !int.TryParse(id, out no) || no == 228980 || System.Text.RegularExpressions.Regex.IsMatch(n, "^Proton |Steam Linux|Redistributable|SteamVR|Wallpaper Engine| SDK$")) continue; Put(l, new Lib { Name = n, Url = "steam://rungameid/" + no, From = "Steam" }); } catch { } }
      }
    } catch { }
    try {
      string items = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Epic\\EpicGamesLauncher\\Data\\Manifests");
      if (Directory.Exists(items)) foreach (string f in Directory.GetFiles(items, "*.item")) try {
        string t = File.ReadAllText(f), n = Win.Part(t, "DisplayName"), app = Win.Part(t, "AppName"), space = Win.Part(t, "CatalogNamespace"), item = Win.Part(t, "CatalogItemId"); if (n == null || app == null || t.IndexOf("\"games\"", StringComparison.OrdinalIgnoreCase) < 0) continue;
        Put(l, new Lib { Name = n, Url = "com.epicgames.launcher://apps/" + (space != null && item != null ? space + "%3A" + item + "%3A" : "") + app + "?action=launch&silent=true", From = "Epic" });
      } catch { }
    } catch { }
    foreach (string s in Lines(Mine)) { int i = s.IndexOf('|'); if (i > 0) Put(l, new Lib { Name = s.Substring(0, i), Url = s.Substring(i + 1), From = "\u0623\u0636\u0641\u062A\u0647\u0627 \u0623\u0646\u062A", Own = true }); }
    foreach (Game g in games) { Lib have = l.Find(delegate(Lib x) { return Plain(x.Name) == Plain(g.Name); }); if (have != null) have.Known = g; else if (g.Shortcut() != null) l.Add(new Lib { Name = g.Name, From = "\u0633\u0637\u062D \u0627\u0644\u0645\u0643\u062A\u0628", Known = g }); }
    foreach (string s in Lines(Recent)) { int i = s.IndexOf('|'); long at; if (i > 0 && long.TryParse(s.Substring(0, i), out at)) foreach (Lib x in l) if (x.Name == s.Substring(i + 1) || x.Known != null && x.Known.Name == s.Substring(i + 1)) x.Last = Math.Max(x.Last, at); }
    l.Sort(delegate(Lib a, Lib b) { return a.Last != b.Last ? b.Last.CompareTo(a.Last) : string.Compare(a.Name, b.Name, StringComparison.OrdinalIgnoreCase); }); return l;
  }
  static void Put(List<Lib> l, Lib x) { if (!l.Exists(delegate(Lib y) { return Plain(y.Name) == Plain(x.Name); })) l.Add(x); }
  public static void Played(string name) { List<string> l = new List<string>(Lines(Recent)); l.RemoveAll(delegate(string s) { return s.EndsWith("|" + name); }); l.Insert(0, DateTime.Now.Ticks + "|" + name); if (l.Count > 40) l.RemoveRange(40, l.Count - 40); Keep(Recent, l); }
  public static void Add(string name, string path) { List<string> l = new List<string>(Lines(Mine)); l.RemoveAll(delegate(string s) { return s.StartsWith(name + "|"); }); l.Add(name + "|" + path); Keep(Mine, l); }
  public static void Drop(string name) { List<string> l = new List<string>(Lines(Mine)); l.RemoveAll(delegate(string s) { return s.StartsWith(name + "|"); }); Keep(Mine, l); }
  // What to do when a game opens: counter, dot (0 = leave as it is, 1 = on, 2 = off), browser (0 = close, 1 = leave), pictures a second (0 = leave, else the choice + 1)
  public static int[] Profile(string name) { int[] v = new int[4]; foreach (string s in Lines(Set)) { string[] p = s.Split('|'); if (p.Length == 5 && p[0] == name) for (int i = 0; i < 4; i++) int.TryParse(p[i + 1], out v[i]); } return v; }
  public static void Profile(string name, int[] v) { List<string> l = new List<string>(Lines(Set)); l.RemoveAll(delegate(string s) { return s.StartsWith(name + "|"); }); if (Array.Exists(v, delegate(int n) { return n != 0; })) l.Add(name + "|" + v[0] + "|" + v[1] + "|" + v[2] + "|" + v[3]); Keep(Set, l); }
}

static class Broom {   // only what programs left in the temporary folder, and only what nobody touched for two days
  public static string Where() { string t = Path.GetFullPath(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Temp")); return Directory.Exists(t) ? t : null; }
  static bool Link(FileSystemInfo f) { return (f.Attributes & FileAttributes.ReparsePoint) != 0; }
  public static long Go(bool delete, out int files) { files = 0; string t = Where(); if (t == null) return 0; DirectoryInfo d = new DirectoryInfo(t); return Link(d) ? 0 : Walk(d, delete, DateTime.UtcNow.AddDays(-2), ref files); }
  public static long Walk(DirectoryInfo d, bool delete, DateTime before, ref int files) {
    long sum = 0; FileInfo[] f; DirectoryInfo[] s; try { f = d.GetFiles(); s = d.GetDirectories(); } catch { return 0; }
    foreach (FileInfo x in f) try { if (Link(x) || x.LastWriteTimeUtc > before || x.CreationTimeUtc > before) continue; long n = x.Length; if (delete) { if ((x.Attributes & FileAttributes.ReadOnly) != 0) continue; x.Delete(); } sum += n; files++; } catch { }   // one that is in use stays
    foreach (DirectoryInfo x in s) try { if (Link(x)) continue; bool old = x.CreationTimeUtc < before && x.LastWriteTimeUtc < before; sum += Walk(x, delete, before, ref files); if (delete && old && x.GetFileSystemInfos().Length == 0) x.Delete(); } catch { }
    return sum;
  }
  public static string Size(long b) { return b >= 1L << 30 ? (b / 1073741824.0).ToString("0.0", System.Globalization.CultureInfo.InvariantCulture) + " \u0642\u064A\u0642\u0627" : Math.Max(b > 0 ? 1 : 0, b >> 20) + " \u0645\u064A\u0642\u0627"; }
}

static class Boots {   // what opens with Windows, switched the way Task Manager switches it
  const string Run = "Software\\Microsoft\\Windows\\CurrentVersion\\Run", Ok = "Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\StartupApproved\\";
  static bool IsOn(Microsoft.Win32.RegistryKey root, string part, string name) { try { using (Microsoft.Win32.RegistryKey k = root.OpenSubKey(Ok + part)) { byte[] b = k == null ? null : k.GetValue(name) as byte[]; return b == null || b.Length == 0 || (b[0] & 1) == 0; } } catch { return true; } }
  public static List<Boot> All() {
    List<Boot> l = new List<Boot>();
    try { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Run)) if (k != null) foreach (string n in k.GetValueNames()) if (n.Length > 0) l.Add(new Boot { Name = n, Key = "Run", Mine = true, On = IsOn(Microsoft.Win32.Registry.CurrentUser, "Run", n) }); } catch { }
    try { string d = Environment.GetFolderPath(Environment.SpecialFolder.Startup); if (d.Length > 0 && Directory.Exists(d)) foreach (string f in Directory.GetFiles(d)) { string n = Path.GetFileName(f); if (!n.Equals("desktop.ini", StringComparison.OrdinalIgnoreCase)) l.Add(new Boot { Name = n, Key = "StartupFolder", Mine = true, On = IsOn(Microsoft.Win32.Registry.CurrentUser, "StartupFolder", n) }); } } catch { }
    try { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(Run)) if (k != null) foreach (string n in k.GetValueNames()) if (n.Length > 0) l.Add(new Boot { Name = n, Key = "Run", On = IsOn(Microsoft.Win32.Registry.LocalMachine, "Run", n) }); } catch { }
    return l;
  }
  public static bool Flip(Boot b) {
    try { byte[] v = new byte[12]; v[0] = (byte)(b.On ? 3 : 2); if (b.On) BitConverter.GetBytes(DateTime.UtcNow.ToFileTimeUtc()).CopyTo(v, 4); using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Ok + b.Key)) k.SetValue(b.Name, v, Microsoft.Win32.RegistryValueKind.Binary); return true; } catch { return false; }
  }
}

static class Skin {   // colour, moving lights, see-through and size of the menu
  static readonly string Note = Path.Combine(Badge.Dir, "look.txt");
  public static readonly string[] Names = { "\u0627\u0644\u0639\u0627\u0635\u0641\u0629", "\u0623\u0632\u0631\u0642", "\u0628\u0646\u0641\u0633\u062C\u064A", "\u0623\u062D\u0645\u0631", "\u0623\u062E\u0636\u0631", "\u0630\u0647\u0628\u064A" };
  public static readonly Color[] Colors = { Color.FromArgb(0xF3, 0xF6, 0xFF), Color.FromArgb(0x4D, 0xA6, 0xFF), Color.FromArgb(0xB0, 0x86, 0xFF), Color.FromArgb(0xFF, 0x6B, 0x6B), Color.FromArgb(0x5F, 0xE0, 0x9A), Color.FromArgb(0xFF, 0xC9, 0x4D) };
  public static readonly double[] Clear = { 1, .92, .84, .74 }, Sizes = { .82, 1, 1.18 };
  public static Color Accent { get { return Now[0] == 0 ? Color.FromArgb(0xB0, 0x86, 0xFF) : Colors[Now[0]]; } }
  public static int[] Now = Read();   // theme, lights, see-through, size
  static int[] Read() { int[] v = { 2, 0, 0, 1 }, top = { 5, 2, 3, 2 }; try { string[] p = File.ReadAllText(Note).Trim().Split(' '); for (int i = 0; i < 4 && i < p.Length; i++) { int n; if (int.TryParse(p[i], out n)) v[i] = Math.Max(0, Math.Min(top[i], n)); } } catch { } return v; }
  public static void Save() { try { Directory.CreateDirectory(Badge.Dir); File.WriteAllText(Note, Now[0] + " " + Now[1] + " " + Now[2] + " " + Now[3]); } catch { } }
  public static Color Hue(double h) { h = (h % 1 + 1) % 1 * 6; int i = (int)h; int f = (int)(255 * (h - i)), q = 255 - f; return i == 0 ? Color.FromArgb(255, f, 60) : i == 1 ? Color.FromArgb(q, 255, 60) : i == 2 ? Color.FromArgb(60, 255, f) : i == 3 ? Color.FromArgb(60, q, 255) : i == 4 ? Color.FromArgb(f, 60, 255) : Color.FromArgb(255, 60, q); }
}

public partial class MenuForm {
  const int Side = 216, PTool = 4, PSub = 5, THud = 0, TCap = 1, TScreen = 2, TMouse = 3, TKeys = 4, TNet = 5, TLook = 6, TBoot = 7, TClean = 8, TQuick = 9, TProfile = 10, TDash = 11, TOne = 12, TProf = 13, TAuto = 14, TMods = 15, TLib = 16, TBack = 17, TFind = 18;
  static readonly string[] ToolNames = { "\u0627\u0644\u0639\u062F\u0627\u062F", "\u062D\u062F \u0627\u0644\u0641\u0631\u064A\u0645\u0627\u062A", "\u0627\u0644\u0634\u0627\u0634\u0629", "\u0627\u0644\u0645\u0627\u0648\u0633 \u0648\u0627\u0644\u0643\u064A\u0628\u0648\u0631\u062F", "\u0627\u0644\u0627\u062E\u062A\u0635\u0627\u0631\u0627\u062A", "\u0627\u0644\u0646\u062A", "\u0634\u0643\u0644 \u0627\u0644\u0645\u0646\u064A\u0648", "\u0628\u0631\u0627\u0645\u062C \u0627\u0644\u0628\u062F\u0627\u064A\u0629", "\u0627\u0644\u062A\u0646\u0638\u064A\u0641", "\u0635\u0641\u062D\u0627\u062A \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", "\u0628\u0631\u0648\u0641\u0627\u064A\u0644", "\u0644\u0648\u062D\u0629 \u0627\u0644\u062C\u0647\u0627\u0632", "\u062A\u0648\u064A\u0643 \u062A\u0648\u064A\u0643", "\u0627\u0644\u0628\u0631\u0648\u0641\u0627\u064A\u0644\u0627\u062A", "\u0627\u0644\u0641\u062D\u0635 \u0627\u0644\u0630\u0643\u064A", "\u0627\u0644\u0645\u0648\u062F\u0627\u062A", "\u0623\u0644\u0639\u0627\u0628\u064A", "\u0627\u0644\u0631\u062C\u0648\u0639 \u0648\u0627\u0644\u0633\u062C\u0644", "\u0628\u062D\u062B" },
    ToolDoes = { "FPS \u0648\u0627\u0644\u0645\u0639\u0627\u0644\u062C \u0648\u0627\u0644\u0643\u0631\u062A", "\u062B\u0628\u0651\u062A \u0633\u0631\u0639\u0629 \u0627\u0644\u0644\u0639\u0628\u0629", "\u0633\u0631\u0639\u0629 \u0627\u0644\u0634\u0627\u0634\u0629 Hz", "\u0627\u0644\u0633\u0631\u0639\u0629 \u0648\u0627\u0644\u062A\u0633\u0627\u0631\u0639", "\u0623\u0632\u0631\u0627\u0631 \u0645\u0646 \u0627\u0644\u0643\u064A\u0628\u0648\u0631\u062F", "\u0627\u0644\u0628\u0646\u0642 \u0648\u0641\u062D\u0635 \u0627\u0644\u0646\u062A", "\u0623\u0644\u0648\u0627\u0646 \u0648 RGB \u0648\u062D\u062C\u0645", "\u062A\u0641\u062A\u062D \u0645\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", "\u0627\u0644\u0645\u0644\u0641\u0627\u062A \u0627\u0644\u0645\u0624\u0642\u062A\u0629", "\u0635\u0648\u062A\u060C \u0646\u062A\u060C \u0637\u0627\u0642\u0629" };
  static readonly int[] DoorIcon = { 0, 1, 6, 10, 4, 5, 3, 7, 8, 9 };
  static readonly Color[] ToolColors = { Color.FromArgb(0x6F, 0xE0, 0xA8), Color.FromArgb(0xFF, 0xC9, 0x4D), Color.FromArgb(0x5B, 0xB8, 0xF5), Color.FromArgb(0xE0, 0x7B, 0xE8), Color.FromArgb(0xFF, 0x9A, 0x5C), Color.FromArgb(0x5F, 0xD9, 0xE8), Color.FromArgb(0xB4, 0xA6, 0xFF), Color.FromArgb(0xFF, 0x7A, 0x59), Color.FromArgb(0x9F, 0xE0, 0x6F), Color.FromArgb(0xC2, 0xCE, 0xE8) };
  readonly List<Btn> hub = new List<Btn>(), sub = new List<Btn>(); int tool, sheetNo, listen = -1, sizeWas; string hint = ""; List<Lib> lib = new List<Lib>(); List<Boot> boots = new List<Boot>(); Lib picked; readonly List<int> pings = new List<int>(); GameAim.Meter meter; Slab tint; string[][] facts = new string[0][]; long trash = -1; int trashFiles; bool sweeping; double down, up; long gotWas = -1, sentWas; DateTime netAt;

  void BuildTools() {
    for (int i = 0; i < 10; i++) { int n = i; Btn b = Make(hub, ToolNames[i], Look.Grey, Look.White, 26, TileX0(i % 5), 112 + i / 5 * 298, TileW, 288, delegate { OpenTool(n); }); b.Name = "Tool " + (i + 1); b.Art = DrawDoor; }
  }
  static int TileX0(int i) { return W - 24 - TileW - i * (TileW + 13); }
  Btn Chip(string text, int px, int x, int y, int w, int h, bool on, Action act) { Btn b = Make(sub, text, on ? Look.White : Look.Grey, on ? Look.Ink : Look.White, px, x, y, w, h, act); return b; }
  void OpenTool(int n) {
    if (n != tool || page != PSub) { sheetNo = 0; hint = ""; } tool = n; page = PSub; listen = -1; if (n == TLib) lib = Shelf.All(games); if (n == TBoot) boots = Boots.All(); if (n == TDash && facts.Length == 0) facts = Facts(); if (n == TMods && lib.Count == 0) lib = Shelf.All(games); if (n != TFind) find = "";
    if (n == TClean && trash < 0) Measure(); bool live = n == THud || n == TDash; if (live && meter == null) meter = new GameAim.Meter(true); if (!live && meter != null) { meter.Dispose(); meter = null; } Lay(); Speak();
  }
  void Quit() { if (meter != null) { meter.Dispose(); meter = null; } }
  void Row5(int y, int h, string[] words, Func<int, bool> on, Action<int> act) { int n = words.Length, w = (612 - (n - 1) * 10) / n; for (int i = 0; i < n; i++) { int k = i; Chip(words[i], 21, 1056 - w - i * (w + 10), y, w, h, on(i), delegate { act(k); Lay(); dirty = true; }); } }
  static readonly string[] Caps = { "Maximum Frame Rate", "Frame Rate Limit" };
  static Row CapOf(Game g) { return g == null || g.Change == null ? null : Array.Find(g.Change, delegate(Row r) { return Array.IndexOf(Caps, r.Name) >= 0; }); }

  void Lay() {   // the buttons of the open tool
    over = held = focus = null; sub.Clear(); Make(sub, "\u0631\u062C\u0648\u0639", Look.Grey, Look.White, 22, 24, 104, 130, 52, delegate { if (tool == TProfile) OpenTool(TLib); else { Quit(); page = tool <= 9 ? PTool : PHome; Speak(); } }).Show = tool <= TProfile; LayMore();
    if (tool == THud) {
      int[] v = GameAim.Hud.Read(); bool on = v[0] == 1; Btn b = Make(sub, on ? "\u0634\u064A\u0644\u0647 \u0645\u0646 \u0627\u0644\u0634\u0627\u0634\u0629" : "\u062D\u0637\u0647 \u0639\u0644\u0649 \u0627\u0644\u0634\u0627\u0634\u0629", on ? Look.Coral : Look.Mint, Look.Ink, 30, 24, 596, 400, 96, delegate { SetHud(!on, true); Lay(); dirty = true; }); b.Name = "Hud";
      Row5(214, 58, new string[] { "FPS", "CPU", "GPU", "RAM", "Ping" }, delegate(int i) { return (v[1] >> i & 1) == 1; }, delegate(int i) { int next = v[1] ^ 1 << i; if (next == 0) return; v[1] = next; GameAim.Hud.Write(v); if (i == 0 && (next & 1) == 1 && v[0] == 1) GameAim.Hud.StartCount(self); });
      Row5(326, 58, new string[] { "\u0641\u0648\u0642 \u064A\u0645\u064A\u0646", "\u0641\u0648\u0642 \u064A\u0633\u0627\u0631", "\u062A\u062D\u062A \u064A\u0645\u064A\u0646", "\u062A\u062D\u062A \u064A\u0633\u0627\u0631" }, delegate(int i) { return v[2] == (i ^ 1); }, delegate(int i) { v[2] = i ^ 1; GameAim.Hud.Write(v); });
      Row5(438, 58, new string[] { "\u0635\u063A\u064A\u0631", "\u0648\u0633\u0637", "\u0643\u0628\u064A\u0631" }, delegate(int i) { return v[3] == i; }, delegate(int i) { v[3] = i; GameAim.Hud.Write(v); });
      for (int i = 0; i < GameAim.Dot.Colors.Length; i++) { int n = i; Btn c = Chip("", 20, 1056 - 72 - i * 108, 548, 72, 72, false, delegate { v[4] = n; GameAim.Hud.Write(v); Lay(); dirty = true; }); c.Name = "Hud colour " + (i + 1); c.Art = delegate(Graphics g, Btn q) { Rectangle r = q.R; if (GameAim.Hud.Read()[4] == n) { Look.Disc(g, r, Look.White); r.Inflate(-Look.S(5), -Look.S(5)); Look.Disc(g, r, Look.Ink); r.Inflate(-Look.S(4), -Look.S(4)); } else r.Inflate(-Look.S(9), -Look.S(9)); Look.Disc(g, r, GameAim.Dot.Colors[n]); }; }
    }
    if (tool == TCap) {
      int y = 176; foreach (Game g in games) { Row r = CapOf(g); if (r == null) continue; Game q = g; bool there = Files.Read(g); int n = r.Pick.Length, w = (1000 - (n - 1) * 10) / n; for (int i = 0; i < n; i++) { int k = i; Btn b = Chip(r.Word(i) == "Unlimited" ? "\u0628\u062F\u0648\u0646 \u062D\u062F" : r.Word(i), 24, 1036 - w - i * (w + 10), y + 64, w, 64, there && r.Now == i, delegate { hint = Capped(q, Files.Write(q, new List<string>(r.Sets(k)))); Lay(); dirty = true; }); b.Name = g.Name + " " + r.Word(i); } y += 158; }
    }
    if (tool == TLib) {
      Make(sub, "\u0623\u0636\u0641 \u0644\u0639\u0628\u0629", Look.Mint, Look.Ink, 22, 24, 104, 170, 52, delegate { AddGame(); }); Pager(lib.Count, 7);
      for (int i = 0; i < 7 && sheetNo * 7 + i < lib.Count; i++) { Lib x = lib[sheetNo * 7 + i]; int y = 176 + i * 75; Btn b = Make(sub, "\u0627\u0644\u0639\u0628", Look.Mint, Look.Ink, 24, 38, y + 8, 130, 52, delegate { Launch(AsGame(x)); }); b.Name = "Open " + x.Name; b = Make(sub, "\u0628\u0631\u0648\u0641\u0627\u064A\u0644", Look.Grey, Look.White, 21, 178, y + 8, 130, 52, delegate { picked = x; OpenTool(TProfile); }); b.Name = "Profile " + x.Name; if (x.Known != null) { b = Make(sub, "\u0627\u0644\u0625\u0639\u062F\u0627\u062F\u0627\u062A", Look.Grey, Look.White, 20, 318, y + 8, 120, 52, delegate { ShowSheet(x.Known); }); b.Name = "Settings of " + x.Name; int shop = Array.IndexOf(Shops, x.Known.Name); if (shop > 0) { b = Make(sub, "\u0627\u0644\u0645\u0648\u062F\u0627\u062A", Skin.Accent, Look.Ink, 20, 448, y + 8, 110, 52, delegate { onlyFor = shop; sheetNo = 0; OpenTool(TMods); }); b.Name = "Mods of " + x.Name; } } if (x.Own) { b = Make(sub, "\u0634\u064A\u0644\u0647\u0627", Look.Grey, Look.White, 19, 318, y + 8, 90, 52, delegate { Shelf.Drop(x.Name); OpenTool(TLib); }); b.Name = "Remove " + x.Name; } }
    }
    if (tool == TProfile) {
      int[] v = Shelf.Profile(Mark()); Action<int, int> set = delegate(int at, int to) { v[at] = to; Shelf.Profile(Mark(), v); };
      Row5(190, 62, new string[] { "\u0645\u062B\u0644 \u0645\u0627 \u0647\u0648", "\u064A\u0634\u062A\u063A\u0644", "\u064A\u0646\u0637\u0641\u064A" }, delegate(int i) { return v[0] == i; }, delegate(int i) { set(0, i); }); Row5(300, 62, new string[] { "\u0645\u062B\u0644 \u0645\u0627 \u0647\u064A", "\u062A\u0637\u0644\u0639", "\u062A\u062E\u062A\u0641\u064A" }, delegate(int i) { return v[1] == i; }, delegate(int i) { set(1, i); }); Row5(410, 62, new string[] { "\u064A\u062A\u0633\u0643\u0651\u0631", "\u064A\u0628\u0642\u0649 \u0645\u0641\u062A\u0648\u062D" }, delegate(int i) { return v[2] == i; }, delegate(int i) { set(2, i); });
      Row r = CapOf(picked.Known); if (r != null) { string[] w = new string[r.Pick.Length + 1]; w[0] = "\u0645\u062B\u0644\u0647\u0627"; for (int i = 1; i < w.Length; i++) w[i] = r.Word(i - 1) == "Unlimited" ? "\u0628\u062F\u0648\u0646" : r.Word(i - 1); Row5(520, 62, w, delegate(int i) { return v[3] == i; }, delegate(int i) { set(3, i); }); }
    }
    if (tool == TLook) {
      int[] v = Skin.Now; for (int i = 0; i < 6; i++) { int n = i; Btn b = Make(sub, Skin.Names[i], v[0] == i ? Skin.Colors[i] : Look.Grey, v[0] == i ? Look.Ink : Look.White, 23, 1036 - 158 - i * 168, 220, 158, 70, delegate { v[0] = n; Skin.Save(); Dress(); Lay(); dirty = true; }); b.Name = "Theme " + (i + 1); }
      string[][] w = { new string[] { "\u0637\u0627\u0641\u064A", "\u0647\u0627\u062F\u064A", "\u0633\u0631\u064A\u0639" }, new string[] { "100%", "92%", "84%", "74%" }, new string[] { "\u0635\u063A\u064A\u0631", "\u0639\u0627\u062F\u064A", "\u0643\u0628\u064A\u0631" } };
      for (int k = 0; k < 3; k++) { int at = k + 1, n = w[k].Length, wide = (1000 - (n - 1) * 10) / n; for (int i = 0; i < n; i++) { int to = i; Btn b = Chip(w[k][i], 23, 1036 - wide - i * (wide + 10), 344 + k * 118, wide, 62, v[at] == i, delegate { v[at] = to; Skin.Save(); Dress(); Lay(); dirty = true; }); b.Name = new string[] { "Lights ", "Clear ", "Size " }[k] + (i + 1); } }
      if (v[3] != sizeWas) Make(sub, "\u0627\u0641\u062A\u062D \u0627\u0644\u0645\u0646\u064A\u0648 \u0628\u0627\u0644\u062D\u062C\u0645 \u0627\u0644\u062C\u062F\u064A\u062F", Look.Amber, Look.Ink, 24, 24, 104, 0, 0, null).Show = false;
      if (v[3] != sizeWas) Make(sub, "\u0637\u0628\u0651\u0642 \u0627\u0644\u062D\u062C\u0645", Look.Amber, Look.Ink, 23, 170, 104, 180, 52, delegate { Again(); }).Name = "Apply size";
    }
    if (tool == TKeys) { int[] v = GameAim.Hud.ReadKeys(); for (int i = 0; i < 3; i++) { int n = i; Btn b = Make(sub, listen == i ? "\u0627\u0636\u063A\u0637 \u0627\u0644\u0632\u0631 \u0627\u0644\u062D\u064A\u0646..." : v[i] == 0 ? "\u0627\u062E\u062A\u0631 \u0632\u0631" : KeyName(v[i]), listen == i ? Look.Amber : v[i] == 0 ? Look.Grey : Look.White, listen == i || v[i] != 0 ? Look.Ink : Look.White, 24, 178, 200 + i * 132, 300, 74, delegate { listen = n; Lay(); dirty = true; }); b.Name = "Key " + (i + 1); if (v[i] != 0) { b = Make(sub, "\u0634\u064A\u0644\u0647", Look.Grey, Look.White, 21, 48, 200 + i * 132, 120, 74, delegate { v[n] = 0; GameAim.Hud.WriteKeys(v); Lay(); dirty = true; }); b.Name = "No key " + (i + 1); } } }
    if (tool == TBoot) {
      Pager(boots.Count, 7); for (int i = 0; i < 7 && sheetNo * 7 + i < boots.Count; i++) { Boot x = boots[sheetNo * 7 + i]; if (!x.Mine) continue; Btn b = Make(sub, x.On ? "\u0637\u0641\u0651\u0647" : "\u0634\u063A\u0651\u0644\u0647", x.On ? Look.Coral : Look.Mint, Look.Ink, 23, 38, 176 + i * 75 + 8, 150, 52, delegate { hint = Boots.Flip(x) ? "\u062A\u0645\u0627\u0645\u060C \u064A\u0628\u0627\u0646 \u0623\u0648\u0644 \u0645\u0627 \u062A\u0639\u064A\u062F \u062A\u0634\u063A\u064A\u0644 \u0627\u0644\u062C\u0647\u0627\u0632" : "\u0645\u0627 \u0642\u062F\u0631\u062A \u0623\u063A\u064A\u0651\u0631\u0647"; boots = Boots.All(); Lay(); dirty = true; }); b.Name = "Startup " + x.Name; }
    }
    if (tool == TNet) { Btn b = Make(sub, testing ? "\u0646\u0641\u062D\u0635..." : "\u0627\u0641\u062D\u0635 \u0627\u0644\u0646\u062A", Skin.Accent, Look.Ink, 22, 170, 104, 180, 52, delegate { Diagnose(); }); b.Name = "Test net"; b.On = !testing; b = Make(sub, "\u0627\u0645\u0633\u062D DNS", Look.Grey, Look.White, 22, 360, 104, 150, 52, delegate { hint = Win.Run("ipconfig.exe", "/flushdns", 8000) == 0 ? "\u0627\u0646\u0645\u0633\u062D DNS" : "\u0645\u0627 \u0636\u0628\u0637"; dirty = true; }); b.Name = "Flush"; }
    if (tool == TClean) { Btn b = Make(sub, sweeping ? "\u0644\u062D\u0638\u0629..." : trash > 0 ? "\u0646\u0638\u0651\u0641" : "\u0641\u062D\u0635", Look.Mint, Look.Ink, 34, 340, 520, 400, 96, delegate { if (trash <= 0) { Measure(); return; } Cover("\u0646\u0646\u0638\u0651\u0641 " + Broom.Size(trash) + "\u061F", "\u0645\u0644\u0641\u0627\u062A \u0645\u0624\u0642\u062A\u0629 \u062A\u0631\u0643\u062A\u0647\u0627 \u0627\u0644\u0628\u0631\u0627\u0645\u062C\u060C \u0648\u0645\u0627 \u062A\u0631\u062C\u0639 \u0628\u0639\u062F \u0627\u0644\u062D\u0630\u0641", false, Look.Amber, null, "\u0646\u0638\u0651\u0641", delegate { Hide(true); Sweep(); }, "\u0644\u0627"); }); b.Name = "Clean"; b.On = !sweeping; }
    if (tool == TQuick) {
      string[] n = { "\u0627\u0644\u0634\u0627\u0634\u0629", "\u0627\u0644\u0635\u0648\u062A", "\u0648\u0636\u0639 \u0627\u0644\u0644\u0639\u0628", "\u0627\u0644\u0643\u064A\u0628\u0648\u0631\u062F", "\u0627\u0644\u0646\u062A", "\u0628\u0644\u0648\u062A\u0648\u062B", "\u0627\u0644\u0645\u0627\u0648\u0633", "\u0627\u0644\u0637\u0627\u0642\u0629", "\u062A\u062D\u062F\u064A\u062B \u0648\u064A\u0646\u062F\u0648\u0632" }, to = { "display", "sound", "gaming-gamemode", "typing", "network", "bluetooth", "mousetouchpad", "powersleep", "windowsupdate" };
      for (int i = 0; i < 9; i++) { string u = "ms-settings:" + to[i]; Btn b = Make(sub, n[i], Look.Grey, Look.White, 28, W - 24 - 334 - i % 3 * 349, 190 + i / 3 * 164, 334, 148, delegate { if (!Open(u)) { hint = "\u0645\u0627 \u0627\u0646\u0641\u062A\u062D\u062A"; dirty = true; } }); b.Name = "Page " + to[i]; }
    }
  }
  void Pager(int all, int each) { int pages = Math.Max(1, (all + each - 1) / each); sheetNo = Math.Max(0, Math.Min(pages - 1, sheetNo)); if (pages < 2) return; for (int k = 0; k < 2; k++) { int way = k == 0 ? 1 : -1; Btn b = Make(sub, k == 0 ? "\u0627\u0644\u062A\u0627\u0644\u064A" : "\u0627\u0644\u0633\u0627\u0628\u0642", Look.Grey, Look.White, 21, 400 + k * 120, 104, 110, 52, delegate { sheetNo += way; Lay(); dirty = true; }); b.On = k == 0 ? sheetNo < pages - 1 : sheetNo > 0; } }
  string Mark() { return picked.Known != null ? picked.Known.Name : picked.Name; }
  static string Capped(Game g, string what) { return what == "" ? "\u062A\u063A\u064A\u0651\u0631\u060C \u0648\u064A\u0634\u062A\u063A\u0644 \u0623\u0648\u0644 \u0645\u0627 \u062A\u0641\u062A\u062D " + g.Name : what == "open" ? "\u0633\u0643\u0651\u0631 " + g.Name + " \u0623\u0648\u0644\u060C \u0648\u0628\u0639\u062F\u0647\u0627 \u063A\u064A\u0651\u0631\u0647\u0627" : what == "none" ? "\u0627\u0641\u062A\u062D " + g.Name + " \u0645\u0631\u0629 \u0623\u0648\u0644" : "\u0645\u0627 \u0642\u062F\u0631\u062A \u0623\u063A\u064A\u0651\u0631 \u0625\u0639\u062F\u0627\u062F\u0627\u062A " + g.Name; }

  // ---- the counter
  void SetHud(bool on, bool say) {
    int[] v = GameAim.Hud.Read(); v[0] = on ? 1 : 0; GameAim.Hud.Write(v); if (!on) { hint = ""; return; } bool count = (v[1] & 1) == 0 || GameAim.Hud.StartCount(self); Helper(); if (say) hint = count ? "\u064A\u0637\u0644\u0639 \u0628\u0639\u062F \u0644\u062D\u0638\u0629\u060C \u0648\u064A\u0628\u0642\u0649 \u0641\u0648\u0642 \u0627\u0644\u0644\u0639\u0628\u0629" : "\u0637\u0644\u0639 \u0628\u062F\u0648\u0646 FPS\u060C \u0644\u0623\u0646 FPS \u064A\u0628\u064A \u062A\u0636\u063A\u0637 Yes";
  }
  void Helper() { if (GameAim.Hud.Wanted() && !GameAim.Hud.Running()) GameAim.Hud.Start(self, "hud"); }

  // ---- games
  Game AsGame(Lib x) {
    if (x.Known != null) return x.Known;
    return new Game { Name = x.Name, Url = x.Url, Exe = "?", Color = ToolColors[TLib], NeedsEpic = x.From != "Steam", Shortcuts = new string[0], Keeps = new string[] { "EADesktop", "upc", "Battle.net", "GalaxyClient", "RiotClientServices" } };
  }
  Icon IconFor(Game g) { int i = Array.IndexOf(games, g); return i >= 0 ? icons[i] : g.Url != null && File.Exists(g.Url) ? Win.IconOf(g.Url, Look.S(124)) : null; }
  int[] Ready(Game g) {   // his own choices for this game, just before it opens
    int[] v = Shelf.Profile(g.Name); Shelf.Played(g.Name);
    if (v[0] != 0) SetHud(v[0] == 1, false); else if (GameAim.Hud.Read()[0] == 1) Helper();
    if (v[1] != 0) { dot[3] = v[1] == 1 ? 1 : 0; GameAim.Dot.Write(dot); if (dot[3] == 1 && !GameAim.Dot.Running()) Win.StartDot(self); }
    Row r = CapOf(g); if (r != null && v[3] > 0 && v[3] <= r.Pick.Length) Files.Write(g, new List<string>(r.Sets(v[3] - 1))); return v;
  }
  void AddGame() {
    string f = null; using (OpenFileDialog d = new OpenFileDialog()) { d.Title = "\u0627\u062E\u062A\u0631 \u0627\u0644\u0644\u0639\u0628\u0629"; d.Filter = "Games|*.exe;*.lnk;*.url"; d.DereferenceLinks = false; d.InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory); if (d.ShowDialog(this) == DialogResult.OK) f = d.FileName; }
    if (f != null) { Shelf.Add(Path.GetFileNameWithoutExtension(f).Replace("|", " "), f); OpenTool(TLib); hint = "\u0627\u0646\u0636\u0627\u0641\u062A"; }
  }
  static string Ago(long ticks) { TimeSpan t = DateTime.Now - new DateTime(ticks); return t.TotalMinutes < 60 ? "\u0644\u0639\u0628\u062A\u0647\u0627 \u0642\u0628\u0644 \u0634\u0648\u064A" : t.TotalHours < 24 && DateTime.Now.Date == new DateTime(ticks).Date ? "\u0644\u0639\u0628\u062A\u0647\u0627 \u0627\u0644\u064A\u0648\u0645" : t.TotalDays < 2 ? "\u0644\u0639\u0628\u062A\u0647\u0627 \u0623\u0645\u0633" : "\u0644\u0639\u0628\u062A\u0647\u0627 \u0642\u0628\u0644 " + (int)t.TotalDays + ((int)t.TotalDays < 11 ? " \u0623\u064A\u0627\u0645" : " \u064A\u0648\u0645"); }

  // ---- the look
  void Dress() {
    Look.Edge = Skin.Now[0] == 0 ? Color.FromArgb(46, 190, 210, 255) : Color.FromArgb(90, Skin.Colors[Skin.Now[0]]); double o = Skin.Clear[Skin.Now[2]]; if (Math.Abs(Opacity - o) > 0.001) Opacity = o;
    if (Skin.Now[0] == 0) { if (tint != null) { tint.Dispose(); tint = null; } return; }
    if (tint == null) tint = new Slab(ClientSize.Width, ClientSize.Height); Color c = Skin.Colors[Skin.Now[0]]; tint.G.CompositingMode = CompositingMode.SourceCopy; using (LinearGradientBrush b = new LinearGradientBrush(new Rectangle(0, -1, tint.W, tint.H + 2), Color.FromArgb(24, c), Color.FromArgb(8, c), LinearGradientMode.Vertical)) tint.G.FillRectangle(b, 0, 0, tint.W, tint.H); tint.G.Flush(); Slab.GdiFlush(); dirty = true;
  }
  void Shine() {   // lights that run around the window
    if (Skin.Now[1] == 0) return; double at = clock.Elapsed.TotalSeconds * (Skin.Now[1] == 1 ? .07 : .3); int w = frame.W, h = frame.H, n = 96; float all = 2f * (w + h), t = Math.Max(3f, 6f * Look.K);
    for (int i = 0; i < n; i++) using (SolidBrush b = new SolidBrush(Skin.Hue(at + i / (double)n))) {
      float a = all * i / n, z = all * (i + 1) / n + 1, e; float[] s = { 0, w, w + h, 2 * w + h, all };
      for (int k = 0; k < 4; k++) { float from = Math.Max(a, s[k]) - s[k], to = Math.Min(z, s[k + 1]) - s[k]; if (to <= from) continue; e = to - from; if (k == 0) frame.G.FillRectangle(b, from, 0, e, t); else if (k == 1) frame.G.FillRectangle(b, w - t, from, t, e); else if (k == 2) frame.G.FillRectangle(b, w - to, h - t, e, t); else frame.G.FillRectangle(b, 0, h - to, t, e); }
    }
    frame.G.Flush();
  }
  void Again() { try { ProcessStartInfo i = new ProcessStartInfo(self); i.UseShellExecute = true; Process.Start(i); } catch { } Close(); }

  // ---- keys
  static string KeyName(int k) { Keys b = (Keys)(k & 0xFFFF); string n = b >= Keys.D0 && b <= Keys.D9 ? b.ToString().Substring(1) : b == Keys.PageUp ? "PageUp" : b == Keys.PageDown ? "PageDown" : b.ToString(); return ((k & (int)Keys.Control) != 0 ? "Ctrl + " : "") + ((k & (int)Keys.Alt) != 0 ? "Alt + " : "") + ((k & (int)Keys.Shift) != 0 ? "Shift + " : "") + n; }
  protected override bool ProcessCmdKey(ref Message m, Keys k) {
    if (listen < 0 || page != PSub || tool != TKeys || cover) return base.ProcessCmdKey(ref m, k);
    Keys b = k & Keys.KeyCode; if (b == Keys.ControlKey || b == Keys.ShiftKey || b == Keys.Menu || b == Keys.LWin || b == Keys.RWin) return true;
    if (b == Keys.Escape) { listen = -1; Lay(); dirty = true; return true; } int[] v = GameAim.Hud.ReadKeys();
    bool lone = b >= Keys.F1 && b <= Keys.F11 || b == Keys.Insert || b == Keys.Home || b == Keys.End || b == Keys.PageUp || b == Keys.PageDown || b == Keys.Pause, pair = (k & (Keys.Control | Keys.Alt)) != 0 && (b >= Keys.A && b <= Keys.Z || b >= Keys.D0 && b <= Keys.D9 || b >= Keys.F1 && b <= Keys.F11) && k != (Keys.Alt | Keys.F4) && k != (Keys.Control | Keys.C) && k != (Keys.Control | Keys.V);
    if (!lone && !pair) hint = "\u0627\u062E\u062A\u0631 F1 \u0625\u0644\u0649 F11\u060C \u0623\u0648 Ctrl \u0645\u0639 \u062D\u0631\u0641"; else if (Array.Exists(v, delegate(int x) { return x == (int)k; }) && v[listen] != (int)k) hint = "\u0647\u0630\u0627 \u0627\u0644\u0632\u0631 \u0645\u0623\u062E\u0648\u0630\u060C \u0627\u062E\u062A\u0631 \u063A\u064A\u0631\u0647"; else { v[listen] = (int)k; GameAim.Hud.WriteKeys(v); listen = -1; hint = "\u062A\u0645\u0627\u0645\u060C \u0635\u0627\u0631 \u0634\u063A\u0627\u0644"; Helper(); }
    Lay(); dirty = true; return true;
  }

  // ---- the internet, once a second
  void Heard(int ms) {
    pings.Add(ms); if (pings.Count > 90) pings.RemoveAt(0); if (page != PSub) return; if (tool != TNet) { if (tool == THud || tool == TDash) dirty = true; return; }
    try {
      long got = 0, sent = 0; foreach (NetworkInterface n in NetworkInterface.GetAllNetworkInterfaces()) if (n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback && n.NetworkInterfaceType != NetworkInterfaceType.Tunnel && n.GetIPProperties().GatewayAddresses.Count > 0) { IPv4InterfaceStatistics s = n.GetIPv4Statistics(); got += s.BytesReceived; sent += s.BytesSent; }
      DateTime now = DateTime.UtcNow; double dt = (now - netAt).TotalSeconds; if (gotWas >= 0 && dt > .3 && dt < 10 && got >= gotWas && sent >= sentWas) { down = (got - gotWas) * 8 / dt / 1e6; up = (sent - sentWas) * 8 / dt / 1e6; } gotWas = got; sentWas = sent; netAt = now;
    } catch { } dirty = true;
  }

  // ---- the PC
  static string Reg(string path, string name) { try { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(path)) { object o = k == null ? null : k.GetValue(name); return o == null ? null : o.ToString().Trim(); } } catch { return null; } }
  string[][] Facts() {
    List<string[]> l = new List<string[]>(); string cpu = Reg("HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0", "ProcessorNameString"), card = null; if (cpu != null) cpu = System.Text.RegularExpressions.Regex.Replace(cpu.Replace("(R)", "").Replace("(TM)", "").Replace(" CPU", ""), "\\s+", " ");
    for (int i = 0; i < 16; i++) { string p = "SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}\\" + i.ToString("0000"), n = Reg(p, "DriverDesc"); if (n == null || n.StartsWith("Microsoft")) continue; long mem; string q = Reg(p, "HardwareInformation.qwMemorySize"); if (long.TryParse(q, out mem) && mem > 1L << 29) n += "  " + Math.Round(mem / 1073741824.0) + " GB"; if (card == null || !Win.RealCard(new string[] { card })) card = n; }
    l.Add(new string[] { "\u0627\u0644\u0645\u0639\u0627\u0644\u062C", (cpu ?? "?") }); l.Add(new string[] { "\u0643\u0631\u062A \u0627\u0644\u0634\u0627\u0634\u0629", card ?? "?" }); l.Add(new string[] { "\u0627\u0644\u0631\u0627\u0645", Math.Round(Win.Memory().Total / 1073741824.0) + " GB" }); Rectangle s = Screen.PrimaryScreen.Bounds; l.Add(new string[] { "\u0627\u0644\u0634\u0627\u0634\u0629", s.Width + " x " + s.Height + "   " + rate + " Hz" });
    try { DriveInfo d = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)); l.Add(new string[] { "\u0627\u0644\u0642\u0631\u0635", d.AvailableFreeSpace / 1073741824 + " GB free / " + d.TotalSize / 1073741824 + " GB" }); } catch { }
    string cv = "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion", w = Reg(cv, "ProductName") ?? "Windows"; int build; if (int.TryParse(Reg(cv, "CurrentBuildNumber"), out build) && build >= 22000) w = w.Replace("Windows 10", "Windows 11"); l.Add(new string[] { "\u0627\u0644\u0646\u0638\u0627\u0645", w + "  " + Reg(cv, "DisplayVersion") }); return l.ToArray();
  }
  void Measure() { sweeping = true; Thread t = new Thread(delegate() { int n = 0; long s = 0; try { s = Broom.Go(false, out n); } catch { } Later(delegate { trash = s; trashFiles = n; sweeping = false; if (page == PSub && tool == TClean) Lay(); dirty = true; }); }); t.IsBackground = true; t.Start(); if (page == PSub && tool == TClean) Lay(); dirty = true; }
  void Sweep() { sweeping = true; Lay(); Thread t = new Thread(delegate() { int n = 0; long s = 0; try { s = Broom.Go(true, out n); } catch { } Later(delegate { hint = "\u062A\u0646\u0638\u0651\u0641 " + Broom.Size(s); trash = 0; trashFiles = 0; sweeping = false; if (page == PSub && tool == TClean) Lay(); dirty = true; }); }); t.IsBackground = true; t.Start(); dirty = true; }

  // ---------------------------------------------------------------- drawing the tools
  void DrawDoor(Graphics g, Btn b) {
    int i = int.Parse(b.Name.Substring(5)) - 1; Rectangle r = b.R; Look.Fill(g, r, 18, Color.FromArgb(185, 12, 18, 36)); Look.Line(g, r, 18, Color.FromArgb(150, ToolColors[i]), Math.Max(1f, 2f * Look.K));
    Rectangle d = new Rectangle(r.X + (r.Width - Look.S(116)) / 2, r.Y + Look.S(32), Look.S(116), Look.S(116)); Look.Disc(g, d, Color.FromArgb(46, ToolColors[i])); ToolIcon(g, DoorIcon[i], d.X + d.Width / 2f, d.Y + d.Height / 2f, ToolColors[i]);
    Look.Text(g, ToolNames[i], 27, new Rectangle(r.X + Look.S(8), r.Y + Look.S(170), r.Width - Look.S(16), Look.S(48)), Look.White, Look.Mid, true); Look.Text(g, ToolDoes[i], 18, new Rectangle(r.X + Look.S(8), r.Y + Look.S(222), r.Width - Look.S(16), Look.S(34)), Look.Muted, Look.Mid, true);
  }
  static void ToolIcon(Graphics g, int i, float x, float y, Color c) {
    float u = Look.K; Func<double, double, PointF> P = delegate(double a, double b) { return new PointF(x + (float)a * u, y + (float)b * u); };
    using (Pen p = new Pen(c, 5f * u)) using (SolidBrush s = new SolidBrush(c)) {
      p.StartCap = p.EndCap = LineCap.Round; p.LineJoin = LineJoin.Round;
      if (i == 0) { g.DrawArc(p, x - 32 * u, y - 24 * u, 64 * u, 64 * u, 180, 180); g.DrawLine(p, P(0, 10), P(15, -9)); g.FillEllipse(s, x - 6 * u, y + 4 * u, 12 * u, 12 * u); }
      if (i == 1) { for (int k = 0; k < 4; k++) g.FillRectangle(s, x + (-30 + k * 16) * u, y + (18 - k * 10) * u, 11 * u, (6 + k * 10) * u); g.DrawLine(p, P(-34, -22), P(34, -22)); }
      if (i == 2) for (int k = 0; k < 4; k++) using (GraphicsPath q = Look.Round(new RectangleF(x + (k % 2 == 0 ? -29 : 4) * u, y + (k < 2 ? -29 : 4) * u, 25 * u, 25 * u), 6 * u)) if (k == 1) g.FillPath(s, q); else g.DrawPath(p, q);
      if (i == 3) { Color[] m = { Look.Coral, Look.Amber, Look.Mint, Color.FromArgb(0x5B, 0xB8, 0xF5) }; g.DrawEllipse(p, x - 31 * u, y - 31 * u, 62 * u, 62 * u); for (int k = 0; k < 4; k++) using (SolidBrush z = new SolidBrush(m[k])) { double a = -2.6 + k * .8; g.FillEllipse(z, x + (float)(Math.Cos(a) * 17 - 6) * u, y + (float)(Math.Sin(a) * 17 - 6) * u, 12 * u, 12 * u); } }
      if (i == 4) { using (GraphicsPath q = Look.Round(new RectangleF(x - 36 * u, y - 22 * u, 72 * u, 44 * u), 8 * u)) g.DrawPath(p, q); for (int k = 0; k < 10; k++) g.FillRectangle(s, x + (-25 + k % 5 * 11) * u, y + (k < 5 ? -12 : -2) * u, 6 * u, 6 * u); g.DrawLine(p, P(-14, 12), P(14, 12)); }
      if (i == 5) { for (int k = 0; k < 3; k++) g.DrawArc(p, x - (12 + k * 12) * u, y + (6 - k * 12) * u, (24 + k * 24) * u, (24 + k * 24) * u, 225, 90); g.FillEllipse(s, x - 5 * u, y + 17 * u, 10 * u, 10 * u); }
      if (i == 6) { using (GraphicsPath q = Look.Round(new RectangleF(x - 33 * u, y - 28 * u, 66 * u, 42 * u), 6 * u)) g.DrawPath(p, q); g.DrawLine(p, P(0, 16), P(0, 28)); g.DrawLine(p, P(-16, 28), P(16, 28)); }
      if (i == 7) { g.DrawArc(p, x - 26 * u, y - 24 * u, 52 * u, 52 * u, 300, 300); g.DrawLine(p, P(0, -32), P(0, -4)); }
      if (i == 8) { g.DrawLine(p, P(24, -30), P(2, -2)); g.FillPolygon(s, new PointF[] { P(-6, -8), P(10, 6), P(-6, 30), P(-32, 12) }); }
      if (i == 10) { using (GraphicsPath q = Look.Round(new RectangleF(x - 21 * u, y - 32 * u, 42 * u, 64 * u), 21 * u)) g.DrawPath(p, q); g.DrawLine(p, P(0, -18), P(0, -6)); }
      if (i == 11) { g.DrawArc(p, x - 25 * u, y - 25 * u, 50 * u, 50 * u, 200, 290); g.FillPolygon(s, new PointF[] { P(-36, -12), P(-12, -8), P(-29, 9) }); g.DrawLine(p, P(0, -11), P(0, 2)); g.DrawLine(p, P(0, 2), P(9, 7)); }
      if (i == 12) { g.DrawEllipse(p, x - 28 * u, y - 28 * u, 40 * u, 40 * u); p.Width = 8 * u; g.DrawLine(p, P(12, 12), P(28, 28)); }
      if (i == 13) { g.FillRectangle(s, x - 26 * u, y - 14 * u, 40 * u, 40 * u); g.FillEllipse(s, x - 15 * u, y - 29 * u, 18 * u, 18 * u); g.FillEllipse(s, x + 11 * u, y - 3 * u, 18 * u, 18 * u); }
      if (i == 14) { g.FillEllipse(s, x - 13 * u, y - 30 * u, 26 * u, 26 * u); g.FillPie(s, x - 27 * u, y + 2 * u, 54 * u, 52 * u, 180, 180); }
      if (i == 15) g.FillPolygon(s, new PointF[] { P(6, -32), P(-20, 5), P(-2, 5), P(-8, 32), P(20, -7), P(2, -7) });
      if (i == 16) { using (GraphicsPath q = Look.Round(new RectangleF(x - 34 * u, y - 20 * u, 68 * u, 42 * u), 20 * u)) g.DrawPath(p, q); g.DrawLine(p, P(-22, 1), P(-8, 1)); g.DrawLine(p, P(-15, -6), P(-15, 8)); g.FillEllipse(s, x + 9 * u, y - 5 * u, 12 * u, 12 * u); }
      if (i == 17) { g.DrawEllipse(p, x - 22 * u, y - 22 * u, 44 * u, 44 * u); g.DrawLine(p, P(-34, 0), P(-14, 0)); g.DrawLine(p, P(14, 0), P(34, 0)); g.DrawLine(p, P(0, -34), P(0, -14)); g.DrawLine(p, P(0, 14), P(0, 34)); }
      if (i == 18) for (int k = 0; k < 2; k++) { using (GraphicsPath q = Look.Round(new RectangleF(x - 32 * u, y + (-28 + k * 32) * u, 64 * u, 24 * u), 12 * u)) if (k == 0) g.FillPath(s, q); else g.DrawPath(p, q); using (SolidBrush z = new SolidBrush(k == 0 ? Color.FromArgb(255, 20, 22, 32) : c)) g.FillEllipse(z, x + (k == 0 ? 12 : -28) * u, y + (-24 + k * 32) * u, 16 * u, 16 * u); }
      if (i == 9) { for (int k = 0; k < 3; k++) { int a = k == 1 ? 12 : -12; g.DrawLine(p, P(-30, -20 + k * 20), P(30, -20 + k * 20)); g.FillEllipse(s, x + (a - 9) * u, y + (-29 + k * 20) * u, 18 * u, 18 * u); } }
    }
  }
  void Band(Graphics g, string s, int y) { Look.Text(g, s, 24, Look.R(444, y, 612, 36), Look.White, Look.End, true); }
  void DrawHub(Graphics g) { Foot(g); }
  void DrawSub(Graphics g) {
    string name = tool == TProfile ? "\u0628\u0631\u0648\u0641\u0627\u064A\u0644" : ToolNames[tool], say = hint; Look.Text(g, name, 38, Look.R(660, 100, 396, 60), Look.White, Look.End, true);
    if (tool == THud) {
      Rectangle v = Look.R(24, 176, 400, 404); Color a = Color.FromArgb(255, 122, 146, 172), z = Color.FromArgb(255, 206, 190, 160); using (GraphicsPath p = Look.Round(new RectangleF(v.X, v.Y, v.Width - 1, v.Height - 1), Look.S(20))) { Region was = g.Clip; g.SetClip(p); using (LinearGradientBrush b = new LinearGradientBrush(v, a, z, LinearGradientMode.Vertical)) g.FillRectangle(b, v); using (SolidBrush b = new SolidBrush(Color.FromArgb(255, 88, 78, 66))) g.FillRectangle(b, v.X, v.Y + v.Height * 62 / 100, v.Width, v.Height); g.Clip = was; } Look.Line(g, v, 20, Look.Edge, Math.Max(1f, 2f * Look.K));
      int[] h = GameAim.Hud.Read(), n = { -1, meter == null ? -1 : meter.Cpu, meter == null ? -1 : meter.Gpu, meter == null ? -1 : meter.Ram, meter == null ? -1 : meter.Ping }; using (Bitmap b = GameAim.Hud.Draw(h, Look.K, n)) if (b != null) g.DrawImage(b, h[2] % 2 == 0 ? v.X + Look.S(16) : v.Right - Look.S(16) - b.Width, h[2] < 2 ? v.Y + Look.S(16) : v.Bottom - Look.S(16) - b.Height, b.Width, b.Height);
      Band(g, "\u0648\u0634 \u064A\u0628\u064A\u0646", 172); Band(g, "\u0627\u0644\u0645\u0643\u0627\u0646", 284); Band(g, "\u0627\u0644\u062D\u062C\u0645", 396); Band(g, "\u0627\u0644\u0644\u0648\u0646", 508); Look.Glass(g, Look.R(444, 636, 612, 56), 14); Look.Text(g, "\u0645\u0627 \u0637\u0644\u0639 \u0641\u064A \u0627\u0644\u0644\u0639\u0628\u0629\u061F \u062E\u0644\u0647\u0627 Borderless \u0628\u062F\u0644 Fullscreen", 20, Look.R(460, 636, 580, 56), Look.White, Look.Mid, true); if (say == "") say = "FPS \u064A\u0637\u0644\u0628 \u0645\u0646\u0643 Yes\u060C \u0644\u0623\u0646\u0647 \u064A\u0642\u0631\u0627 \u0645\u0646 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632. \u0645\u0627 \u064A\u062F\u062E\u0644 \u0641\u064A \u0645\u0644\u0641\u0627\u062A \u0627\u0644\u0644\u0639\u0628\u0629";
    }
    if (tool == TCap) {
      int y = 176; string other = ""; foreach (Game q in games) { if (CapOf(q) == null) { other += (other == "" ? "" : "\u060C ") + q.Name; continue; } Look.Glass(g, Look.R(24, y, 1032, 146), 18); Look.Text(g, q.Name, 28, Look.R(48, y + 8, 500, 48), Look.White, Look.Start, false); Look.Text(g, Files.Read(q) ? "" : "\u0627\u0641\u062A\u062D\u0647\u0627 \u0645\u0631\u0629 \u0623\u0648\u0644", 20, Look.R(600, y + 8, 436, 48), Look.Amber, Look.End, true); y += 158; }
      Look.Glass(g, Look.R(24, y, 1032, 150), 18); Look.Text(g, "\u0627\u0644\u0628\u0627\u0642\u064A \u062A\u063A\u064A\u0651\u0631\u0647 \u0645\u0646 \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629", 24, Look.R(48, y + 14, 988, 44), Look.White, Look.End, true); Look.Text(g, other.Replace("\u060C ", "   -   "), 22, Look.R(48, y + 62, 988, 36), Look.Muted, Look.End, false); Look.Text(g, "\u0645\u0646 \u0635\u0641\u062D\u0629 \u0625\u0639\u062F\u0627\u062F\u0627\u062A \u0627\u0644\u0634\u0627\u0634\u0629 \u0623\u0648 \u0627\u0644\u062C\u0631\u0627\u0641\u064A\u0643\u0633", 20, Look.R(48, y + 100, 988, 36), Look.Muted, Look.End, true); if (say == "") say = "\u062D\u0637 \u0627\u0644\u0631\u0642\u0645 \u0646\u0641\u0633 \u0633\u0631\u0639\u0629 \u0634\u0627\u0634\u062A\u0643: " + rate;
    }
    if (tool == TLib) {
      for (int i = 0; i < 7 && sheetNo * 7 + i < lib.Count; i++) { Lib x = lib[sheetNo * 7 + i]; Rectangle r = Look.R(24, 176 + i * 75, 1032, 68); Look.Glass(g, r, 16); Rectangle d = new Rectangle(r.Right - Look.S(62), r.Y + Look.S(9), Look.S(50), Look.S(50)); if (x.Known != null) DrawPicture(g, x.Known, d); else { Look.Disc(g, d, ToolColors[Math.Abs(x.Name.Length * 7 + x.Name[0]) % 9]); Look.Text(g, x.Name.Substring(0, 1).ToUpper(), 26, d, Look.Ink, Look.Mid, false); } Look.Text(g, x.Name, 24, new Rectangle(r.X + Look.S(700), r.Y, Look.S(258), r.Height), Look.White, Look.End, false); Look.Text(g, x.Last > 0 ? Ago(x.Last) : x.From, 17, new Rectangle(r.X + Look.S(546), r.Y, Look.S(148), r.Height), x.Last > 0 ? Look.Mint : Look.Muted, Look.Mid, true); }
      if (lib.Count == 0) Look.Text(g, "\u0645\u0627 \u0644\u0642\u064A\u062A \u0623\u0644\u0639\u0627\u0628. \u0627\u0636\u063A\u0637 \u00AB\u0623\u0636\u0641 \u0644\u0639\u0628\u0629\u00BB", 28, Look.R(24, 360, 1032, 60), Look.White, Look.Mid, true); if (say == "") say = "\u0622\u062E\u0631 \u0644\u0639\u0628\u0629 \u0644\u0639\u0628\u062A\u0647\u0627 \u062A\u0637\u0644\u0639 \u0641\u0648\u0642";
    }
    if (tool == TProfile) {
      Look.Glass(g, Look.R(24, 176, 1032, 430), 18); string[] w = { "\u0627\u0644\u0639\u062F\u0627\u062F", "\u0646\u0642\u0637\u0629 \u0627\u0644\u0625\u064A\u0645", "\u0627\u0644\u0645\u062A\u0635\u0641\u062D", "\u062D\u062F \u0627\u0644\u0641\u0631\u064A\u0645\u0627\u062A" }; for (int i = 0; i < (CapOf(picked.Known) != null ? 4 : 3); i++) Look.Text(g, w[i], 28, Look.R(48, 190 + i * 110, 380, 62), Look.White, Look.Mid, true); Look.Text(g, picked.Name, 26, Look.R(170, 104, 480, 52), Look.Amber, Look.Mid, false); if (say == "") say = "\u0647\u0630\u0627 \u064A\u0635\u064A\u0631 \u0644\u062D\u0627\u0644\u0647 \u0643\u0644 \u0645\u0627 \u062A\u0641\u062A\u062D \u0627\u0644\u0644\u0639\u0628\u0629 \u0645\u0646 \u0627\u0644\u0645\u0646\u064A\u0648";
    }
    if (tool == TLook) { string[] w = { "\u0627\u0644\u0644\u0648\u0646", "\u0623\u0636\u0648\u0627\u0621 RGB", "\u0627\u0644\u0634\u0641\u0627\u0641\u064A\u0629", "\u0627\u0644\u062D\u062C\u0645" }; for (int i = 0; i < 4; i++) { Look.Glass(g, Look.R(24, i == 0 ? 172 : 298 + (i - 1) * 118, 1032, i == 0 ? 122 : 114), 18); Look.Text(g, w[i], 23, Look.R(600, i == 0 ? 178 : 302 + (i - 1) * 118, 436, 38), Look.White, Look.End, true); } if (say == "") say = Skin.Now[3] != sizeWas ? "\u0627\u0636\u063A\u0637 \u00AB\u0637\u0628\u0651\u0642 \u0627\u0644\u062D\u062C\u0645\u00BB \u0648\u064A\u0641\u062A\u062D \u0627\u0644\u0645\u0646\u064A\u0648 \u0645\u0646 \u062C\u062F\u064A\u062F" : "RGB \u064A\u062F\u0648\u0631 \u0639\u0644\u0649 \u0623\u0637\u0631\u0627\u0641 \u0627\u0644\u0645\u0646\u064A\u0648"; }
    if (tool == TKeys) { string[] w = { "\u064A\u0637\u0644\u0651\u0639 \u0627\u0644\u0639\u062F\u0627\u062F \u0648\u064A\u062E\u0641\u064A\u0647", "\u064A\u0637\u0644\u0651\u0639 \u0646\u0642\u0637\u0629 \u0627\u0644\u0625\u064A\u0645 \u0648\u064A\u062E\u0641\u064A\u0647\u0627", "\u064A\u0641\u062A\u062D \u0627\u0644\u0645\u0646\u064A\u0648" }; for (int i = 0; i < 3; i++) { Look.Glass(g, Look.R(24, 176 + i * 132, 1032, 120), 18); Look.Text(g, w[i], 28, Look.R(500, 176 + i * 132, 532, 120), Look.White, Look.End, true); } if (say == "") say = "\u062A\u0634\u062A\u063A\u0644 \u0648\u0623\u0646\u062A \u062F\u0627\u062E\u0644 \u0627\u0644\u0644\u0639\u0628\u0629. \u0625\u0630\u0627 \u0637\u0641\u064A\u062A \u0627\u0644\u062C\u0647\u0627\u0632\u060C \u0627\u0641\u062A\u062D \u0627\u0644\u0645\u0646\u064A\u0648 \u0645\u0631\u0629"; }
    if (tool == TNet) DrawNet(g, ref say);
    if (tool == TBoot) {
      for (int i = 0; i < 7 && sheetNo * 7 + i < boots.Count; i++) { Boot x = boots[sheetNo * 7 + i]; Rectangle r = Look.R(24, 176 + i * 75, 1032, 68); Look.Glass(g, r, 16); Look.Text(g, x.Name, 25, new Rectangle(r.X + Look.S(480), r.Y, Look.S(500), r.Height), Look.White, Look.End, false); Look.Disc(g, new Rectangle(r.Right - Look.S(38), r.Y + Look.S(25), Look.S(18), Look.S(18)), x.On ? Look.Mint : Look.Grey); Look.Text(g, x.Mine ? (x.On ? "\u064A\u0641\u062A\u062D \u0645\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632" : "\u0637\u0627\u0641\u064A") : x.On ? "\u062D\u0642 \u0627\u0644\u0646\u0638\u0627\u0645\u060C \u062E\u0644\u0647" : "\u062D\u0642 \u0627\u0644\u0646\u0638\u0627\u0645\u060C \u0637\u0627\u0641\u064A", 19, new Rectangle(r.X + Look.S(180), r.Y, Look.S(290), r.Height), Look.Muted, Look.Mid, true); }
      if (boots.Count == 0) Look.Text(g, "\u0645\u0627 \u0641\u064A\u0647 \u0628\u0631\u0627\u0645\u062C \u062A\u0641\u062A\u062D \u0645\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", 28, Look.R(24, 360, 1032, 60), Look.White, Look.Mid, true); if (say == "") say = "\u0637\u0641\u0651 \u0627\u0644\u0644\u064A \u0645\u0627 \u062A\u062D\u062A\u0627\u062C\u0647 \u0639\u0646\u062F \u0627\u0644\u062A\u0634\u063A\u064A\u0644. \u0627\u0644\u0628\u0631\u0646\u0627\u0645\u062C \u0646\u0641\u0633\u0647 \u0645\u0627 \u064A\u0646\u062D\u0630\u0641";
    }
    if (tool == TClean) {
      Look.Glass(g, Look.R(240, 190, 600, 460), 24); ToolIcon(g, 8, Look.R(540, 0, 1, 1).X, Look.S(256), ToolColors[TClean]); Look.Text(g, sweeping || trash < 0 ? "\u0646\u062D\u0633\u0628..." : trash == 0 ? "\u0646\u0638\u064A\u0641" : Broom.Size(trash), 64, Look.R(260, 316, 560, 96), Look.White, Look.Mid, true); Look.Text(g, sweeping || trash <= 0 ? "\u0645\u0644\u0641\u0627\u062A \u0627\u0644\u0628\u0631\u0627\u0645\u062C \u0627\u0644\u0645\u0624\u0642\u062A\u0629" : "\u0641\u064A " + trashFiles.ToString("#,0") + " \u0645\u0644\u0641 \u0645\u0624\u0642\u062A", 24, Look.R(260, 420, 560, 50), Look.Muted, Look.Mid, true); if (say == "") say = "\u064A\u0645\u0633\u062D \u0627\u0644\u0645\u0624\u0642\u062A \u0627\u0644\u0644\u064A \u0623\u0642\u062F\u0645 \u0645\u0646 \u064A\u0648\u0645\u064A\u0646 \u0628\u0633. \u0635\u0648\u0631\u0643 \u0648\u0623\u0644\u0639\u0627\u0628\u0643 \u0645\u0627 \u062A\u0646\u0644\u0645\u0633";
    }
    DrawMore(g, ref say);
    if (tool == TQuick && say == "") say = "\u0627\u0636\u063A\u0637\u060C \u0648\u062A\u0641\u062A\u062D \u0644\u0643 \u0635\u0641\u062D\u0629 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0639\u0644\u0649 \u0637\u0648\u0644";
    Look.Glass(g, Look.R(24, CheckY, W - 48, 48), 14); Look.Text(g, say, 20, Look.R(40, CheckY, W - 80, 48), Look.White, Look.Mid, true);
  }
  static string Awake() { double h = Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency / 3600; return h < 1 ? "\u0623\u0642\u0644 \u0645\u0646 \u0633\u0627\u0639\u0629" : h < 48 ? (int)h + " \u0633\u0627\u0639\u0629" : (int)(h / 24) + " \u064A\u0648\u0645\u060C \u0623\u0639\u062F \u062A\u0634\u063A\u064A\u0644\u0647"; }
  void DrawNet(Graphics g, ref string say) {
    Rectangle r = Look.R(24, 176, 1032, 330); Look.Glass(g, r, 18); int top = 100, lost = 0, n = 0; long sum = 0; int min = int.MaxValue, max = 0; foreach (int v in pings) if (v < 0) lost++; else { n++; sum += v; min = Math.Min(min, v); max = Math.Max(max, v); top = Math.Max(top, v + 20); }
    Rectangle a = new Rectangle(r.X + Look.S(70), r.Y + Look.S(24), r.Width - Look.S(94), r.Height - Look.S(48)); using (Pen p = new Pen(Color.FromArgb(50, 255, 255, 255), Math.Max(1f, Look.K))) for (int i = 0; i < 5; i++) { int y = a.Bottom - a.Height * i / 4; g.DrawLine(p, a.X, y, a.Right, y); Look.Text(g, (top * i / 4).ToString(), 16, new Rectangle(r.X + Look.S(8), y - Look.S(12), Look.S(54), Look.S(24)), Look.Muted, Look.End, false); }
    using (Pen p = new Pen(ToolColors[TNet], 4f * Look.K)) using (SolidBrush bad = new SolidBrush(Look.Coral)) { p.LineJoin = LineJoin.Round; List<PointF> l = new List<PointF>(); for (int i = 0; i <= pings.Count; i++) { int v = i < pings.Count ? pings[i] : -1; float x = a.Right - (pings.Count - 1 - i) * a.Width / 89f; if (v >= 0) l.Add(new PointF(x, a.Bottom - a.Height * v / (float)top)); else { if (l.Count > 1) g.DrawLines(p, l.ToArray()); l.Clear(); if (i < pings.Count) g.FillRectangle(bad, x - 2 * Look.K, a.Y, 4 * Look.K, a.Height); } } }
    string[] w = { "\u0627\u0644\u0628\u0646\u0642", "\u0627\u0644\u0641\u0631\u0642", "\u0627\u0644\u0636\u0627\u064A\u0639", "\u0627\u0644\u062A\u062D\u0645\u064A\u0644", "\u0627\u0644\u0631\u0641\u0639" }, z = { n == 0 ? "--" : sum / n + " ms", n == 0 ? "--" : max - min + " ms", pings.Count == 0 ? "--" : lost * 100 / pings.Count + "%", Mb(down), Mb(up) }; Color[] c = { n == 0 || sum / n > 120 ? Look.Coral : sum / n > 60 ? Look.Amber : Look.Mint, max - min > 80 ? Look.Coral : max - min > 30 ? Look.Amber : Look.Mint, lost > 1 ? Look.Coral : lost == 1 ? Look.Amber : Look.Mint, Look.White, Look.White };
    for (int i = 0; i < 5; i++) { Rectangle q = Look.R(TileX0(i), 520, TileW, 176); Look.Glass(g, q, 18); Look.Text(g, w[i], 24, new Rectangle(q.X, q.Y + Look.S(20), q.Width, Look.S(44)), Look.Muted, Look.Mid, true); Look.Text(g, z[i], 36, new Rectangle(q.X + Look.S(8), q.Y + Look.S(76), q.Width - Look.S(16), Look.S(70)), c[i], Look.Mid, false); }
    if (health != null) for (int i = 0; i < health.Length && i < 4; i++) { Rectangle q = Look.R(1056 - 20 - 236 - i * 244, 190, 236, 64); Look.Fill(g, q, 12, Color.FromArgb(240, 18, 20, 30)); Look.Line(g, q, 12, Tone(health[i][2]), Math.Max(1f, 2f * Look.K)); Look.Text(g, health[i][0], 17, Of(q, 10, 2, 216, 28), Look.Muted, Look.Mid, true); Look.Text(g, health[i][1], 19, Of(q, 10, 28, 216, 32), Tone(health[i][2]), Look.Mid, true); }
    if (say == "") say = n == 0 ? "\u0645\u0627 \u0641\u064A\u0647 \u0646\u062A" : max - min > 80 || lost > 1 ? "\u0646\u062A\u0643 \u064A\u0642\u0637\u0651\u0639. \u062C\u0631\u0651\u0628 \u0633\u0644\u0643 \u0628\u062F\u0644 \u0627\u0644\u0648\u0627\u064A \u0641\u0627\u064A" : "\u0627\u0644\u062A\u062D\u0645\u064A\u0644 \u0648\u0627\u0644\u0631\u0641\u0639 \u0647\u0646\u0627 \u0627\u0644\u0644\u064A \u064A\u0635\u064A\u0631 \u0627\u0644\u062D\u064A\u0646\u060C \u0645\u0648 \u0623\u0642\u0635\u0649 \u0633\u0631\u0639\u0629 \u0646\u062A\u0643";
  }
  static string Mb(double v) { return v.ToString(v < 10 ? "0.0" : "0", System.Globalization.CultureInfo.InvariantCulture) + " Mb"; }
}

// ------------------------------------------------------------------ the diary: every change the menu makes, newest first
static class Diary {
  static readonly string Note = Path.Combine(Badge.Dir, "log.txt");
  public static void Add(string what) { try { Directory.CreateDirectory(Badge.Dir); List<string> l = new List<string>(Read()); l.Insert(0, DateTime.Now.ToString("dd/MM HH:mm", System.Globalization.CultureInfo.InvariantCulture) + "|" + what.Replace("|", " ")); if (l.Count > 120) l.RemoveRange(120, l.Count - 120); File.WriteAllLines(Note, l.ToArray()); } catch { } }
  public static string[] Read() { try { return File.ReadAllLines(Note); } catch { return new string[0]; } }
}

// ------------------------------------------------------------------ single tweaks: each one is a few values of this user, so no administrator is needed, and each goes back on its own
class Tw { public string Id, Name, Does; public int Kind; public string[] Sets; }   // Kind: 0 games, 1 speed, 2 mouse and keyboard, 3 privacy. A set = "key|value name|d or s|on|what Windows has by itself (- = nothing)"
static class One {
  const string CV = "Software\\Microsoft\\Windows\\CurrentVersion\\", CDM = CV + "ContentDeliveryManager", Bar = "Software\\Microsoft\\GameBar", Acc = "Control Panel\\Accessibility\\";
  static readonly string Note = Path.Combine(Badge.Dir, "single.txt");
  static Tw T(string id, int kind, string name, string does, params string[] sets) { return new Tw { Id = id, Kind = kind, Name = name, Does = does, Sets = sets }; }
  public static readonly Tw[] All = {
    T("gamemode", 0, "\u0648\u0636\u0639 \u0627\u0644\u0644\u0639\u0628 Game Mode", "\u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u064A\u0642\u062F\u0651\u0645 \u0627\u0644\u0644\u0639\u0628\u0629 \u0639\u0644\u0649 \u063A\u064A\u0631\u0647\u0627", Bar + "|AutoGameModeEnabled|d|1|-", Bar + "|AllowAutoGameMode|d|1|-"),
    T("dvr", 0, "\u0648\u0642\u0651\u0641 \u062A\u0633\u062C\u064A\u0644 Xbox", "\u0645\u0627 \u064A\u0633\u062C\u0644 \u0628\u0627\u0644\u062E\u0641\u0627 \u0648\u0623\u0646\u062A \u062A\u0644\u0639\u0628", "System\\GameConfigStore|GameDVR_Enabled|d|0|1", CV + "GameDVR|AppCaptureEnabled|d|0|1"),
    T("nexus", 0, "\u0632\u0631 \u0627\u0644\u064A\u062F \u0645\u0627 \u064A\u0641\u062A\u062D Xbox", "\u0639\u0634\u0627\u0646 \u0645\u0627 \u062A\u0637\u0644\u0639 \u0644\u0643 \u0648\u0623\u0646\u062A \u062A\u0644\u0639\u0628", Bar + "|UseNexusForGameBarEnabled|d|0|-"),
    T("anim", 1, "\u0628\u062F\u0648\u0646 \u062D\u0631\u0643\u0627\u062A", "\u0627\u0644\u0646\u0648\u0627\u0641\u0630 \u062A\u0641\u062A\u062D \u0639\u0644\u0649 \u0637\u0648\u0644", "Control Panel\\Desktop\\WindowMetrics|MinAnimate|s|0|1", CV + "Explorer\\Advanced|TaskbarAnimations|d|0|1"),
    T("glass", 1, "\u0628\u062F\u0648\u0646 \u0634\u0641\u0627\u0641\u064A\u0629", "\u064A\u062E\u0641\u0641 \u0639\u0644\u0649 \u0643\u0631\u062A \u0627\u0644\u0634\u0627\u0634\u0629", CV + "Themes\\Personalize|EnableTransparency|d|0|1"),
    T("menus", 1, "\u0642\u0648\u0627\u0626\u0645 \u0623\u0633\u0631\u0639", "\u0645\u0627 \u062A\u0633\u062A\u0646\u0649 \u0627\u0644\u0642\u0627\u0626\u0645\u0629 \u062A\u0641\u062A\u062D", "Control Panel\\Desktop|MenuShowDelay|s|10|400"),
    T("back", 1, "\u0648\u0642\u0651\u0641 \u0628\u0631\u0627\u0645\u062C \u0627\u0644\u062E\u0644\u0641\u064A\u0629", "\u0628\u0631\u0627\u0645\u062C \u0627\u0644\u0645\u062A\u062C\u0631 \u0645\u0627 \u062A\u0634\u062A\u063A\u0644 \u0628\u0627\u0644\u062E\u0641\u0627", CV + "BackgroundAccessApplications|GlobalUserDisabled|d|1|-"),
    T("accel", 2, "\u0648\u0642\u0651\u0641 \u062A\u0633\u0627\u0631\u0639 \u0627\u0644\u0645\u0627\u0648\u0633", "\u0627\u0644\u0625\u064A\u0645 \u064A\u0635\u064A\u0631 \u062B\u0627\u0628\u062A", "Control Panel\\Mouse|MouseSpeed|s|0|1", "Control Panel\\Mouse|MouseThreshold1|s|0|6", "Control Panel\\Mouse|MouseThreshold2|s|0|10"),
    T("sticky", 2, "\u0648\u0642\u0651\u0641 Sticky Keys", "Shift \u0645\u0627 \u064A\u0637\u0644\u0651\u0639 \u0644\u0643 \u0631\u0633\u0627\u0644\u0629", Acc + "StickyKeys|Flags|s|506|510", Acc + "ToggleKeys|Flags|s|58|62", Acc + "Keyboard Response|Flags|s|122|126"),
    T("repeat", 2, "\u0643\u064A\u0628\u0648\u0631\u062F \u0623\u0633\u0631\u0639", "\u0627\u0644\u0632\u0631 \u064A\u062A\u0643\u0631\u0631 \u0628\u0633\u0631\u0639\u0629", "Control Panel\\Keyboard|KeyboardDelay|s|0|1", "Control Panel\\Keyboard|KeyboardSpeed|s|31|31"),
    T("adid", 3, "\u0648\u0642\u0651\u0641 \u0631\u0642\u0645 \u0627\u0644\u0625\u0639\u0644\u0627\u0646\u0627\u062A", "\u0627\u0644\u0628\u0631\u0627\u0645\u062C \u0645\u0627 \u062A\u062A\u0628\u0639\u0643 \u0628\u0627\u0644\u0625\u0639\u0644\u0627\u0646\u0627\u062A", CV + "AdvertisingInfo|Enabled|d|0|1"),
    T("tips", 3, "\u0628\u062F\u0648\u0646 \u0627\u0642\u062A\u0631\u0627\u062D\u0627\u062A", "\u0628\u062F\u0648\u0646 \u0625\u0639\u0644\u0627\u0646\u0627\u062A \u0641\u064A \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", CDM + "|SubscribedContent-338393Enabled|d|0|1", CDM + "|SubscribedContent-353694Enabled|d|0|1", CDM + "|SubscribedContent-353696Enabled|d|0|1", CDM + "|SystemPaneSuggestionsEnabled|d|0|1"),
    T("silent", 3, "\u0628\u062F\u0648\u0646 \u062A\u0646\u0632\u064A\u0644 \u0644\u062D\u0627\u0644\u0647", "\u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0645\u0627 \u064A\u0646\u0632\u0651\u0644 \u0628\u0631\u0627\u0645\u062C \u0645\u0646 \u0639\u0646\u062F\u0647", CDM + "|SilentInstalledAppsEnabled|d|0|1"),
    T("tailor", 3, "\u0628\u062F\u0648\u0646 \u062A\u062E\u0635\u064A\u0635", "\u0628\u064A\u0627\u0646\u0627\u062A\u0643 \u0645\u0627 \u062A\u0646\u0633\u062A\u062E\u062F\u0645 \u0644\u0644\u0625\u0639\u0644\u0627\u0646\u0627\u062A", CV + "Privacy|TailoredExperiencesWithDiagnosticDataEnabled|d|0|1"),
    T("track", 3, "\u0644\u0627 \u064A\u062D\u0641\u0638 \u0648\u0634 \u062A\u0641\u062A\u062D", "\u0645\u0627 \u064A\u0633\u062C\u0644 \u0627\u0644\u0628\u0631\u0627\u0645\u062C \u0627\u0644\u0644\u064A \u062A\u0641\u062A\u062D\u0647\u0627", CV + "Explorer\\Advanced|Start_TrackProgs|d|0|1"),
    T("typing", 3, "\u0644\u0627 \u064A\u062A\u0639\u0644\u0645 \u0643\u062A\u0627\u0628\u062A\u0643", "\u0645\u0627 \u064A\u062C\u0645\u0639 \u0627\u0644\u0644\u064A \u062A\u0643\u062A\u0628\u0647", "Software\\Microsoft\\InputPersonalization|RestrictImplicitTextCollection|d|1|0", "Software\\Microsoft\\InputPersonalization|RestrictImplicitInkCollection|d|1|0") };
  public static readonly string[] ProfileNames = { "\u0623\u0644\u0639\u0627\u0628", "\u0633\u0631\u0639\u0629", "\u062E\u0635\u0648\u0635\u064A\u0629", "\u0648\u064A\u0646\u062F\u0648\u0632 \u0627\u0644\u0623\u0635\u0644\u064A", "\u0639\u0644\u0649 \u0643\u064A\u0641\u0643" }, ProfileEnglish = { "Gaming", "Performance", "Privacy", "Default", "Custom" };
  static readonly string[] Picks = { "gamemode dvr nexus accel sticky", "gamemode dvr anim glass menus back repeat", "adid tips silent tailor track typing", "" };
  static readonly string Own = Path.Combine(Badge.Dir, "custom.txt");
  public static List<string> Of(int profile) { string s = ""; if (profile < 4) s = Picks[profile]; else try { s = File.ReadAllText(Own); } catch { } return new List<string>(s.Split(new char[] { ' ', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)); }
  public static void Keep(List<string> ids) { try { Directory.CreateDirectory(Badge.Dir); File.WriteAllText(Own, string.Join(" ", ids.ToArray())); } catch { } }
  public static Tw Get(string id) { return Array.Find(All, delegate(Tw t) { return t.Id == id; }); }

  public static string Value(string key, string name) { try { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(key)) { object o = k == null ? null : k.GetValue(name); return o == null ? "-" : o.ToString(); } } catch { return "-"; } }
  public static void Put(string key, string name, string kind, string value) {
    if (value == "-") { using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(key, true)) if (k != null) k.DeleteValue(name, false); return; }
    using (Microsoft.Win32.RegistryKey k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(key)) if (kind == "d") k.SetValue(name, int.Parse(value), Microsoft.Win32.RegistryValueKind.DWord); else k.SetValue(name, value, Microsoft.Win32.RegistryValueKind.String);
  }
  public static bool On(Tw t) { foreach (string s in t.Sets) { string[] p = s.Split('|'); if (Value(p[0], p[1]) != p[3]) return false; } return true; }
  static Dictionary<string, string> Notes() { Dictionary<string, string> d = new Dictionary<string, string>(); try { foreach (string l in File.ReadAllLines(Note)) { int i = l.IndexOf('='); if (i > 0) d[l.Substring(0, i)] = l.Substring(i + 1); } } catch { } return d; }
  static void Save(Dictionary<string, string> d) { Directory.CreateDirectory(Badge.Dir); List<string> l = new List<string>(); foreach (KeyValuePair<string, string> n in d) l.Add(n.Key + "=" + n.Value); File.WriteAllLines(Note, l.ToArray()); }
  public static bool Set(Tw t, bool on) {   // on: the old value is written down first; off: exactly that comes back
    try {
      if (On(t) == on) return true; Dictionary<string, string> d = Notes();
      if (on) { foreach (string s in t.Sets) { string[] p = s.Split('|'); string id = p[0] + "|" + p[1]; if (!d.ContainsKey(id)) d[id] = Value(p[0], p[1]); } Save(d); }
      foreach (string s in t.Sets) { string[] p = s.Split('|'); string id = p[0] + "|" + p[1], was; if (on) Put(p[0], p[1], p[2], p[3]); else { if (!d.TryGetValue(id, out was) || was == p[3] && was != p[4]) was = p[4]; Put(p[0], p[1], p[2], was); d.Remove(id); } }
      if (!on) Save(d); Live(t.Id); Diary.Add((on ? "\u062A\u0637\u0628\u0651\u0642: " : "\u0631\u062C\u0639: ") + t.Name); return true;
    } catch { return false; }
  }
  [StructLayout(LayoutKind.Sequential)] struct Three { public int A, B, C; }
  [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] static extern bool Spi(uint what, uint a, IntPtr b, uint how);
  [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] static extern bool SpiMouse(uint what, uint a, ref Three b, uint how);
  [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] static extern bool SpiGet(uint what, uint a, ref int b, uint how);
  [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", CharSet = CharSet.Unicode)] static extern bool SpiText(uint what, uint a, string b, uint how);
  static int Num(string key, string name, int or) { int n; return int.TryParse(Value(key, name), out n) ? n : or; }
  public static void Live(string id) {   // Windows reads these again at once; the others count from the next sign-in
    try {
      if (id == "accel") { Three t = new Three(); t.A = Num("Control Panel\\Mouse", "MouseThreshold1", 6); t.B = Num("Control Panel\\Mouse", "MouseThreshold2", 10); t.C = Num("Control Panel\\Mouse", "MouseSpeed", 1); SpiMouse(4, 0, ref t, 2); }
      if (id == "repeat") { Spi(0x17, (uint)Num("Control Panel\\Keyboard", "KeyboardDelay", 1), IntPtr.Zero, 2); Spi(0x0B, (uint)Num("Control Panel\\Keyboard", "KeyboardSpeed", 31), IntPtr.Zero, 2); }
      if (id == "cursor") Spi(0x57, 0, IntPtr.Zero, 0);
    } catch { }
  }
  public static int Pointer() { int n = 10; try { SpiGet(0x70, 0, ref n, 0); } catch { } return n > 0 ? n : Num("Control Panel\\Mouse", "MouseSensitivity", 10); }
  public static void Pointer(int n) { try { Spi(0x71, 0, (IntPtr)n, 3); Put("Control Panel\\Mouse", "MouseSensitivity", "s", n.ToString()); } catch { } Diary.Add("\u0633\u0631\u0639\u0629 \u0627\u0644\u0645\u0627\u0648\u0633: " + n); }
  public static void KeyWait(int n) { try { Put("Control Panel\\Keyboard", "KeyboardDelay", "s", n.ToString()); Live("repeat"); } catch { } }
  public static void Wall(string file) { SpiText(0x14, 0, file, 3); }
}

// ------------------------------------------------------------------ copies of the settings, to go back to
static class Vault {
  static readonly string Home = Path.Combine(Badge.Dir, "backups");
  static readonly string[] Own = { "aim.txt", "hud.txt", "keys.txt", "look.txt", "profiles.txt", "my_games.txt", "custom.txt" };
  public static string[] List() { try { string[] d = Array.ConvertAll<string, string>(Directory.GetDirectories(Home), Path.GetFileName); d = Array.FindAll(d, delegate(string n) { return System.Text.RegularExpressions.Regex.IsMatch(n, "^\\d{8}_\\d{6}$"); }); Array.Sort(d); Array.Reverse(d); return d; } catch { return new string[0]; } }
  public static string Say(string n) { return n.Substring(6, 2) + "/" + n.Substring(4, 2) + "/" + n.Substring(0, 4) + "   " + n.Substring(9, 2) + ":" + n.Substring(11, 2); }
  public static bool Take(Game[] games) {
    try {
      string d = Path.Combine(Home, DateTime.Now.ToString("yyyyMMdd_HHmmss", System.Globalization.CultureInfo.InvariantCulture)); Directory.CreateDirectory(d); List<string> l = new List<string>();
      foreach (Tw t in One.All) foreach (string s in t.Sets) { string[] p = s.Split('|'); l.Add(p[0] + "|" + p[1] + "|" + p[2] + "|" + One.Value(p[0], p[1])); } File.WriteAllLines(Path.Combine(d, "windows.txt"), l.ToArray());
      foreach (string f in Own) { string p = Path.Combine(Badge.Dir, f); if (File.Exists(p)) File.Copy(p, Path.Combine(d, f)); }
      foreach (Game g in games) { string f = Files.Of(g.Name); if (f != null && File.Exists(f)) File.Copy(f, Path.Combine(d, "game_" + g.Name.Replace(" ", "") + ".bak")); } Diary.Add("\u0627\u0646\u062D\u0641\u0638\u062A \u0646\u0633\u062E\u0629 \u0645\u0646 \u0627\u0644\u0625\u0639\u062F\u0627\u062F\u0627\u062A"); return true;
    } catch { return false; }
  }
  public static string Back(string name, Game[] games) {   // "" = done, otherwise the game that is open
    string d = Path.Combine(Home, name); foreach (Game g in games) if (File.Exists(Path.Combine(d, "game_" + g.Name.Replace(" ", "") + ".bak")) && Process.GetProcessesByName(g.Exe).Length > 0) return g.Name;
    foreach (string s in File.ReadAllLines(Path.Combine(d, "windows.txt"))) { string[] p = s.Split(new char[] { '|' }, 4); if (p.Length == 4 && Array.Exists(One.All, delegate(Tw t) { return Array.Exists(t.Sets, delegate(string x) { return x.StartsWith(p[0] + "|" + p[1] + "|" + p[2] + "|"); }); }) && One.Value(p[0], p[1]) != p[3]) One.Put(p[0], p[1], p[2], p[3]); }
    One.Live("accel"); One.Live("repeat"); foreach (string f in Own) { string p = Path.Combine(d, f); if (File.Exists(p)) File.Copy(p, Path.Combine(Badge.Dir, f), true); }
    foreach (Game g in games) { string from = Path.Combine(d, "game_" + g.Name.Replace(" ", "") + ".bak"), to = Files.Of(g.Name); if (!File.Exists(from) || to == null || !File.Exists(to)) continue; FileAttributes was = File.GetAttributes(to); File.SetAttributes(to, was & ~FileAttributes.ReadOnly); try { File.WriteAllBytes(to, File.ReadAllBytes(from)); } finally { File.SetAttributes(to, was); } }
    Diary.Add("\u0631\u062C\u0639\u062A \u0646\u0633\u062E\u0629 " + Say(name)); return "";
  }
}

// ------------------------------------------------------------------ mods: the menu's own, drawn here and put on with one press; for games only their official pages
class Mod { public string Id, Name, Does, For, Ver = "1.0", Url, Needs; public Color A, B; }
static class Mods {
  static Mod M(string id, string of, string name, string does, int a, int b, string url, string needs) { return new Mod { Id = id, For = of, Name = name, Does = does, A = Color.FromArgb(255, a >> 16 & 255, a >> 8 & 255, a & 255), B = Color.FromArgb(255, b >> 16 & 255, b >> 8 & 255, b & 255), Url = url, Needs = needs }; }
  public static readonly Mod[] All = {
    M("cur1", "Windows", "\u0645\u0627\u0648\u0633 \u0628\u0646\u0641\u0633\u062C\u064A \u0646\u064A\u0648\u0646", "\u0634\u0643\u0644 \u0645\u0627\u0648\u0633 \u0644\u0644\u0648\u064A\u0646\u062F\u0648\u0632", 0xA070FF, 0x4B1FB8, null, null), M("cur2", "Windows", "\u0645\u0627\u0648\u0633 \u0646\u0627\u0631\u064A", "\u0634\u0643\u0644 \u0645\u0627\u0648\u0633 \u0644\u0644\u0648\u064A\u0646\u062F\u0648\u0632", 0xFFB43C, 0xE0341E, null, null), M("cur3", "Windows", "\u0645\u0627\u0648\u0633 \u062B\u0644\u062C\u064A", "\u0634\u0643\u0644 \u0645\u0627\u0648\u0633 \u0644\u0644\u0648\u064A\u0646\u062F\u0648\u0632", 0xE8FBFF, 0x2D9BE0, null, null),
    M("wall1", "Windows", "\u062E\u0644\u0641\u064A\u0629 \u0627\u0644\u0639\u0627\u0635\u0641\u0629", "\u062E\u0644\u0641\u064A\u0629 \u0644\u0633\u0637\u062D \u0627\u0644\u0645\u0643\u062A\u0628", 0x232A4A, 0x0A0D18, null, null), M("wall2", "Windows", "\u062E\u0644\u0641\u064A\u0629 \u0628\u0646\u0641\u0633\u062C\u064A\u0629", "\u062E\u0644\u0641\u064A\u0629 \u0644\u0633\u0637\u062D \u0627\u0644\u0645\u0643\u062A\u0628", 0x6B3FD0, 0x120A26, null, null),
    M("aim1", "\u0627\u0644\u0645\u0646\u064A\u0648", "\u0625\u064A\u0645 \u0627\u0644\u0645\u062D\u062A\u0631\u0641", "\u062A\u0642\u0627\u0637\u0639 \u0635\u063A\u064A\u0631 \u0623\u062E\u0636\u0631", 0x39FF6A, 0x101826, null, null), M("aim2", "\u0627\u0644\u0645\u0646\u064A\u0648", "\u0625\u064A\u0645 \u0627\u0644\u0642\u0644\u0628", "\u0642\u0644\u0628 \u0648\u0631\u062F\u064A", 0xFF4AF0, 0x101826, null, null), M("aim3", "\u0627\u0644\u0645\u0646\u064A\u0648", "\u0625\u064A\u0645 \u0627\u0644\u0646\u062C\u0645\u0629", "\u0646\u062C\u0645\u0629 \u0635\u0641\u0631\u0627\u0621", 0xFFE600, 0x101826, null, null),
    M("rl", "Rocket League", "\u0645\u0627\u0628\u0627\u062A \u0627\u0644\u0644\u0627\u0639\u0628\u064A\u0646", "\u0635\u0641\u062D\u0629 Steam Workshop", 0x4BA3E3, 0x0E2A55, "https://steamcommunity.com/app/252950/workshop/", "Rocket League"), M("rb", "Roblox", "\u0644\u0628\u0633 \u0627\u0644\u0634\u062E\u0635\u064A\u0629", "\u0635\u0641\u062D\u0629 \u0631\u0648\u0628\u0644\u0648\u0643\u0633 \u0627\u0644\u0631\u0633\u0645\u064A\u0629", 0xE85D5D, 0x3A1010, "https://www.roblox.com/my/avatar", "Roblox"), M("fn", "Fortnite", "\u0645\u0627\u0628\u0627\u062A \u0627\u0644\u0644\u0627\u0639\u0628\u064A\u0646", "\u0635\u0641\u062D\u0629 \u0641\u0648\u0631\u062A \u0646\u0627\u064A\u062A \u0627\u0644\u0631\u0633\u0645\u064A\u0629", 0x9A7BF0, 0x24124E, "https://www.fortnite.com/discover", "Fortnite") };
  static readonly string Dir = Path.Combine(Badge.Dir, "mods"), Note = Path.Combine(Badge.Dir, "mods.txt"); const string Cur = "Control Panel\\Cursors", Desk = "Control Panel\\Desktop";
  static string Kind(string id) { return id.StartsWith("cur") ? "cur" : id.StartsWith("wall") ? "wall" : "aim"; }
  static List<string[]> Notes() { List<string[]> l = new List<string[]>(); try { foreach (string s in File.ReadAllLines(Note)) { string[] p = s.Split(new char[] { '|' }, 4); if (p.Length == 4) l.Add(p); } } catch { } return l; }   // kind, mod, version, what was there before
  static void Save(List<string[]> l) { Directory.CreateDirectory(Badge.Dir); File.WriteAllLines(Note, l.ConvertAll<string>(delegate(string[] p) { return string.Join("|", p); }).ToArray()); }
  public static bool On(Mod m) { return Notes().Exists(delegate(string[] p) { return p[1] == m.Id; }); }
  public static bool Install(Mod m) {
    try {
      Directory.CreateDirectory(Dir); string k = Kind(m.Id), old; List<string[]> l = Notes(); string[] have = l.Find(delegate(string[] p) { return p[0] == k; });
      old = have != null ? have[3] : k == "cur" ? One.Value(Cur, "Arrow") : k == "wall" ? One.Value(Desk, "Wallpaper") : string.Join(" ", Array.ConvertAll<int, string>(GameAim.Dot.Read(), Convert.ToString));   // one of a kind at a time; the very first state is what comes back
      l.RemoveAll(delegate(string[] p) { return p[0] == k; }); l.Add(new string[] { k, m.Id, m.Ver, old }); Save(l);
      if (k == "cur") { string f = Path.Combine(Dir, m.Id + ".cur"); File.WriteAllBytes(f, CurFile(m)); One.Put(Cur, "Arrow", "s", f); One.Live("cursor"); }
      if (k == "wall") { string f = Path.Combine(Dir, m.Id + ".bmp"); Rectangle s = Screen.PrimaryScreen.Bounds; using (Bitmap b = Wall(m, s.Width, s.Height)) b.Save(f, ImageFormat.Bmp); One.Wall(f); }
      if (k == "aim") { int[] v = GameAim.Dot.Read(); v[0] = m.Id == "aim1" ? 1 : m.Id == "aim2" ? 16 : 17; v[1] = m.Id == "aim1" ? 0 : m.Id == "aim2" ? 4 : 3; v[2] = 0; GameAim.Dot.Write(v); }
      Diary.Add("\u062A\u0631\u0643\u0651\u0628 \u0645\u0648\u062F: " + m.Name); return true;
    } catch { return false; }
  }
  public static bool Remove(Mod m) {
    try {
      List<string[]> l = Notes(); string[] p = l.Find(delegate(string[] x) { return x[1] == m.Id; }); if (p == null) return true; string k = p[0], old = p[3];
      if (k == "cur") { One.Put(Cur, "Arrow", "s", old); One.Live("cursor"); } if (k == "wall") One.Wall(old == "-" ? "" : old);
      if (k == "aim") { int[] v = GameAim.Dot.Read(); string[] o = old.Split(' '); for (int i = 0; i < 3 && i < o.Length; i++) int.TryParse(o[i], out v[i]); GameAim.Dot.Write(v); }
      l.Remove(p); Save(l); Diary.Add("\u0627\u0646\u0634\u0627\u0644 \u0645\u0648\u062F: " + m.Name); return true;
    } catch { return false; }
  }
  public static void Arrow(Graphics g, Mod m, float x, float y, float u) {
    using (GraphicsPath p = new GraphicsPath()) { p.AddPolygon(new PointF[] { new PointF(x, y), new PointF(x, y + 23 * u), new PointF(x + 5.6f * u, y + 17.6f * u), new PointF(x + 9.8f * u, y + 26 * u), new PointF(x + 13.6f * u, y + 24 * u), new PointF(x + 9.6f * u, y + 16 * u), new PointF(x + 16.6f * u, y + 16 * u) }); using (LinearGradientBrush b = new LinearGradientBrush(new RectangleF(x - 1, y - 1, 20 * u, 30 * u), m.A, m.B, 60f)) g.FillPath(b, p); using (Pen n = new Pen(Color.White, 1.5f * u)) { n.LineJoin = LineJoin.Round; g.DrawPath(n, p); } }
  }
  static byte[] CurFile(Mod m) {
    using (Bitmap b = new Bitmap(32, 32, PixelFormat.Format32bppArgb)) {
      using (Graphics g = Graphics.FromImage(b)) { g.SmoothingMode = SmoothingMode.AntiAlias; Arrow(g, m, 1.5f, 1.5f, 1f); }
      using (MemoryStream s = new MemoryStream()) using (BinaryWriter w = new BinaryWriter(s)) {
        w.Write((short)0); w.Write((short)2); w.Write((short)1); w.Write((byte)32); w.Write((byte)32); w.Write((short)0); w.Write((short)1); w.Write((short)1); w.Write(40 + 32 * 32 * 4 + 32 * 4); w.Write(22);
        w.Write(40); w.Write(32); w.Write(64); w.Write((short)1); w.Write((short)32); w.Write(0); w.Write(32 * 32 * 4 + 32 * 4); w.Write(0); w.Write(0); w.Write(0); w.Write(0);
        for (int y = 31; y >= 0; y--) for (int x = 0; x < 32; x++) w.Write(b.GetPixel(x, y).ToArgb()); for (int y = 31; y >= 0; y--) { int row = 0; for (int x = 0; x < 32; x++) if (b.GetPixel(x, y).A == 0) row |= 1 << (x / 8 * 8 + 7 - x % 8); w.Write(row); } w.Flush(); return s.ToArray();
      }
    }
  }
  public static Bitmap Wall(Mod m, int w, int h) {
    Bitmap b = new Bitmap(w, h, PixelFormat.Format24bppRgb); Random r = new Random(8);
    using (Graphics g = Graphics.FromImage(b)) {
      g.SmoothingMode = SmoothingMode.AntiAlias; using (LinearGradientBrush q = new LinearGradientBrush(new Rectangle(0, -1, w, h + 2), m.A, m.B, 90f)) g.FillRectangle(q, 0, 0, w, h); float u = h / 100f;
      using (Pen p = new Pen(Color.FromArgb(46, 200, 215, 255), Math.Max(1f, .16f * u))) for (int i = 0; i < 260; i++) { float x = (float)r.NextDouble() * w * 1.1f, y = (float)r.NextDouble() * h, l = (3 + (float)r.NextDouble() * 5) * u; g.DrawLine(p, x, y, x - l * .16f, y + l); }
      List<PointF> z = new List<PointF>(); float bx = w * .7f, by = 0; while (by < h * .74f) { z.Add(new PointF(bx, by)); bx += ((float)r.NextDouble() - .55f) * 9 * u; by += (3 + (float)r.NextDouble() * 5) * u; } PointF[] a = z.ToArray(); int[] thick = { 40, 18, 7, 0 }, see = { 14, 30, 70, 255 }; for (int i = 0; i < 4; i++) using (Pen p = new Pen(Color.FromArgb(see[i], 225, 220, 255), Math.Max(1f, (thick[i] / 10f + .4f) * u))) { p.LineJoin = LineJoin.Round; g.DrawLines(p, a); }
      using (SolidBrush q = new SolidBrush(Color.FromArgb(255, 5, 7, 14))) using (SolidBrush lit = new SolidBrush(Color.FromArgb(210, 255, 201, 77))) for (float x = 0; x < w; ) { float bw = (5 + (float)r.NextDouble() * 8) * u, t = (10 + (float)r.NextDouble() * 20) * u; g.FillRectangle(q, x, h - t, bw + 1, t); for (float y = h - t + 2 * u; y < h - 2 * u; y += 3 * u) for (float c = x + 1.2f * u; c < x + bw - 1.4f * u; c += 2.2f * u) if (r.NextDouble() < .16) g.FillRectangle(lit, c, y, .9f * u, 1.1f * u); x += bw; }
    }
    return b;
  }
  public static void Picture(Graphics g, Mod m, Rectangle r) {
    Region was = g.Clip; using (GraphicsPath p = Look.Round(new RectangleF(r.X, r.Y, r.Width - 1, r.Height - 1), Look.S(14))) {
      g.SetClip(p); if (m.Id.StartsWith("wall")) { using (Bitmap b = Wall(m, r.Width, r.Height)) g.DrawImage(b, r.X, r.Y); } else using (LinearGradientBrush b = new LinearGradientBrush(r, m.Url != null ? m.A : Color.FromArgb(255, 40, 46, 66), m.Url != null ? m.B : Color.FromArgb(255, 14, 17, 28), 60f)) g.FillRectangle(b, r); g.Clip = was;
      float x = r.X + r.Width / 2f, y = r.Y + r.Height / 2f, u = Look.K; if (m.Id.StartsWith("cur")) Arrow(g, m, x - 17 * u, y - 27 * u, 2.1f * u); if (m.Id.StartsWith("aim")) GameAim.Dot.Draw(g, m.Id == "aim1" ? 1 : m.Id == "aim2" ? 16 : 17, m.A, 3.4f * u, x, y); g.SmoothingMode = SmoothingMode.AntiAlias; if (m.Url != null) Look.Text(g, m.For, 24, r, Look.White, Look.Mid, false);
    }
  }
}

public partial class MenuForm {
  // ---------------------------------------------------------------- the list on the left
  static readonly string[] SideNames = { "\u0644\u0648\u062D\u0629 \u0627\u0644\u062C\u0647\u0627\u0632", "\u0627\u0644\u0623\u0644\u0639\u0627\u0628", "\u0623\u0644\u0639\u0627\u0628\u064A", "\u0627\u0644\u062A\u0648\u064A\u0643\u0627\u062A", "\u062A\u0648\u064A\u0643 \u062A\u0648\u064A\u0643", "\u0627\u0644\u0628\u0631\u0648\u0641\u0627\u064A\u0644\u0627\u062A", "\u0627\u0644\u0641\u062D\u0635 \u0627\u0644\u0630\u0643\u064A", "\u0627\u0644\u0645\u0648\u062F\u0627\u062A", "\u0627\u0644\u0625\u064A\u0645", "\u0627\u0644\u0623\u062F\u0648\u0627\u062A", "\u0627\u0644\u0631\u062C\u0648\u0639 \u0648\u0627\u0644\u0633\u062C\u0644" }; static readonly int[] SideTo = { 100 + TDash, PHome, 100 + TLib, PTweak, 100 + TOne, 100 + TProf, 100 + TAuto, 100 + TMods, PAim, PTool, 100 + TBack }, SideIcon = { 6, 16, 2, 15, 18, 14, 12, 13, 17, 9, 11 };
  int group, prof, onlyFor; string find = ""; List<string> custom; List<string[]> advice = new List<string[]>(); bool scanning, testing; string[][] health; Dictionary<string, bool> applied = new Dictionary<string, bool>(); readonly Dictionary<string, Bitmap> shots = new Dictionary<string, Bitmap>();
  void BuildSide() {
    for (int i = 0; i < SideNames.Length; i++) { int n = i; Btn b = Make(top, SideNames[i], Look.Grey, Look.White, 21, -Side + 12, 128 + i * 57, Side - 24, 51, delegate { if (SideTo[n] >= 100) { if (SideTo[n] - 100 == TMods) onlyFor = 0; OpenTool(SideTo[n] - 100); } else { Quit(); page = SideTo[n]; Speak(); } }); b.Name = "Side " + (i + 1); b.Art = DrawSide; }
    Btn s = Make(top, "\u0628\u062D\u062B", Look.Grey, Look.White, 21, 470, 26, 586, 52, delegate { OpenTool(TFind); }); s.Name = "Search"; s.Art = DrawSearch;
  }
  bool SideOn(int i) { int to = SideTo[i]; if (to >= 100) return page == PSub && (tool == to - 100 || tool == TProfile && to - 100 == TLib); return page == to || page == PGame && to == PHome || page == PSub && tool <= 9 && to == PTool; }
  void DrawSideBack(Graphics g) {
    using (SolidBrush b = new SolidBrush(Color.FromArgb(225, 13, 14, 20))) g.FillRectangle(b, 0, 0, Look.S(Side), ui.H); using (SolidBrush b = new SolidBrush(Color.FromArgb(120, Skin.Accent))) g.FillRectangle(b, Look.S(Side) - Look.S(2), 0, Look.S(2), ui.H);
    Look.Text(g, "GAME MENU", 26, Look.R(-Side + 12, 24, Side - 24, 46), Look.White, Look.Mid, false); Look.Text(g, "Discord: 8go6", 17, Look.R(-Side + 12, 72, Side - 24, 28), Skin.Accent, Look.Mid, false); if (latest) Look.Text(g, "\u0622\u062E\u0631 \u0646\u0633\u062E\u0629  " + Newer.Version, 15, Look.R(-Side + 12, 756, Side - 24, 24), Look.Muted, Look.Mid, true);
  }
  void DrawSide(Graphics g, Btn b) {
    int i = int.Parse(b.Name.Substring(5)) - 1; bool on = SideOn(i); Rectangle r = b.R; if (on) Look.Fill(g, r, 12, Skin.Accent); Color c = on ? Look.Ink : Look.White;
    Look.Text(g, b.Text, 21, new Rectangle(r.X + Look.S(8), r.Y, r.Width - Look.S(62), r.Height), c, Look.End, true); GraphicsState s = g.Save(); g.TranslateTransform(r.Right - Look.S(28), r.Y + r.Height / 2f); g.ScaleTransform(.42f, .42f); ToolIcon(g, SideIcon[i], 0, 0, on ? Look.Ink : Skin.Accent); g.Restore(s);
  }
  void DrawSearch(Graphics g, Btn b) { bool on = page == PSub && tool == TFind; Look.Glass(g, b.R, 14); if (on) Look.Line(g, b.R, 14, Skin.Accent, Math.Max(2f, 3f * Look.K)); Look.Text(g, find == "" ? (on ? "\u0627\u0643\u062A\u0628 \u0627\u0644\u0644\u064A \u062A\u0628\u064A\u0647..." : "\u0628\u062D\u062B \u0633\u0631\u064A\u0639") : find, 21, new Rectangle(b.R.X + Look.S(16), b.R.Y, b.R.Width - Look.S(76), b.R.Height), find == "" ? Look.Muted : Look.White, Look.End, true); GraphicsState s = g.Save(); g.TranslateTransform(b.R.Right - Look.S(30), b.R.Y + b.R.Height / 2f); g.ScaleTransform(.38f, .38f); ToolIcon(g, 12, 0, 0, Look.Muted); g.Restore(s); }
  protected override void OnKeyPress(KeyPressEventArgs e) {
    base.OnKeyPress(e); if (page != PSub || tool != TFind || cover || hello) return; if (e.KeyChar == '\b') { if (find.Length > 0) find = find.Substring(0, find.Length - 1); } else if (e.KeyChar >= ' ' && find.Length < 30) find += e.KeyChar; else return; e.Handled = true; Lay(); dirty = true;
  }
  static string Fold(string s) { return s.ToLowerInvariant().Replace('\u0623', '\u0627').Replace('\u0625', '\u0627').Replace('\u0622', '\u0627').Replace('\u0629', '\u0647').Replace('\u0649', '\u064A').Replace("\u0640", ""); }
  List<KeyValuePair<string[], Action>> Hits() {   // name, what it is
    List<KeyValuePair<string[], Action>> l = new List<KeyValuePair<string[], Action>>(); string f = Fold(find.Trim()); if (f == "") return l; Action<string, string, string, Action> add = delegate(string name, string what, string more, Action go) { if (l.Count < 8 && Fold(name + " " + more).Contains(f)) l.Add(new KeyValuePair<string[], Action>(new string[] { name, what }, go)); };
    foreach (Tw t in One.All) { Tw x = t; add(t.Name, "\u062A\u0648\u064A\u0643", t.Does, delegate { group = x.Kind + 1; OpenTool(TOne); }); } for (int i = 0; i < 10; i++) { int n = i; add(ToolNames[i], "\u0623\u062F\u0627\u0629", ToolDoes[i], delegate { OpenTool(n); }); }
    foreach (Game g in games) { Game x = g; add(g.Name, "\u0644\u0639\u0628\u0629", "", delegate { ShowSheet(x); }); } foreach (Mod m in Mods.All) { Mod x = m; add(m.Name, "\u0645\u0648\u062F", m.Does + " " + m.For, delegate { onlyFor = 0; OpenTool(TMods); }); }
    for (int i = 0; i < SideNames.Length; i++) { int n = i; add(SideNames[i], "\u0635\u0641\u062D\u0629", "", delegate { foreach (Btn b in top) if (b.Name == "Side " + (n + 1)) b.Do(); }); } for (int i = 0; i < 7; i++) add(KindNames[i], "\u062A\u0648\u064A\u0643 \u062C\u0647\u0627\u0632", KindDoes[i], delegate { Quit(); page = PTweak; Speak(); }); return l;
  }

  // ---------------------------------------------------------------- the buttons of the new pages
  static readonly string[] Groups = { "\u0627\u0644\u0643\u0644", "\u0623\u0644\u0639\u0627\u0628", "\u0633\u0631\u0639\u0629", "\u0645\u0627\u0648\u0633 \u0648\u0643\u064A\u0628\u0648\u0631\u062F", "\u062E\u0635\u0648\u0635\u064A\u0629" }, Shops = { "\u0627\u0644\u0643\u0644", "Windows", "\u0627\u0644\u0645\u0646\u064A\u0648", "Roblox", "Rocket League", "Fortnite" };
  List<Tw> OfGroup() { return new List<Tw>(Array.FindAll(One.All, delegate(Tw t) { return group == 0 || t.Kind == group - 1; })); }
  List<Mod> Shop() { return new List<Mod>(Array.FindAll(Mods.All, delegate(Mod m) { return onlyFor == 0 || m.For == Shops[onlyFor]; })); }
  static Rectangle Card(int i) { return Look.R(1056 - 510 - i % 2 * 522, 232 + i / 2 * 118, 510, 108); }
  static Rectangle ModCard(int i) { return Look.R(1056 - 336 - i % 3 * 348, 232 + i / 3 * 236, 336, 226); }
  Btn In(Rectangle c, string text, Color fill, Color ink, int px, int x, int y, int w, int h, string name, Action act) { Btn b = Make(sub, text, fill, ink, px, 0, 0, 1, 1, act); b.R = new Rectangle(c.X + Look.S(x), c.Y + Look.S(y), Look.S(w), Look.S(h)); b.Name = name; return b; }
  void Flip(Tw t) { bool on = !One.On(t); hint = One.Set(t, on) ? (on ? "\u062A\u0637\u0628\u0651\u0642: " : "\u0631\u062C\u0639 \u0645\u062B\u0644 \u0642\u0628\u0644: ") + t.Name : "\u0645\u0627 \u0636\u0628\u0637: " + t.Name; Lay(); dirty = true; }
  void Tabs(string[] names, int now, Action<int> go) { int n = names.Length, w = (1032 - (n - 1) * 10) / n; for (int i = 0; i < n; i++) { int k = i; Btn b = Chip(names[i], 21, 1056 - w - i * (w + 10), 168, w, 52, now == i, delegate { sheetNo = 0; go(k); Lay(); dirty = true; }); if (now == i) b.Fill = Skin.Accent; b.Arabic = names[i][0] > 200; } }
  bool Has(Game g) { return g != null && (g.Shortcut() != null || g.Name == "For Honor" && g.Url != null || lib.Exists(delegate(Lib x) { return x.Known == g; })); }
  string Fits(Mod m) { if (m.Needs == null) return ""; Game g = Array.Find(games, delegate(Game x) { return x.Name == m.Needs; }); return Has(g) ? "" : "\u062A\u062D\u062A\u0627\u062C " + m.Needs + " \u0627\u0644\u0623\u0635\u0644\u064A\u0629"; }
  void LayMore() {
    applied.Clear(); if (tool == TOne || tool == TProf || tool == TDash) foreach (Tw t in One.All) applied[t.Id] = One.On(t);
    if (tool == TDash) {
      string[] n = { "\u0646\u0638\u0651\u0641 \u0627\u0644\u062C\u0647\u0627\u0632", "\u0641\u062D\u0635 \u0630\u0643\u064A", "\u0627\u0644\u0639\u062F\u0627\u062F", "\u0648\u0636\u0639 \u0627\u0644\u0644\u0639\u0628", "\u062E\u0630 \u0646\u0633\u062E\u0629" }; Action[] a = { delegate { OpenTool(TClean); }, delegate { OpenTool(TAuto); }, delegate { SetHud(GameAim.Hud.Read()[0] == 0, true); Lay(); dirty = true; }, delegate { Flip(One.Get("gamemode")); }, delegate { hint = Vault.Take(games) ? "\u0627\u0646\u062D\u0641\u0638\u062A \u0646\u0633\u062E\u0629" : "\u0645\u0627 \u0636\u0628\u0637\u062A \u0627\u0644\u0646\u0633\u062E\u0629"; dirty = true; } };
      bool[] on = { false, false, GameAim.Hud.Read()[0] == 1, applied["gamemode"], false }; for (int i = 0; i < 5; i++) { Btn b = Chip(n[i], 23, TileX0(i), 634, TileW, 66, on[i], a[i]); b.Name = "Quick " + (i + 1); if (on[i]) b.Fill = Look.Mint; }
    }
    if (tool == TOne) {
      Tabs(Groups, group, delegate(int i) { group = i; }); List<Tw> l = OfGroup(); Pager(l.Count, 8); for (int i = 0; i < 8 && sheetNo * 8 + i < l.Count; i++) { Tw t = l[sheetNo * 8 + i]; bool on = applied[t.Id]; In(Card(i), on ? "\u0631\u062C\u0651\u0639\u0647" : "\u0637\u0628\u0651\u0642", on ? Look.Grey : Skin.Accent, on ? Look.White : Look.Ink, 23, 14, 26, 124, 56, "Tweak " + t.Id, delegate { Flip(t); }); }
    }
    if (tool == TProf) {
      Tabs(One.ProfileNames, prof, delegate(int i) { prof = i; }); if (prof == 4 && custom == null) custom = One.Of(4);
      if (prof == 4) for (int i = 0; i < One.All.Length; i++) { Tw t = One.All[i]; int x = i; bool on = custom.Contains(t.Id); Btn b = Chip(t.Name, 18, 1056 - 250 - i % 4 * 260, 236 + i / 4 * 84, 250, 74, on, delegate { if (!custom.Remove(t.Id)) custom.Add(t.Id); One.Keep(custom); Lay(); dirty = true; }); b.Name = "Pick " + t.Id; if (on) b.Fill = Look.Mint; }
      Btn go = Make(sub, prof == 3 ? "\u0631\u062C\u0651\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0627\u0644\u0623\u0635\u0644\u064A" : "\u0637\u0628\u0651\u0642 \u0627\u0644\u0628\u0631\u0648\u0641\u0627\u064A\u0644", prof == 3 ? Look.Amber : Skin.Accent, Look.Ink, 28, 300, 604, 480, 84, delegate { UseProfile(); }); go.Name = "Apply profile";
    }
    if (tool == TAuto) {
      Btn b = Make(sub, scanning ? "\u0646\u0641\u062D\u0635..." : "\u0627\u0641\u062D\u0635 \u062C\u0647\u0627\u0632\u064A", Look.Grey, Look.White, 24, 24, 624, 300, 70, delegate { Scan(); }); b.Name = "Scan"; b.On = !scanning; bool any = advice.Exists(delegate(string[] x) { return x[2].StartsWith("tw:"); });
      if (any) { b = Make(sub, "\u0637\u0628\u0651\u0642 \u0627\u0644\u0645\u0642\u062A\u0631\u062D", Skin.Accent, Look.Ink, 27, 340, 624, 716, 70, delegate { int n = 0; foreach (string[] x in advice) if (x[2].StartsWith("tw:") && One.Set(One.Get(x[2].Substring(3)), true)) n++; Scan(); hint = "\u062A\u0637\u0628\u0651\u0642 " + n + " \u062A\u0648\u064A\u0643. \u0648\u062A\u0631\u062C\u0651\u0639\u0647\u0627 \u0645\u0646 \u00AB\u062A\u0648\u064A\u0643 \u062A\u0648\u064A\u0643\u00BB"; }); b.Name = "Apply advice"; }
      for (int i = 0; i < advice.Count && i < 7; i++) { string[] x = advice[i]; if (x[2] == "") continue; b = Make(sub, x[2].StartsWith("tw:") ? "\u0637\u0628\u0651\u0642" : "\u0627\u0641\u062A\u062D", x[2].StartsWith("tw:") ? Skin.Accent : Look.Grey, x[2].StartsWith("tw:") ? Look.Ink : Look.White, 21, 38, 172 + i * 63 + 5, 130, 46, delegate { Follow(x[2]); }); b.Name = "Advice " + (i + 1); }
    }
    if (tool == TMods) {
      Tabs(Shops, onlyFor, delegate(int i) { onlyFor = i; }); List<Mod> l = Shop(); Pager(l.Count, 6);
      for (int i = 0; i < 6 && sheetNo * 6 + i < l.Count; i++) { Mod m = l[sheetNo * 6 + i]; bool on = m.Url == null && Mods.On(m); string no = Fits(m); Btn b = In(ModCard(i), m.Url != null ? "\u0627\u0641\u062A\u062D \u0627\u0644\u0635\u0641\u062D\u0629" : on ? "\u0634\u064A\u0644\u0647" : "\u0631\u0643\u0651\u0628\u0647", on ? Look.Grey : Skin.Accent, on ? Look.White : Look.Ink, 21, 12, 172, 150, 44, "Mod " + m.Id, delegate { if (m.Url != null) { if (!Open(m.Url)) hint = "\u0645\u0627 \u0627\u0646\u0641\u062A\u062D\u062A"; } else { bool ok = on ? Mods.Remove(m) : Mods.Install(m); dot = GameAim.Dot.Read(); hint = !ok ? "\u0645\u0627 \u0636\u0628\u0637" : on ? "\u0627\u0646\u0634\u0627\u0644\u060C \u0648\u0631\u062C\u0639 \u0645\u062B\u0644 \u0642\u0628\u0644" : "\u062A\u0631\u0643\u0651\u0628: " + m.Name; } Lay(); dirty = true; }); if (no != "") b.On = false; }
    }
    if (tool == TBack) {
      Btn b = Make(sub, "\u062E\u0630 \u0646\u0633\u062E\u0629 \u0627\u0644\u062D\u064A\u0646", Skin.Accent, Look.Ink, 24, 548, 172, 508, 66, delegate { hint = Vault.Take(games) ? "\u0627\u0646\u062D\u0641\u0638\u062A \u0646\u0633\u062E\u0629 \u0645\u0646 \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u0643" : "\u0645\u0627 \u0636\u0628\u0637\u062A \u0627\u0644\u0646\u0633\u062E\u0629"; Lay(); dirty = true; }); b.Name = "Take copy"; b = Make(sub, "\u0646\u0642\u0637\u0629 \u0627\u0633\u062A\u0631\u062C\u0627\u0639 \u0648\u064A\u0646\u062F\u0648\u0632", Look.Grey, Look.White, 24, 24, 172, 508, 66, delegate { Point(); }); b.Name = "Restore point";
      string[] l = Vault.List(); for (int i = 0; i < 5 && i < l.Length; i++) { string n = l[i]; b = Make(sub, "\u0631\u062C\u0651\u0639\u0647\u0627", Look.Amber, Look.Ink, 21, 560, 302 + i * 76 + 8, 120, 50, delegate { Cover("\u0646\u0631\u062C\u0651\u0639 \u0647\u0630\u064A \u0627\u0644\u0646\u0633\u062E\u0629\u061F", "\u0625\u0639\u062F\u0627\u062F\u0627\u062A \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0648\u0627\u0644\u0623\u0644\u0639\u0627\u0628 \u0648\u0627\u0644\u0645\u0646\u064A\u0648 \u062A\u0631\u062C\u0639 \u0645\u062B\u0644 " + Vault.Say(n), false, Look.Amber, null, "\u0631\u062C\u0651\u0639\u0647\u0627", delegate { Hide(true); string w; try { w = Vault.Back(n, games); hint = w == "" ? "\u0631\u062C\u0639\u062A \u0627\u0644\u0646\u0633\u062E\u0629" : "\u0633\u0643\u0651\u0631 " + w + " \u0623\u0648\u0644"; } catch { hint = "\u0645\u0627 \u0636\u0628\u0637\u062A"; } dot = GameAim.Dot.Read(); Lay(); dirty = true; }, "\u0644\u0627"); }); b.Name = "Copy " + (i + 1); }
    }
    if (tool == TMouse) {
      int p = One.Pointer(); int[] v = { 4, 6, 8, 10, 12, 14, 16, 20 }; for (int i = 0; i < 8; i++) { int n = v[i]; Chip(n.ToString(), 24, 1036 - 118 - i * 126, 226, 118, 62, p == n, delegate { One.Pointer(n); hint = "\u0633\u0631\u0639\u0629 \u0627\u0644\u0645\u0627\u0648\u0633 \u0635\u0627\u0631\u062A " + n; Lay(); dirty = true; }).Name = "Pointer " + n; }
      int wait; int.TryParse(One.Value("Control Panel\\Keyboard", "KeyboardDelay"), out wait); string[] w = { "\u0639\u0644\u0649 \u0637\u0648\u0644", "\u0633\u0631\u064A\u0639", "\u0639\u0627\u062F\u064A", "\u0628\u0637\u064A\u0621" }; for (int i = 0; i < 4; i++) { int n = i; Chip(w[i], 23, 1036 - 244 - i * 252, 362, 244, 62, wait == n, delegate { One.KeyWait(n); Lay(); dirty = true; }).Name = "Wait " + n; }
      string[] t = { "accel", "sticky", "repeat" }; for (int i = 0; i < 3; i++) { Tw x = One.Get(t[i]); bool on = One.On(x); In(Look.R(1056 - 336 - i * 348, 446, 336, 246), on ? "\u0631\u062C\u0651\u0639\u0647" : "\u0637\u0628\u0651\u0642", on ? Look.Grey : Skin.Accent, on ? Look.White : Look.Ink, 24, 40, 166, 256, 60, "Tweak " + x.Id, delegate { Flip(x); }); }
    }
    if (tool == TScreen) {
      List<int> r = Win.Rates(); int n = Math.Max(1, Math.Min(7, r.Count)), w = (1000 - (n - 1) * 10) / n; for (int i = 0; i < r.Count && i < 7; i++) { int hz = r[i]; Chip(hz + " Hz", 24, 1036 - w - i * (w + 10), 240, w, 72, rate == hz, delegate { if (hz == rate) return; faster = hz; TryRate(delegate { Hide(true); OpenTool(TScreen); }); }).Name = "Rate " + hz; }
      string[] s = { "\u0627\u0644\u062F\u0642\u0629 \u0648\u0627\u0644\u062D\u062C\u0645", "\u0643\u0631\u062A \u0627\u0644\u0634\u0627\u0634\u0629", "\u0627\u0644\u0625\u0636\u0627\u0621\u0629 \u0627\u0644\u0644\u064A\u0644\u064A\u0629" }, u = { "display", "display-advancedgraphics", "nightlight" }; for (int i = 0; i < 3; i++) { string to = "ms-settings:" + u[i]; Make(sub, s[i], Look.Grey, Look.White, 25, 1036 - 326 - i * 337, 420, 326, 90, delegate { Open(to); }).Name = "Page " + u[i]; }
    }
    if (tool == TFind) { List<KeyValuePair<string[], Action>> h = Hits(); for (int i = 0; i < h.Count; i++) { Action go = h[i].Value; Make(sub, "\u0627\u0641\u062A\u062D", Skin.Accent, Look.Ink, 22, 38, 172 + i * 66 + 7, 130, 46, delegate { find = ""; go(); }).Name = "Hit " + (i + 1); } if (find != "") Make(sub, "\u0627\u0645\u0633\u062D", Look.Grey, Look.White, 21, 24, 104, 130, 52, delegate { find = ""; Lay(); dirty = true; }).Name = "Clear search"; }
  }
  void UseProfile() {
    string title = One.ProfileNames[prof]; List<string> want = One.Of(prof); if (prof == 4 && want.Count == 0) { hint = "\u0627\u062E\u062A\u0631 \u0645\u0646 \u0627\u0644\u062A\u0648\u064A\u0643\u0627\u062A \u0623\u0648\u0644"; dirty = true; return; }
    Cover(prof == 3 ? "\u0646\u0631\u062C\u0651\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0627\u0644\u0623\u0635\u0644\u064A\u061F" : "\u0646\u0637\u0628\u0651\u0642 \u0628\u0631\u0648\u0641\u0627\u064A\u0644 " + title + "\u061F", prof == 3 ? "\u062A\u0631\u062C\u0639 \u062A\u0648\u064A\u0643\u0627\u062A \u00AB\u062A\u0648\u064A\u0643 \u062A\u0648\u064A\u0643\u00BB \u0628\u0633. \u0627\u0644\u062A\u0648\u064A\u0643\u0627\u062A \u0627\u0644\u0643\u0628\u064A\u0631\u0629 \u0645\u0646 \u0635\u0641\u062D\u062A\u0647\u0627" : want.Count + " \u062A\u0648\u064A\u0643\u060C \u0648\u062A\u0631\u062C\u0639 \u0645\u062A\u0649 \u0645\u0627 \u062A\u0628\u064A", false, Skin.Accent, null, "\u0643\u0645\u0651\u0644", delegate {
      Hide(true); int bad = 0; foreach (Tw t in One.All) { bool on = want.Contains(t.Id); if (prof == 3 ? One.On(t) && !One.Set(t, false) : on && !One.Set(t, true)) bad++; } Diary.Add("\u0628\u0631\u0648\u0641\u0627\u064A\u0644: " + title); hint = bad == 0 ? "\u062A\u0645. \u0628\u0639\u0636\u0647\u0627 \u064A\u0643\u0645\u0644 \u0628\u0639\u062F \u0625\u0639\u0627\u062F\u0629 \u0627\u0644\u062A\u0634\u063A\u064A\u0644" : "\u062A\u0645\u060C \u0628\u0633 " + bad + " \u0645\u0627 \u0636\u0628\u0637\u062A"; Lay(); dirty = true;
    }, "\u0644\u0627");
  }
  void Scan() {
    scanning = true; hint = ""; Lay(); dirty = true; int fit = Mine();
    Thread t = new Thread(delegate() {
      List<string[]> l = new List<string[]>(); int n; long junk = Broom.Go(false, out n); List<Boot> b = Boots.All().FindAll(delegate(Boot x) { return x.On && x.Mine; }); bool pack = Has("KIND_" + Kinds[fit].ToUpper()); Thread.Sleep(500);   // name, colour, what a press does
      l.Add(new string[] { "\u062C\u0647\u0627\u0632\u0643: " + KindNames[fit] + (pack ? "\u060C \u0648\u062A\u0648\u064A\u0643\u0647 \u0634\u063A\u0627\u0644" : "\u060C \u0648\u062A\u0648\u064A\u0643\u0647 \u0645\u0627 \u0627\u0634\u062A\u063A\u0644"), pack ? "g" : "a", pack ? "" : "pack" }); if (faster > 0) l.Add(new string[] { "\u0634\u0627\u0634\u062A\u0643 \u0639\u0644\u0649 " + rate + " \u0648\u062A\u0642\u062F\u0631 " + faster, "a", "rate" }); if (diskFull) l.Add(new string[] { "\u0627\u0644\u0642\u0631\u0635 \u0634\u0628\u0647 \u0645\u0644\u064A\u0627\u0646", "r", "clean" }); else if (junk > 500L << 20) l.Add(new string[] { "\u0639\u0646\u062F\u0643 " + Broom.Size(junk) + " \u0645\u0644\u0641\u0627\u062A \u0645\u0624\u0642\u062A\u0629", "a", "clean" }); if (b.Count > 4) l.Add(new string[] { b.Count + " \u0628\u0631\u0627\u0645\u062C \u062A\u0641\u062A\u062D \u0645\u0639 \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", "a", "boot" });
      List<string> want = new List<string>(new string[] { "gamemode", "dvr", "accel", "sticky" }); if (fit > 0 && fit < 5) want.AddRange(new string[] { "glass", "anim", "back" }); foreach (string id in want) { Tw x = One.Get(id); if (!One.On(x)) l.Add(new string[] { x.Name + ": " + x.Does, "a", "tw:" + id }); }
      if (l.Count == 1 && pack) l.Add(new string[] { "\u0643\u0644 \u0634\u064A \u0645\u0636\u0628\u0648\u0637", "g", "" }); Later(delegate { advice = l; scanning = false; if (page == PSub && tool == TAuto) Lay(); dirty = true; });
    }); t.IsBackground = true; t.Start();
  }
  void Follow(string to) {
    if (to.StartsWith("tw:")) { One.Set(One.Get(to.Substring(3)), true); Scan(); } else if (to == "pack") { Quit(); page = PTweak; Speak(); } else if (to == "rate") OpenTool(TScreen); else if (to == "clean") OpenTool(TClean); else if (to == "boot") OpenTool(TBoot);
  }
  void Point() {
    string run = DateTime.Now.Ticks.ToString(); Cover("\u0646\u0633\u0648\u064A \u0646\u0642\u0637\u0629 \u0627\u0633\u062A\u0631\u062C\u0627\u0639", "\u0627\u0636\u063A\u0637 Yes \u0648\u0627\u0633\u062A\u0646\u0649 \u062F\u0642\u064A\u0642\u0629", true, Look.Amber, null, null, null, null);
    Thread t = new Thread(delegate() {
      try { ProcessStartInfo i = new ProcessStartInfo(self, "point " + WindowsIdentity.GetCurrent().User.Value + " " + run); i.UseShellExecute = true; i.Verb = "runas"; i.WindowStyle = ProcessWindowStyle.Hidden; using (Process p = Process.Start(i)) if (p != null) p.WaitForExit(300000); } catch { }
      Dictionary<string, string> r = Result(run); bool ok = r != null && r.ContainsKey("failed") && r["failed"] == "0"; if (ok) Diary.Add("\u0646\u0642\u0637\u0629 \u0627\u0633\u062A\u0631\u062C\u0627\u0639 \u0648\u064A\u0646\u062F\u0648\u0632");
      Later(delegate { if (ok) Cover("\u062A\u0645! \u0627\u0644\u0646\u0642\u0637\u0629 \u062C\u0627\u0647\u0632\u0629", "\u062A\u0631\u062C\u0639 \u0644\u0647\u0627 \u0645\u0646 System Restore", false, Look.Mint, null, null, null, "\u0631\u062C\u0648\u0639"); else Cover("\u0645\u0627 \u0627\u0646\u0639\u0645\u0644\u062A \u0627\u0644\u0646\u0642\u0637\u0629", "\u064A\u0645\u0643\u0646 \u062D\u0645\u0627\u064A\u0629 \u0627\u0644\u0646\u0638\u0627\u0645 \u0645\u0637\u0641\u064A\u0629\u060C \u0623\u0648 \u0633\u0648\u064A\u062A \u0648\u062D\u062F\u0629 \u0627\u0644\u064A\u0648\u0645", false, Look.Coral, null, "\u0627\u0641\u062A\u062D \u062D\u0645\u0627\u064A\u0629 \u0627\u0644\u0646\u0638\u0627\u0645", delegate { Hide(true); Open(Win.Tool("SystemPropertiesProtection.exe")); }, "\u0631\u062C\u0648\u0639"); });
    }); t.IsBackground = true; t.Start();
  }
  static long Hit(string to, out int lost) { long best = -1; lost = 0; for (int i = 0; i < 5; i++) try { using (Ping p = new Ping()) { PingReply r = p.Send(to, 1000); if (r != null && r.Status == IPStatus.Success) best = best < 0 ? r.RoundtripTime : Math.Min(best, r.RoundtripTime); else lost++; } } catch { lost++; } return best; }
  void Diagnose() {
    testing = true; hint = "\u0646\u0641\u062D\u0635 \u0646\u062A\u0643..."; Lay(); dirty = true; Thread t = new Thread(delegate() {
      List<string[]> l = new List<string[]>(); string gate = null; try { foreach (NetworkInterface n in NetworkInterface.GetAllNetworkInterfaces()) if (n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback) foreach (GatewayIPAddressInformation a in n.GetIPProperties().GatewayAddresses) if (a.Address.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork && a.Address.ToString() != "0.0.0.0") { gate = a.Address.ToString(); if (n.NetworkInterfaceType == NetworkInterfaceType.Wireless80211) l.Add(new string[] { "\u0646\u0648\u0639 \u0627\u0644\u0646\u062A", "\u0648\u0627\u064A \u0641\u0627\u064A", "a" }); else l.Add(new string[] { "\u0646\u0648\u0639 \u0627\u0644\u0646\u062A", "\u0633\u0644\u0643", "g" }); break; } } catch { }
      int lost, far; long near = gate == null ? -1 : Hit(gate, out lost), net = Hit("1.1.1.1", out far); l.Add(new string[] { "\u0627\u0644\u0631\u0627\u0648\u062A\u0631", near < 0 ? "\u0645\u0627 \u064A\u0631\u062F" : near + " ms", near < 0 ? "a" : near > 10 ? "a" : "g" }); l.Add(new string[] { "\u0627\u0644\u0646\u062A", net < 0 ? "\u0645\u0642\u0637\u0648\u0639" : net + " ms" + (far > 0 ? "\u060C \u0636\u0627\u0639 " + far + " \u0645\u0646 5" : ""), net < 0 || far > 1 ? "r" : net > 80 || far > 0 ? "a" : "g" });
      Stopwatch s = Stopwatch.StartNew(); bool ok = true; try { System.Net.Dns.GetHostEntry("www.roblox.com"); } catch { ok = false; } long dns = s.ElapsedMilliseconds; l.Add(new string[] { "DNS", ok ? dns + " ms" : "\u0645\u0627 \u064A\u0634\u062A\u063A\u0644", !ok ? "r" : dns > 200 ? "a" : "g" });
      string say = net < 0 && near >= 0 ? "\u0627\u0644\u0631\u0627\u0648\u062A\u0631 \u0634\u063A\u0627\u0644 \u0628\u0633 \u0627\u0644\u0646\u062A \u0645\u0642\u0637\u0648\u0639. \u0643\u0644\u0651\u0645 \u0634\u0631\u0643\u0629 \u0627\u0644\u0646\u062A" : net < 0 ? "\u0645\u0627 \u0641\u064A\u0647 \u0646\u062A. \u0634\u064A\u0643 \u0639\u0644\u0649 \u0627\u0644\u0633\u0644\u0643 \u0623\u0648 \u0627\u0644\u0631\u0627\u0648\u062A\u0631" : !ok ? "\u0627\u0644\u0645\u0634\u0643\u0644\u0629 \u0645\u0646 DNS. \u062C\u0631\u0651\u0628 \u00AB\u0627\u0645\u0633\u062D DNS\u00BB" : near > 10 ? "\u0627\u0644\u0648\u0627\u064A \u0641\u0627\u064A \u0639\u0646\u062F\u0643 \u0628\u0637\u064A\u0621. \u0642\u0631\u0651\u0628 \u0645\u0646 \u0627\u0644\u0631\u0627\u0648\u062A\u0631 \u0623\u0648 \u062D\u0637 \u0633\u0644\u0643" : far > 0 ? "\u0641\u064A\u0647 \u062A\u0642\u0637\u064A\u0639 \u0645\u0646 \u0634\u0631\u0643\u0629 \u0627\u0644\u0646\u062A" : "\u0646\u062A\u0643 \u0633\u0644\u064A\u0645"; Later(delegate { health = l.ToArray(); hint = say; testing = false; if (page == PSub && tool == TNet) Lay(); dirty = true; });
    }); t.IsBackground = true; t.Start();
  }

  // ---------------------------------------------------------------- drawing the new pages
  static Rectangle Of(Rectangle c, int x, int y, int w, int h) { return new Rectangle(c.X + Look.S(x), c.Y + Look.S(y), Look.S(w), Look.S(h)); }
  static void Done(Graphics g, Rectangle r, string text) { Look.Fill(g, r, 10, Color.FromArgb(255, 28, 92, 62)); Look.Text(g, text, 15, r, Look.Mint, Look.Mid, true); }
  static void Card(Graphics g, Rectangle r, bool on) { Look.Fill(g, r, 16, Color.FromArgb(215, 22, 24, 34)); Look.Line(g, r, 16, on ? Color.FromArgb(200, Look.Mint) : Color.FromArgb(60, 255, 255, 255), Math.Max(1f, (on ? 2f : 1f) * Look.K)); }
  static Color Tone(string c) { return c == "g" ? Look.Mint : c == "a" ? Look.Amber : Look.Coral; }
  void DrawMore(Graphics g, ref string say) {
    if (tool == TDash) {
      int[] n = { meter == null ? -1 : meter.Cpu, meter == null ? -1 : meter.Gpu, meter == null ? -1 : meter.Ram }; string[] w = { "CPU", "GPU", "RAM" };
      for (int i = 0; i < 3; i++) { Rectangle r = Look.R(1056 - 336 - i * 348, 168, 336, 138); Card(g, r, false); Color c = n[i] >= 90 ? Look.Coral : n[i] >= 70 ? Look.Amber : Skin.Accent; Look.Text(g, w[i], 24, Of(r, 180, 12, 136, 40), Look.White, Look.End, false); Look.Text(g, n[i] < 0 ? "--" : n[i] + "%", 40, Of(r, 20, 8, 150, 52), c, Look.Start, false); Look.Text(g, facts.Length > i ? facts[i][1] : "", 17, Of(r, 20, 60, 296, 30), Look.Muted, Look.Mid, false); Rectangle b = Of(r, 20, 100, 296, 18); Look.Fill(g, b, 9, Look.Grey); if (n[i] > 3) Look.Fill(g, new Rectangle(b.X, b.Y, b.Width * n[i] / 100, b.Height), 9, c); }
      Rectangle a = Look.R(546, 318, 510, 300), z = Look.R(24, 318, 510, 300); Card(g, a, false); Card(g, z, false); Look.Text(g, "\u062D\u0627\u0644\u0629 \u0627\u0644\u0646\u0638\u0627\u0645", 24, Of(a, 200, 10, 290, 40), Look.White, Look.End, true); List<string[]> l = new List<string[]>(); for (int i = 3; i < facts.Length; i++) l.Add(new string[] { facts[i][0], facts[i][1] }); l.Add(new string[] { "\u0634\u063A\u0627\u0644 \u0645\u0646", Awake() });
      for (int i = 0; i < l.Count && i < 4; i++) { Look.Text(g, l[i][0], 20, Of(a, 380, 60 + i * 42, 110, 38), Skin.Accent, Look.End, true); Look.Text(g, l[i][1], 19, Of(a, 16, 60 + i * 42, 356, 38), Look.White, Look.End, l[i][0] == "\u0634\u063A\u0627\u0644 \u0645\u0646"); } Look.Disc(g, Of(a, 472, 246, 18, 18), checkColor); Look.Text(g, check, 20, Of(a, 16, 234, 446, 42), Look.White, Look.End, true);
      Look.Text(g, "\u0622\u062E\u0631 \u0627\u0644\u062A\u0639\u062F\u064A\u0644\u0627\u062A", 24, Of(z, 200, 10, 290, 40), Look.White, Look.End, true); DrawLog(g, z, 60, 5); if (say == "") say = "\u0627\u0644\u0623\u0632\u0631\u0627\u0631 \u062A\u062D\u062A \u062A\u0634\u062A\u063A\u0644 \u0628\u0636\u063A\u0637\u0629 \u0648\u062D\u062F\u0629";
    }
    if (tool == TOne) { List<Tw> l = OfGroup(); for (int i = 0; i < 8 && sheetNo * 8 + i < l.Count; i++) { Tw t = l[sheetNo * 8 + i]; Rectangle r = Card(i); bool on = applied[t.Id]; Card(g, r, on); Look.Text(g, t.Name, 24, Of(r, 150, 8, 344, 40), Look.White, Look.End, true); Look.Text(g, t.Does, 18, Of(r, 150, 46, 344, 30), Look.Muted, Look.End, true); if (on) Done(g, Of(r, 410, 78, 84, 23), "\u0645\u0637\u0628\u0651\u0642"); else Look.Text(g, Groups[t.Kind + 1], 15, Of(r, 330, 78, 164, 23), Skin.Accent, Look.End, true); } if (say == "") say = "\u0643\u0644 \u062A\u0648\u064A\u0643 \u0644\u062D\u0627\u0644\u0647\u060C \u0648\u0645\u0627 \u064A\u062D\u062A\u0627\u062C Yes. \u0648\u064A\u0631\u062C\u0639 \u0645\u062A\u0649 \u0645\u0627 \u062A\u0628\u064A"; }
    if (tool == TProf) {
      if (prof < 4) { List<string> ids = One.Of(prof); if (prof == 3) { Card(g, Look.R(24, 236, 1032, 340), false); int on = 0; foreach (Tw t in One.All) if (applied[t.Id]) on++; Look.Text(g, on == 0 ? "\u0648\u064A\u0646\u062F\u0648\u0632\u0643 \u0639\u0644\u0649 \u0625\u0639\u062F\u0627\u062F\u0627\u062A\u0647 \u0627\u0644\u0623\u0635\u0644\u064A\u0629" : "\u0639\u0646\u062F\u0643 " + on + " \u062A\u0648\u064A\u0643 \u0645\u0637\u0628\u0651\u0642", 40, Look.R(44, 320, 992, 80), Look.White, Look.Mid, true); Look.Text(g, "\u0647\u0630\u0627 \u064A\u0631\u062C\u0651\u0639\u0647\u0627 \u0643\u0644\u0647\u0627 \u0645\u062B\u0644 \u0645\u0627 \u0643\u0627\u0646\u062A", 26, Look.R(44, 410, 992, 50), Look.Muted, Look.Mid, true); }
        for (int i = 0; i < ids.Count; i++) { Tw t = One.Get(ids[i]); Rectangle r = Look.R(1056 - 510 - i % 2 * 522, 236 + i / 2 * 88, 510, 80); bool on = applied[t.Id]; Card(g, r, on); Look.Text(g, t.Name, 23, Of(r, 120, 4, 374, 40), Look.White, Look.End, true); Look.Text(g, t.Does, 17, Of(r, 120, 44, 374, 28), Look.Muted, Look.End, true); if (on) Done(g, Of(r, 18, 26, 90, 28), "\u0645\u0637\u0628\u0651\u0642"); } }
      if (say == "") say = prof == 4 ? "\u0627\u062E\u062A\u0631 \u0627\u0644\u0644\u064A \u062A\u0628\u064A\u0647 \u0628\u0627\u0644\u0623\u062E\u0636\u0631\u060C \u0648\u0628\u0639\u062F\u0647\u0627 \u0637\u0628\u0651\u0642" : One.ProfileEnglish[prof] + " Profile";
    }
    if (tool == TAuto) {
      if (advice.Count == 0) { ToolIcon(g, 12, Look.R(540, 300, 1, 1).X, Look.S(300), Skin.Accent); Look.Text(g, scanning ? "\u0646\u0641\u062D\u0635 \u062C\u0647\u0627\u0632\u0643..." : "\u0646\u0641\u062D\u0635 \u062C\u0647\u0627\u0632\u0643 \u0648\u0646\u0642\u062A\u0631\u062D \u0639\u0644\u064A\u0643", 38, Look.R(24, 370, 1032, 80), Look.White, Look.Mid, true); }
      for (int i = 0; i < advice.Count && i < 7; i++) { Rectangle r = Look.R(24, 172 + i * 63, 1032, 56); Card(g, r, false); Look.Disc(g, Of(r, 1000, 19, 18, 18), Tone(advice[i][1])); Look.Text(g, advice[i][0], 23, Of(r, 160, 0, 826, 56), Look.White, Look.End, true); } if (say == "") say = "\u0645\u0627 \u064A\u063A\u064A\u0651\u0631 \u0634\u064A \u0625\u0644\u0627 \u0625\u0630\u0627 \u0636\u063A\u0637\u062A";
    }
    if (tool == TMods) {
      List<Mod> l = Shop(); for (int i = 0; i < 6 && sheetNo * 6 + i < l.Count; i++) { Mod m = l[sheetNo * 6 + i]; Rectangle r = ModCard(i), p = Of(r, 8, 8, 320, 94); bool on = m.Url == null && Mods.On(m); string no = Fits(m); Card(g, r, on); Bitmap b; string id = m.Id + p.Width; if (!shots.TryGetValue(id, out b)) { b = new Bitmap(p.Width, p.Height, PixelFormat.Format32bppPArgb); using (Graphics q = Graphics.FromImage(b)) { q.SmoothingMode = SmoothingMode.AntiAlias; Mods.Picture(q, m, new Rectangle(0, 0, p.Width, p.Height)); } shots[id] = b; } g.DrawImage(b, p.X, p.Y, p.Width, p.Height);
        Look.Text(g, m.Name, 22, Of(r, 12, 104, 312, 36), Look.White, Look.End, true); Look.Text(g, no != "" ? no : m.Does, 16, Of(r, 12, 138, 312, 28), no != "" ? Look.Amber : Look.Muted, Look.End, true); if (on) Done(g, Of(r, 236, 182, 88, 25), "\u0645\u0631\u0643\u0651\u0628"); else if (no == "") Look.Text(g, m.Url != null ? "\u0631\u0633\u0645\u064A" : "\u0645\u062A\u0648\u0627\u0641\u0642", 15, Of(r, 240, 176, 84, 20), Look.Mint, Look.End, true); if (m.Url == null) Look.Text(g, "v" + m.Ver, 15, Of(r, 172, on ? 184 : 196, on ? 60 : 152, 20), Look.Muted, Look.End, false); }
      if (say == "") say = "\u0627\u0644\u0645\u0648\u062F\u0627\u062A \u0645\u0646 \u0635\u0646\u0639 \u0627\u0644\u0645\u0646\u064A\u0648. \u0648\u0644\u0644\u0623\u0644\u0639\u0627\u0628 \u0635\u0641\u062D\u0627\u062A\u0647\u0627 \u0627\u0644\u0631\u0633\u0645\u064A\u0629\u060C \u0639\u0634\u0627\u0646 \u0645\u0627 \u062A\u062A\u0628\u0646\u062F";
    }
    if (tool == TBack) {
      Look.Text(g, "\u0646\u0633\u062E\u0643 \u0627\u0644\u0645\u062D\u0641\u0648\u0638\u0629", 23, Look.R(548, 252, 508, 40), Look.White, Look.End, true); Look.Text(g, "\u0633\u062C\u0644 \u0627\u0644\u062A\u0639\u062F\u064A\u0644\u0627\u062A", 23, Look.R(24, 252, 508, 40), Look.White, Look.End, true); string[] l = Vault.List(); for (int i = 0; i < 5 && i < l.Length; i++) { Rectangle r = Look.R(548, 302 + i * 76, 508, 66); Card(g, r, false); Look.Text(g, Vault.Say(l[i]), 23, Of(r, 150, 0, 340, 66), Look.White, Look.End, false); } if (l.Length == 0) { Card(g, Look.R(548, 302, 508, 120), false); Look.Text(g, "\u0645\u0627 \u0639\u0646\u062F\u0643 \u0646\u0633\u062E \u0644\u0644\u062D\u064A\u0646", 24, Look.R(560, 302, 484, 120), Look.Muted, Look.Mid, true); }
      Rectangle z = Look.R(24, 302, 508, 390); Card(g, z, false); DrawLog(g, z, 12, 9); if (say == "") say = "\u0627\u0644\u0646\u0633\u062E\u0629 \u0641\u064A\u0647\u0627 \u0625\u0639\u062F\u0627\u062F\u0627\u062A \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632 \u0627\u0644\u0644\u064A \u064A\u063A\u064A\u0651\u0631\u0647\u0627 \u0627\u0644\u0645\u0646\u064A\u0648\u060C \u0648\u0623\u0644\u0639\u0627\u0628\u0643\u060C \u0648\u0627\u0644\u0645\u0646\u064A\u0648";
    }
    if (tool == TMouse) {
      Card(g, Look.R(24, 172, 1032, 126), false); Look.Text(g, "\u0633\u0631\u0639\u0629 \u0627\u0644\u0645\u0627\u0648\u0633", 23, Look.R(600, 178, 436, 40), Look.White, Look.End, true); Card(g, Look.R(24, 310, 1032, 126), false); Look.Text(g, "\u0627\u0644\u0643\u064A\u0628\u0648\u0631\u062F: \u0643\u0645 \u064A\u0633\u062A\u0646\u0649 \u0642\u0628\u0644 \u0645\u0627 \u064A\u0643\u0631\u0631 \u0627\u0644\u0632\u0631", 23, Look.R(400, 314, 636, 40), Look.White, Look.End, true);
      string[] t = { "accel", "sticky", "repeat" }; for (int i = 0; i < 3; i++) { Tw x = One.Get(t[i]); bool on = One.On(x); Rectangle r = Look.R(1056 - 336 - i * 348, 446, 336, 246); Card(g, r, on); Look.Text(g, x.Name, 25, Of(r, 12, 22, 312, 44), Look.White, Look.Mid, true); Look.Text(g, x.Does, 19, Of(r, 12, 70, 312, 34), Look.Muted, Look.Mid, true); if (on) Done(g, Of(r, 118, 118, 100, 30), "\u0645\u0637\u0628\u0651\u0642"); } if (say == "") say = "\u0633\u0631\u0639\u0629 10 \u0647\u064A \u0627\u0644\u0639\u0627\u062F\u064A\u0629\u060C \u0648\u0623\u062F\u0642 \u0634\u064A \u0644\u0644\u0625\u064A\u0645";
    }
    if (tool == TScreen) { Card(g, Look.R(24, 176, 1032, 156), false); Look.Text(g, "\u0633\u0631\u0639\u0629 \u0627\u0644\u0634\u0627\u0634\u0629", 25, Look.R(600, 186, 436, 44), Look.White, Look.End, true); Card(g, Look.R(24, 350, 1032, 180), false); Look.Text(g, "\u0635\u0641\u062D\u0627\u062A \u0627\u0644\u0648\u064A\u0646\u062F\u0648\u0632", 25, Look.R(600, 362, 436, 44), Look.White, Look.End, true); if (say == "") say = "\u0625\u0630\u0627 \u0645\u0627 \u0637\u0644\u0639\u062A \u0627\u0644\u0635\u0648\u0631\u0629\u060C \u062A\u0631\u062C\u0639 \u0644\u062D\u0627\u0644\u0647\u0627 \u0628\u0639\u062F 15 \u062B\u0627\u0646\u064A\u0629"; }
    if (tool == TFind) { List<KeyValuePair<string[], Action>> h = Hits(); for (int i = 0; i < h.Count; i++) { Rectangle r = Look.R(24, 172 + i * 66, 1032, 60); Card(g, r, false); Look.Text(g, h[i].Key[0], 24, Of(r, 400, 0, 612, 60), Look.White, Look.End, true); Look.Text(g, h[i].Key[1], 19, Of(r, 180, 0, 200, 60), Skin.Accent, Look.Mid, true); } if (h.Count == 0) Look.Text(g, find == "" ? "\u0627\u0643\u062A\u0628 \u0627\u0633\u0645 \u0644\u0639\u0628\u0629 \u0623\u0648 \u062A\u0648\u064A\u0643 \u0623\u0648 \u0645\u0648\u062F" : "\u0645\u0627 \u0644\u0642\u064A\u062A \u0634\u064A", 30, Look.R(24, 340, 1032, 70), Look.Muted, Look.Mid, true); if (say == "") say = "\u064A\u0628\u062D\u062B \u0641\u064A \u0627\u0644\u0623\u0644\u0639\u0627\u0628 \u0648\u0627\u0644\u062A\u0648\u064A\u0643\u0627\u062A \u0648\u0627\u0644\u0645\u0648\u062F\u0627\u062A \u0648\u0627\u0644\u0623\u062F\u0648\u0627\u062A"; }
  }
  static void DrawLog(Graphics g, Rectangle r, int y, int n) { string[] l = Diary.Read(); for (int i = 0; i < n && i < l.Length; i++) { string[] p = l[i].Split('|'); if (p.Length < 2) continue; Look.Text(g, p[1], 19, Of(r, 126, y + i * 41, 366, 38), Look.White, Look.End, true); Look.Text(g, p[0], 16, Of(r, 14, y + i * 41, 106, 38), Look.Muted, Look.Start, false); } if (l.Length == 0) Look.Text(g, "\u0645\u0627 \u062A\u063A\u064A\u0651\u0631 \u0634\u064A \u0644\u0644\u062D\u064A\u0646", 22, Of(r, 14, y + 50, 480, 60), Look.Muted, Look.Mid, true); }
}

public static class App {
  public static void Run(string self) {
    bool first;
    using (Mutex one = new Mutex(true, "GAME_MENU_one", out first)) {
      if (!first) return;
      try { Badge.SetCurrentProcessExplicitAppUserModelID("GAME.MENU"); } catch { }   // its own button in the taskbar, not PowerShell's
      Application.EnableVisualStyles();
      Application.Run(new MenuForm(self));
    }
  }
}
}
#==AIM==#
namespace GameAim {
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.IO; using System.Runtime.InteropServices; using System.Threading; using System.Windows.Forms;

// ------------------------------------------------------------------ aim dots: a small picture in the middle of the screen, on top of everything.
// It only draws. It does not look at any game, does not touch one, and clicks go straight through it.
public static class Dot {
  public const int Shapes = 18;
  public static readonly Color[] Colors = new Color[] { Color.FromArgb(57, 255, 106), Color.FromArgb(0, 229, 255), Color.FromArgb(255, 48, 48), Color.FromArgb(255, 230, 0), Color.FromArgb(255, 74, 240), Color.FromArgb(255, 255, 255) };
  public static readonly string Dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GAME_MENU"), Note = Path.Combine(Dir, "aim.txt");
  // shape, colour, size, on
  public static int[] Read() {
    int[] v = new int[] { 0, 0, 1, 0 };
    try { string[] p = File.ReadAllText(Note).Trim().Split(' '); for (int i = 0; i < 4 && i < p.Length; i++) { int n; if (int.TryParse(p[i], out n)) v[i] = n; } } catch { }
    v[0] = Math.Max(0, Math.Min(Shapes - 1, v[0])); v[1] = Math.Max(0, Math.Min(Colors.Length - 1, v[1])); v[2] = Math.Max(0, Math.Min(2, v[2])); return v;
  }
  public static void Write(int[] v) { try { Directory.CreateDirectory(Dir); File.WriteAllText(Note, v[0] + " " + v[1] + " " + v[2] + " " + v[3]); } catch { } }
  public static bool Running() { Mutex m; try { if (!Mutex.TryOpenExisting("GAME_MENU_aim", out m)) return false; m.Dispose(); return true; } catch { return false; } }

  // The shapes from the ninth on, as lines: x1, y1, x2, y2 ... from the middle; each row is one line, a first number of 1 closes it.
  static readonly float[][][] Lines = new float[][][] {
    new float[][] { new float[] { 1, 0, -8, 8, 0, 0, 8, -8, 0 } },                                                                                  // diamond
    new float[][] { new float[] { 1, -7, -7, 7, -7, 7, 7, -7, 7 } },                                                                                // square with a dot
    new float[][] { new float[] { 1, 0, -9, 8, 5, -8, 5 } },                                                                                        // triangle with a dot
    new float[][] { new float[] { 0, -7, 7, 0, 0, 7, 7 } },                                                                                         // arrow: its tip is the middle
    new float[][] { new float[] { 0, -7, 7, 0, 0, 7, 7 }, new float[] { 0, -7, 13, 0, 6, 7, 13 } },                                                 // two arrows
    new float[][] { new float[] { 0, 0, -10, 0, -6 }, new float[] { 0, 0, 10, 0, 6 }, new float[] { 0, -10, 0, -6, 0 }, new float[] { 0, 10, 0, 6, 0 } },   // ring with four marks
    new float[][] { new float[] { 0, -8, -4, -8, -8, -4, -8 }, new float[] { 0, 4, -8, 8, -8, 8, -4 }, new float[] { 0, 8, 4, 8, 8, 4, 8 }, new float[] { 0, -4, 8, -8, 8, -8, 4 } },   // corners with a dot
    new float[][] { new float[] { 0, 0, 3, 0, 10 }, new float[] { 0, -2.6f, -1.5f, -8.6f, -5 }, new float[] { 0, 2.6f, -1.5f, 8.6f, -5 } }          // three lines
  };
  static void More(Graphics g, Brush b, int shape, float o, float u, float x, float y) {
    int k = shape - 8; if (k < 0) return;
    if (k < Lines.Length) using (Pen p = new Pen(b, 2f * u + 2 * o)) {
      p.LineJoin = LineJoin.Round; p.StartCap = p.EndCap = LineCap.Round;
      foreach (float[] l in Lines[k]) { PointF[] q = new PointF[l.Length / 2]; for (int i = 0; i < q.Length; i++) q[i] = new PointF(x + l[1 + 2 * i] * u, y + l[2 + 2 * i] * u); if (l[0] == 1) g.DrawPolygon(p, q); else g.DrawLines(p, q); }
      if (k == 1 || k == 2 || k == 6) { float d = 1.5f * u + o; g.FillEllipse(b, x - d, y - d, 2 * d, 2 * d); }
      if (k == 5) g.DrawEllipse(p, x - 5 * u, y - 5 * u, 10 * u, 10 * u);
    }
    using (GraphicsPath s = new GraphicsPath()) {
      if (k == 8) { s.AddBezier(x, y + 6.5f * u, x - 12 * u, y - 1.5f * u, x - 6 * u, y - 10 * u, x, y - 3.4f * u); s.AddBezier(x, y - 3.4f * u, x + 6 * u, y - 10 * u, x + 12 * u, y - 1.5f * u, x, y + 6.5f * u); s.CloseFigure(); }   // heart
      if (k == 9) { PointF[] q = new PointF[10]; for (int i = 0; i < 10; i++) { double r = (i % 2 == 0 ? 8.5 : 3.6) * u, w = -Math.PI / 2 + i * Math.PI / 5; q[i] = new PointF(x + (float)(Math.Cos(w) * r), y + (float)(Math.Sin(w) * r)); } s.AddPolygon(q); }   // star
      if (k > 7) { if (o > 0) using (Pen p = new Pen(b, 2 * o)) { p.LineJoin = LineJoin.Round; g.DrawPath(p, s); } g.FillPath(b, s); }
    }
  }
  static void Bar(Graphics g, Brush b, float x, float y, float l, float t, float w, float h) { g.FillRectangle(b, x + l, y + t, w, h); }
  // Drawn twice: first a little fatter in black, so it shows on snow too.
  public static void Draw(Graphics g, int shape, Color c, float u, float x, float y) {
    for (int pass = 0; pass < 2; pass++) {
      float o = pass == 0 ? Math.Max(1f, u * 0.6f) : 0f, t = 2f * u, gap = 3f * u, l = 6f * u;
      using (SolidBrush b = new SolidBrush(pass == 0 ? Color.FromArgb(190, 0, 0, 0) : c)) {
        bool cross = shape == 1 || shape == 5 || shape == 6;
        if (cross) {
          g.SmoothingMode = SmoothingMode.None;
          Bar(g, b, x, y, -gap - l - o, -t / 2 - o, l + 2 * o, t + 2 * o); Bar(g, b, x, y, gap - o, -t / 2 - o, l + 2 * o, t + 2 * o); Bar(g, b, x, y, -t / 2 - o, gap - o, t + 2 * o, l + 2 * o);
          if (shape != 6) Bar(g, b, x, y, -t / 2 - o, -gap - l - o, t + 2 * o, l + 2 * o);
        }
        if (shape == 2) { g.SmoothingMode = SmoothingMode.None; Bar(g, b, x, y, -l - o, -t / 2 - o, 2 * l + 2 * o, t + 2 * o); Bar(g, b, x, y, -t / 2 - o, -l - o, t + 2 * o, 2 * l + 2 * o); }
        g.SmoothingMode = SmoothingMode.AntiAlias;
        More(g, b, shape, o, u, x, y);
        if (shape == 0 || shape == 4 || shape == 5) { float d = (shape == 0 ? 2.6f : 1.5f) * u + o; g.FillEllipse(b, x - d, y - d, 2 * d, 2 * d); }
        if (shape == 3 || shape == 4) using (Pen p = new Pen(b, 1.8f * u + 2 * o)) g.DrawEllipse(p, x - 7f * u, y - 7f * u, 14f * u, 14f * u);
        if (shape == 7) using (Pen p = new Pen(b, 2f * u + 2 * o)) for (int q = 0; q < 4; q++) { float sx = q % 2 == 0 ? 1 : -1, sy = q < 2 ? 1 : -1, a = 2.4f * u - o * 0.7f, e = 7f * u + o * 0.7f; g.DrawLine(p, x + sx * a, y + sy * a, x + sx * e, y + sy * e); }
      }
    }
  }
}

public class Overlay : Form {
  [StructLayout(LayoutKind.Sequential)] struct P2 { public int X, Y; public P2(int x, int y) { X = x; Y = y; } }
  [StructLayout(LayoutKind.Sequential, Pack = 1)] struct Mix { public byte Op, Flags, Alpha, Format; }
  [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr h, IntPtr screen, ref P2 at, ref P2 size, IntPtr from, ref P2 src, int key, ref Mix m, int how);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint how);
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("psapi.dll")] static extern bool EmptyWorkingSet(IntPtr p);
  const int Box = 128; string shown = ""; int ticks; readonly System.Windows.Forms.Timer beat = new System.Windows.Forms.Timer();

  public Overlay() {
    FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Text = "GAME MENU AIM"; Size = new Size(Box, Box);
    beat.Interval = 300; beat.Tick += delegate { Look(); }; beat.Start();
  }
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get { CreateParams c = base.CreateParams; c.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x08000000 | 8; return c; } }   // see-through, clicks pass, no taskbar button, never takes the keyboard, on top
  protected override void OnShown(EventArgs e) { base.OnShown(e); Look(); }
  void Look() {
    int[] v = Dot.Read(); if (v[3] == 0) { Close(); return; }
    Rectangle s = Screen.PrimaryScreen.Bounds; string now = v[0] + " " + v[1] + " " + v[2] + " " + s.Width + " " + s.Height;
    if (now != shown) { shown = now; Put(v, s); }
    ticks++; if (ticks % 5 == 0) SetWindowPos(Handle, (IntPtr)(-1), 0, 0, 0, 0, 0x13);          // stays on top
    if (ticks == 12) { GC.Collect(); EmptyWorkingSet(GetCurrentProcess()); }                      // gives its memory back to the game
  }
  void Put(int[] v, Rectangle s) {
    using (Bitmap b = new Bitmap(Box, Box, PixelFormat.Format32bppPArgb)) {
      using (Graphics g = Graphics.FromImage(b)) Dot.Draw(g, v[0], Dot.Colors[v[1]], (v[2] == 0 ? 1f : v[2] == 1 ? 1.5f : 2f) * Math.Max(1f, s.Height / 1080f), Box / 2, Box / 2);
      IntPtr screen = GetDC(IntPtr.Zero), dc = CreateCompatibleDC(screen), h = b.GetHbitmap(Color.FromArgb(0)), old = SelectObject(dc, h);
      P2 at = new P2(s.X + s.Width / 2 - Box / 2, s.Y + s.Height / 2 - Box / 2), size = new P2(Box, Box), zero = new P2(0, 0); Mix m = new Mix(); m.Alpha = 255; m.Format = 1;
      UpdateLayeredWindow(Handle, screen, ref at, ref size, dc, ref zero, 0, ref m, 2);
      SelectObject(dc, old); DeleteObject(h); DeleteDC(dc); ReleaseDC(IntPtr.Zero, screen);
    }
  }
  public static void Run() {
    bool first; using (Mutex one = new Mutex(true, "GAME_MENU_aim", out first)) { if (first) Application.Run(new Overlay()); }
  }
}
}
namespace GameAim {
using System; using System.Collections.Generic; using System.Diagnostics; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.IO; using System.Net.NetworkInformation; using System.Runtime.InteropServices; using System.Threading; using System.Windows.Forms;

// ------------------------------------------------------------------ the numbers over the game: how busy the PC is, and how many pictures a second
// It asks Windows, never the game: nothing is put into a game and no game memory is read.
public class Meter : IDisposable {
  [StructLayout(LayoutKind.Sequential)] struct Mem { public uint Size, Load; public ulong a, b, c, d, e, f, g; }
  [StructLayout(LayoutKind.Sequential)] struct Item { public IntPtr Name; public uint State, Gap; public double Value; }
  [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref Mem m);
  [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
  [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern uint PdhOpenQueryW(string source, IntPtr user, out IntPtr query);
  [DllImport("pdh.dll", CharSet = CharSet.Unicode)] static extern uint PdhAddEnglishCounterW(IntPtr query, string path, IntPtr user, out IntPtr counter);
  [DllImport("pdh.dll")] static extern uint PdhCollectQueryData(IntPtr query);
  [DllImport("pdh.dll")] static extern uint PdhGetFormattedCounterArrayW(IntPtr counter, uint how, ref uint bytes, out uint count, IntPtr items);
  [DllImport("pdh.dll")] static extern uint PdhCloseQuery(IntPtr query);
  public volatile int Cpu = -1, Gpu = -1, Ram = -1, Ping = -1; long idle, all; IntPtr query, card; volatile bool done; readonly bool ping;
  public Meter(bool withPing) {
    ping = withPing; Thread t = new Thread(Work); t.IsBackground = true; t.Start();
  }
  void Work() {
    try { if (PdhOpenQueryW(null, IntPtr.Zero, out query) != 0 || PdhAddEnglishCounterW(query, "\\GPU Engine(*engtype_3D)\\Utilization Percentage", IntPtr.Zero, out card) != 0) card = IntPtr.Zero; else PdhCollectQueryData(query); } catch { card = IntPtr.Zero; }
    for (int n = 0; !done; n++) {
      try { Mem m = new Mem(); m.Size = (uint)Marshal.SizeOf(typeof(Mem)); if (GlobalMemoryStatusEx(ref m)) Ram = (int)m.Load; } catch { }
      try { long i, k, u; if (GetSystemTimes(out i, out k, out u)) { long a = k + u; if (all > 0 && a > all) Cpu = (int)Math.Max(0, Math.Min(100, 100 - 100.0 * (i - idle) / (a - all) + 0.5)); idle = i; all = a; } } catch { }
      if (n > 0) try { Gpu = Card(); } catch { Gpu = -1; }
      if (ping && n % 2 == 0) try { using (Ping p = new Ping()) { PingReply r = p.Send("1.1.1.1", 900); Ping = r != null && r.Status == IPStatus.Success ? (int)r.RoundtripTime : -1; } } catch { Ping = -1; }
      for (int i = 0; i < 10 && !done; i++) Thread.Sleep(100);
    }
    try { if (query != IntPtr.Zero) PdhCloseQuery(query); } catch { }
  }
  int Card() {
    if (card == IntPtr.Zero || PdhCollectQueryData(query) != 0) return -1; uint bytes = 0, count; PdhGetFormattedCounterArrayW(card, 0x200, ref bytes, out count, IntPtr.Zero); if (bytes == 0) return -1;
    IntPtr b = Marshal.AllocHGlobal((int)bytes);
    try { if (PdhGetFormattedCounterArrayW(card, 0x200, ref bytes, out count, b) != 0) return -1; double sum = 0; int step = Marshal.SizeOf(typeof(Item)); for (int i = 0; i < count; i++) { Item x = (Item)Marshal.PtrToStructure((IntPtr)(b.ToInt64() + i * step), typeof(Item)); if (x.State <= 1) sum += x.Value; } return (int)Math.Min(100, sum + 0.5); }
    finally { Marshal.FreeHGlobal(b); }
  }
  public void Dispose() { done = true; }
}

public static class Hud {
  public const string Title = "GAME MENU HUD"; public const int Said = 0x8000 + 7;
  public static readonly string Note = Path.Combine(Dot.Dir, "hud.txt"), KeyNote = Path.Combine(Dot.Dir, "keys.txt");
  static int[] Load(string file, int[] v) { try { string[] p = File.ReadAllText(file).Trim().Split(' '); for (int i = 0; i < v.Length && i < p.Length; i++) { int n; if (int.TryParse(p[i], out n)) v[i] = n; } } catch { } return v; }
  static void Save(string file, int[] v) { try { Directory.CreateDirectory(Dot.Dir); File.WriteAllText(file, string.Join(" ", Array.ConvertAll<int, string>(v, delegate(int n) { return n.ToString(); }))); } catch { } }
  // on, which numbers (1 FPS, 2 CPU, 4 GPU, 8 RAM, 16 ping), corner, size, colour
  public static int[] Read() { int[] v = Load(Note, new int[] { 0, 31, 0, 1, 0 }); v[1] &= 31; v[2] = Math.Max(0, Math.Min(3, v[2])); v[3] = Math.Max(0, Math.Min(2, v[3])); v[4] = Math.Max(0, Math.Min(Dot.Colors.Length - 1, v[4])); return v; }
  public static void Write(int[] v) { Save(Note, v); }
  public static int[] ReadKeys() { return Load(KeyNote, new int[] { 0, 0, 0 }); }   // the counter, the aim dot, the menu; 0 = no key
  public static void WriteKeys(int[] v) { Save(KeyNote, v); }
  public static bool Wanted() { return Read()[0] == 1 || Array.Exists(ReadKeys(), delegate(int k) { return k != 0; }); }
  static bool Is(string mutex) { Mutex m; try { if (!Mutex.TryOpenExisting(mutex, out m)) return false; m.Dispose(); return true; } catch (UnauthorizedAccessException) { return true; } catch { return false; } }   // refused = it is there, but belongs to the administrator
  public static bool Running() { return Is("GAME_MENU_hud"); }
  // The small box itself, also shown inside the menu.
  public static Bitmap Draw(int[] v, float u, int[] n) {   // n = fps, cpu, gpu, ram, ping; -1 = not known
    string[] names = { "FPS", "CPU", "GPU", "RAM", "PING" }, ends = { "", "%", "%", "%", " ms" }; List<int> show = new List<int>(); for (int i = 0; i < 5; i++) if ((v[1] >> i & 1) == 1) show.Add(i); if (show.Count == 0) return null;
    float px = (v[3] == 0 ? 14 : v[3] == 1 ? 18 : 24) * u, row = px * 1.45f; int w = (int)(px * 8.4f), h = (int)(row * show.Count + px * 0.8f); Bitmap b = new Bitmap(w, h, PixelFormat.Format32bppPArgb);
    using (Graphics g = Graphics.FromImage(b)) using (Font f = new Font("Segoe UI", px, FontStyle.Bold, GraphicsUnit.Pixel)) using (SolidBrush back = new SolidBrush(Color.FromArgb(165, 8, 12, 22))) using (SolidBrush soft = new SolidBrush(Color.FromArgb(255, 200, 210, 230))) using (SolidBrush ink = new SolidBrush(Dot.Colors[v[4]])) using (GraphicsPath p = new GraphicsPath()) using (StringFormat far = new StringFormat()) {
      g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias; float d = px; p.AddArc(0, 0, d, d, 180, 90); p.AddArc(w - 1 - d, 0, d, d, 270, 90); p.AddArc(w - 1 - d, h - 1 - d, d, d, 0, 90); p.AddArc(0, h - 1 - d, d, d, 90, 90); p.CloseFigure(); g.FillPath(back, p); far.Alignment = StringAlignment.Far;
      for (int k = 0; k < show.Count; k++) { int i = show[k]; float y = px * 0.35f + k * row; g.DrawString(names[i], f, soft, px * 0.4f, y); g.DrawString(n[i] < 0 ? "--" : n[i] + ends[i], f, ink, w - px * 0.4f, y, far); }
    }
    return b;
  }
  public static void Start(string self, string mode) {   // the counter's own small process, so it stays when the menu closes
    try {
      ProcessStartInfo i = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell\\v1.0\\powershell.exe"),
        "-NoProfile -Command \"$t=[IO.File]::ReadAllText($env:GM_SELF,[Text.Encoding]::UTF8); $p=$t.Split([string[]]@(('#=='+'PS==#'),('#=='+'CS==#')),[StringSplitOptions]::None); $GmCode=$p[2]; . ([ScriptBlock]::Create($p[1]))\"");
      i.UseShellExecute = false; i.CreateNoWindow = true; i.EnvironmentVariables["GM_SELF"] = self; i.EnvironmentVariables["GM_MODE"] = mode; Process.Start(i).Dispose();
    } catch { }
  }
  // Counting pictures needs Windows' own event list, and that is only open to an administrator. False = he said no.
  public static bool StartCount(string self) {
    if (Is("Global\\GAME_MENU_fps")) return true;
    try { ProcessStartInfo i = new ProcessStartInfo(self, "fps"); i.UseShellExecute = true; i.Verb = "runas"; i.WindowStyle = ProcessWindowStyle.Hidden; using (Process p = Process.Start(i)) { } return true; } catch { return false; }
  }
  public static void Run(string self) { bool first; using (Mutex one = new Mutex(true, "GAME_MENU_hud", out first)) { if (first) Application.Run(new HudForm(self)); } }
}

public class HudForm : Form {
  [StructLayout(LayoutKind.Sequential)] struct P2 { public int X, Y; public P2(int x, int y) { X = x; Y = y; } }
  [StructLayout(LayoutKind.Sequential, Pack = 1)] struct Mix { public byte Op, Flags, Alpha, Format; }
  [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr h, IntPtr screen, ref P2 at, ref P2 size, IntPtr from, ref P2 src, int key, ref Mix m, int how);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint how);
  [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint key);
  [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr h);
  [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr h, IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
  [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
  [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
  readonly string self; readonly System.Windows.Forms.Timer beat = new System.Windows.Forms.Timer(); Meter meter; int fps = -1, heard; string shown = "", held = "";
  public HudForm(string file) { self = file; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; Text = Hud.Title; Size = new Size(1, 1); beat.Interval = 400; beat.Tick += delegate { Look(); }; beat.Start(); }
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get { CreateParams c = base.CreateParams; c.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x08000000 | 8; return c; } }
  protected override void OnShown(EventArgs e) { base.OnShown(e); Look(); }
  protected override void OnFormClosed(FormClosedEventArgs e) { if (meter != null) meter.Dispose(); for (int i = 0; i < 3; i++) UnregisterHotKey(Handle, i + 1); base.OnFormClosed(e); }
  void Look() {
    if (!Hud.Wanted()) { Close(); return; } int[] v = Hud.Read(), k = Hud.ReadKeys(); string keys = k[0] + " " + k[1] + " " + k[2];
    if (keys != held) { held = keys; for (int i = 0; i < 3; i++) { UnregisterHotKey(Handle, i + 1); if (k[i] != 0) RegisterHotKey(Handle, i + 1, (uint)(((k[i] & (int)Keys.Alt) != 0 ? 1 : 0) | ((k[i] & (int)Keys.Control) != 0 ? 2 : 0) | ((k[i] & (int)Keys.Shift) != 0 ? 4 : 0) | 0x4000), (uint)(k[i] & 0xFFFF)); } }
    if (v[0] == 0) { if (meter != null) { meter.Dispose(); meter = null; } if (shown != "") { shown = ""; Put(new Bitmap(1, 1, PixelFormat.Format32bppPArgb), 0, 0); } return; }
    if (meter == null) meter = new Meter(true); if (++heard > 8) fps = -1;
    int[] n = { fps, meter.Cpu, meter.Gpu, meter.Ram, meter.Ping }; Rectangle s = Screen.PrimaryScreen.Bounds; string now = string.Join(" ", Array.ConvertAll<int, string>(v, Convert.ToString)) + "|" + string.Join(" ", Array.ConvertAll<int, string>(n, Convert.ToString)) + s; if (now == shown) return; shown = now;
    Bitmap b = Hud.Draw(v, Math.Max(1f, s.Height / 1080f), n) ?? new Bitmap(1, 1, PixelFormat.Format32bppPArgb); int gap = 14; Put(b, v[2] % 2 == 0 ? s.X + gap : s.Right - b.Width - gap, v[2] < 2 ? s.Y + gap : s.Bottom - b.Height - gap); SetWindowPos(Handle, (IntPtr)(-1), 0, 0, 0, 0, 0x13);
  }
  void Put(Bitmap b, int x, int y) {
    using (b) {
      IntPtr screen = GetDC(IntPtr.Zero), dc = CreateCompatibleDC(screen), h = b.GetHbitmap(Color.FromArgb(0)), old = SelectObject(dc, h);
      P2 at = new P2(x, y), size = new P2(b.Width, b.Height), zero = new P2(0, 0); Mix m = new Mix(); m.Alpha = 255; m.Format = 1; UpdateLayeredWindow(Handle, screen, ref at, ref size, dc, ref zero, 0, ref m, 2);
      SelectObject(dc, old); DeleteObject(h); DeleteDC(dc); ReleaseDC(IntPtr.Zero, screen);
    }
  }
  protected override void WndProc(ref Message m) {
    if (m.Msg == Hud.Said) { fps = (int)m.LParam.ToInt64(); heard = 0; return; }
    if (m.Msg == 0x312) {
      int id = (int)m.WParam.ToInt64();
      if (id == 1) { int[] v = Hud.Read(); v[0] = 1 - v[0]; Hud.Write(v); Look(); }
      if (id == 2) { int[] v = Dot.Read(); v[3] = Dot.Running() ? 0 : 1; Dot.Write(v); if (v[3] == 1) Hud.Start(self, "aim"); }
      if (id == 3) try { ProcessStartInfo i = new ProcessStartInfo(self); i.UseShellExecute = true; i.WindowStyle = ProcessWindowStyle.Minimized; using (Process.Start(i)) { } } catch { }
      return;
    }
    base.WndProc(ref m);
  }
}

// Counts how many pictures each program hands to Windows, from Windows' own event list. Runs as administrator, only while the counter is on.
public static class Count {
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern uint StartTraceW(out ulong handle, string name, IntPtr about);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern uint ControlTraceW(ulong handle, string name, IntPtr about, uint what);
  [DllImport("advapi32.dll")] static extern uint EnableTraceEx2(ulong handle, ref Guid who, uint on, byte level, ulong any, ulong all, uint wait, IntPtr more);
  [DllImport("advapi32.dll")] static extern ulong OpenTraceW(IntPtr file);
  [DllImport("advapi32.dll")] static extern uint ProcessTrace(ref ulong handle, uint n, IntPtr from, IntPtr to);
  [DllImport("advapi32.dll")] static extern uint CloseTrace(ulong handle);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowW(string cls, string title);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
  delegate void Heard(IntPtr record);
  const string Name = "GAME_MENU_FPS"; static readonly Guid Dxgi = new Guid("CA11C036-0102-4A2D-A6AD-F03CFED5D3C9"), D3d9 = new Guid("783ACA0A-790E-4D7F-8451-AA850511C6B9");
  static readonly Dictionary<uint, List<long>> seen = new Dictionary<uint, List<long>>(); static Heard keep; static long newest;
  static IntPtr About() { IntPtr p = Marshal.AllocHGlobal(1024); for (int i = 0; i < 1024; i += 8) Marshal.WriteInt64(p, i, 0); Marshal.WriteInt32(p, 0, 1024); Marshal.WriteInt32(p, 40, 2); Marshal.WriteInt32(p, 44, 0x20000); Marshal.WriteInt32(p, 48, 64); Marshal.WriteInt32(p, 52, 8); Marshal.WriteInt32(p, 56, 32); Marshal.WriteInt32(p, 64, 0x100); Marshal.WriteInt32(p, 68, 1); Marshal.WriteInt32(p, 112, 512); Marshal.WriteInt32(p, 116, 120); return p; }
  static void Got(IntPtr r) {
    byte[] g = new byte[16]; Marshal.Copy((IntPtr)(r.ToInt64() + 24), g, 0, 16); Guid who = new Guid(g); int id = (ushort)Marshal.ReadInt16(r, 40); if (!(who == Dxgi && (id == 42 || id == 55) || who == D3d9 && id == 1)) return;
    uint pid = (uint)Marshal.ReadInt32(r, 12); long at = Marshal.ReadInt64(r, 16); Add(pid, at);
  }
  public static void Add(uint pid, long at) { lock (seen) { List<long> q; if (!seen.TryGetValue(pid, out q)) seen[pid] = q = new List<long>(); q.Add(at); if (at > newest) newest = at; } }
  // Pictures a second over the last second that came in; now and the times are in ten-millionths of a second.
  public static int Rate(uint pid, long now) {
    lock (seen) {
      List<long> q; if (!seen.TryGetValue(pid, out q) || q.Count == 0) return -1; long last = 0; foreach (long t in q) last = Math.Max(last, t); if (now - last > 30000000) { seen.Remove(pid); return -1; }
      q.RemoveAll(delegate(long t) { return t < last - 10000000; }); if (q.Count < 2) return -1; double span = last - q[0]; return span <= 0 ? -1 : (int)Math.Round((q.Count - 1) * 10000000.0 / span);
    }
  }
  public static void Run() {
    bool first; using (Mutex one = new Mutex(true, "Global\\GAME_MENU_fps", out first)) {
      if (!first || IntPtr.Size != 8) return; IntPtr about = About(); ControlTraceW(0, Name, about, 1); Marshal.FreeHGlobal(about); about = About(); ulong session; if (StartTraceW(out session, Name, about) != 0) return;
      ulong open = ulong.MaxValue;
      try {
        Guid a = Dxgi, b = D3d9; EnableTraceEx2(session, ref a, 1, 4, 0, 0, 0, IntPtr.Zero); EnableTraceEx2(session, ref b, 1, 4, 0, 0, 0, IntPtr.Zero);
        IntPtr file = Marshal.AllocHGlobal(448), name = Marshal.StringToHGlobalUni(Name); for (int i = 0; i < 448; i += 8) Marshal.WriteInt64(file, i, 0); keep = Got; Marshal.WriteIntPtr(file, 8, name); Marshal.WriteInt32(file, 28, 0x10000100); Marshal.WriteIntPtr(file, 424, Marshal.GetFunctionPointerForDelegate(keep));
        open = OpenTraceW(file); if (open == ulong.MaxValue) return; ulong h = open; Thread t = new Thread(delegate() { ProcessTrace(ref h, 1, IntPtr.Zero, IntPtr.Zero); }); t.IsBackground = true; t.Start();
        for (int gone = 0; gone < 1200; ) { Thread.Sleep(500); IntPtr w = FindWindowW(null, Hud.Title); if (w == IntPtr.Zero) { gone += 60; continue; } if (Hud.Read()[0] == 0) { gone++; continue; } gone = 0; uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid); PostMessage(w, Hud.Said, (IntPtr)pid, (IntPtr)Rate(pid, DateTime.UtcNow.ToFileTimeUtc())); }
      } finally { ControlTraceW(session, null, about, 1); if (open != ulong.MaxValue) CloseTrace(open); }
    }
  }
}
}
