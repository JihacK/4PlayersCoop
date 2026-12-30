param(
    [string]$GameDir,
    [switch]$Check,
    [switch]$NoSkipIntro
)
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$coopExe = Join-Path $root 'vodka-coop.exe'
$runtime = Join-Path $root 'runtime'
$shvi = Join-Path $runtime 'shvi'
$required = @(
    $coopExe,
    (Join-Path $shvi 'shvi_core.dll'),
    (Join-Path $shvi 'plugins\story_probe.asi'),
    (Join-Path $shvi 'natives\1794606036.json')
)
foreach ($file in $required) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "Missing $file. Extract the complete release package."
    }
}

$appData = if ($env:APPDATA) { Join-Path $env:APPDATA 'app.skuza.vodka' } else { $null }
$configPath = $null
$config = $null
$candidates = @((Join-Path $root 'launcher-config.json'))
if ($appData) { $candidates += (Join-Path $appData 'launcher-config.json') }
foreach ($candidate in $candidates) {
    if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and (Get-Item -LiteralPath $candidate).Length -gt 0) {
        $configPath = $candidate
        $config = Get-Content -Raw -Encoding UTF8 -LiteralPath $candidate | ConvertFrom-Json
        break
    }
}

if (-not $GameDir -and $config -and $config.paths -and $config.paths.gameDir) {
    $GameDir = [string]$config.paths.gameDir
}
if (-not $GameDir) {
    $gameFile = Join-Path $root 'game-dir.txt'
    if (Test-Path -LiteralPath $gameFile -PathType Leaf) {
        $GameDir = (Get-Content -Encoding UTF8 -LiteralPath $gameFile -TotalCount 1).Trim()
    }
}
if (-not $GameDir) {
    throw 'Pass the game folder as an argument, create game-dir.txt, or configure the game folder in VODKA Continued.'
}
if (Test-Path -LiteralPath $GameDir -PathType Leaf) {
    $GameDir = Split-Path -Parent $GameDir
}
$title = Join-Path $GameDir 'game_scarlett_master.exe'
if (-not (Test-Path -LiteralPath $title -PathType Leaf)) {
    throw "Game executable not found at $title. Pass the folder that contains game_scarlett_master.exe."
}
$pe = [IO.BinaryReader]::new([IO.File]::OpenRead($title))
try {
    $pe.BaseStream.Position = 60
    $pe.BaseStream.Position = $pe.ReadUInt32() + 8
    if ($pe.ReadUInt32() -ne 1794606036) {
        throw 'Unsupported game executable timestamp. Expected GTA VI Xbox Series build 1.0.2.1 (1794606036).'
    }
} finally {
    $pe.Dispose()
}

$dataDir = if ($env:LARP_DATA_DIR) { $env:LARP_DATA_DIR }
    elseif ($config -and $config.paths -and $config.paths.dataDir) { [string]$config.paths.dataDir }
    elseif ($appData) { Join-Path $appData 'data' }
    elseif (Test-Path -LiteralPath (Join-Path $root 'data') -PathType Container) { Join-Path $root 'data' }
    else { Join-Path $root 'data' }
$cacheDir = if ($env:LARP_CACHE_DIR) { $env:LARP_CACHE_DIR }
    elseif ($config -and $config.paths -and $config.paths.cacheDir) { [string]$config.paths.cacheDir }
    elseif ($appData) { Join-Path $appData 'cache' }
    elseif (Test-Path -LiteralPath (Join-Path $root 'cache') -PathType Container) { Join-Path $root 'cache' }
    else { Join-Path $root 'cache' }
$bindingsPath = if ($config -and $config.paths -and $config.paths.bindings) { [string]$config.paths.bindings }
    else { Join-Path $root 'bindings.ini' }
$shaderReplaceDir = if ($config -and $config.paths -and $config.paths.shaderReplace) { [string]$config.paths.shaderReplace }
    else { Join-Path $root 'shader-replace' }

Get-ChildItem Env: | Where-Object Name -Match '^(LARP_|VICTORY_SCRIPTHOOK)' |
    ForEach-Object { Remove-Item "Env:$($_.Name)" }

$env:LARP_GAME_DIR = $GameDir
$env:LARP_DATA_DIR = $dataDir
$env:LARP_CACHE_DIR = $cacheDir
if (Test-Path -LiteralPath $bindingsPath -PathType Leaf) { $env:LARP_MNK_BINDINGS = $bindingsPath }
if (Test-Path -LiteralPath $shaderReplaceDir -PathType Container) { $env:LARP_SHADER_REPLACE = $shaderReplaceDir }
foreach ($pair in @{
    LARP_DLSS_PATH = 'dlss'
    LARP_FSR_PATH = 'fsr'
    LARP_XESS_PATH = 'xess'
    LARP_STREAMLINE_DIR = 'streamline'
}.GetEnumerator()) {
    $dir = Join-Path $root $pair.Value
    if (Test-Path -LiteralPath $dir -PathType Container) { Set-Item "Env:$($pair.Key)" $dir }
}

$console = if ($config -and $config.launch -and $config.launch.console) { [string]$config.launch.console } else { 'series-s' }
$skipIntro = if ($NoSkipIntro) { $false }
    elseif ($config -and $config.launch -and $null -ne $config.launch.skipIntro) { [bool]$config.launch.skipIntro }
    else { $true }

$env:LARP_NO_MODS = '1'
$env:LARP_DUALSENSE = 'auto'
$env:LARP_DS_TRIGGERS = '0'
$env:LARP_DS_HAPTICS = '0'
$env:LARP_LOG = 'info'
$env:NO_COLOR = '1'
$env:VICTORY_SCRIPTHOOK = '1'
$env:VICTORY_SCRIPTHOOK_DIR = $runtime

if ($Check) {
    $report = & $coopExe config
    $report
    if ($LASTEXITCODE -or ($report -match 'POLICY VIOLATION')) { throw 'Host configuration check failed.' }
    Write-Host "Config: $(if ($configPath) { $configPath } else { 'defaults / game-dir.txt' })"
    Write-Host "Game:   $title"
    Write-Host "Data:   $dataDir"
    Write-Host "Cache:  $cacheDir"
    Write-Host "SHVI:   $runtime"
    exit 0
}

$running = Get-Process -Name vodka,vodka-coop,vodka-launcher,vodka-continued,vodka-continued-launcher -ErrorAction SilentlyContinue
if ($running) {
    throw 'Close VODKA Continued and its launcher before starting 4PlayersCoop.'
}

Remove-Item -LiteralPath (Join-Path $shvi 'probe_status.txt') -ErrorAction SilentlyContinue
$logs = Join-Path $runtime 'logs'
New-Item -ItemType Directory -Force $dataDir, $cacheDir, $logs | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$log = Join-Path $logs "play-coop-$stamp"

$arguments = @('run', ('"' + $title + '"'), '--execute', '--console', $console)
if ($config -and $config.launch -and $config.launch.streamBudget) {
    $arguments += @('--stream-budget', [string]$config.launch.streamBudget)
}
$arguments += '--'
if ($skipIntro) { $arguments += '-skipToIIS' }

Write-Host '4PlayersCoop v2.2.0 fork for VODKA Continued 1.1.4 (jihack fork)'
Write-Host 'Status: Not tested on Windows. Report issues on the fork repository.'
Write-Host 'Open the Co-op Menu in-game with F8 or LB/L1 + D-pad Left.'
Write-Host "Game:   $title"
Write-Host "Data:   $dataDir"
Write-Host "Logs:   $log.out.log / $log.err.log"

$shviLog = Join-Path $shvi 'shvi.log'
$started = Get-Date
$p = Start-Process -FilePath $coopExe -WorkingDirectory $root -ArgumentList $arguments `
    -Wait -PassThru -NoNewWindow `
    -RedirectStandardOutput "$log.out.log" -RedirectStandardError "$log.err.log"
if ((Test-Path -LiteralPath $shviLog -PathType Leaf) -and (Get-Item -LiteralPath $shviLog).LastWriteTime -ge $started) {
    Copy-Item -LiteralPath $shviLog -Destination "$log.shvi.log"
}
Write-Host "Exited with code $($p.ExitCode)"
exit $p.ExitCode
