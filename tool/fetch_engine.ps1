# Fetches the Windows download engine (yt-dlp + FFmpeg) into
# windows/runner/resources/engine/. The binaries are gitignored and copied next
# to mediabrah.exe by the CMake install step.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tool/fetch_engine.ps1
#   powershell -ExecutionPolicy Bypass -File tool/fetch_engine.ps1 -Force
[CmdletBinding()]
param(
  [switch]$Force,
  [string]$EngineDir
)

if (-not $EngineDir) {
  $EngineDir = Join-Path $PSScriptRoot '..\windows\runner\resources\engine'
}

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$engineDir = [System.IO.Path]::GetFullPath($EngineDir)
New-Item -ItemType Directory -Force -Path $engineDir | Out-Null

$ytDlpUrl = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe'
$ffmpegUrl = 'https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip'

$ytDlp = Join-Path $engineDir 'yt-dlp.exe'
$ffmpeg = Join-Path $engineDir 'ffmpeg.exe'
$ffprobe = Join-Path $engineDir 'ffprobe.exe'

function Invoke-Download([string]$Uri, [string]$OutFile) {
  Write-Host "  downloading $Uri"
  Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
}

if ($Force -or -not (Test-Path $ytDlp)) {
  Write-Host 'Fetching yt-dlp...'
  Invoke-Download $ytDlpUrl $ytDlp
} else {
  Write-Host 'yt-dlp already present (use -Force to refresh).'
}

if ($Force -or -not (Test-Path $ffmpeg) -or -not (Test-Path $ffprobe)) {
  Write-Host 'Fetching FFmpeg...'
  $zip = Join-Path $env:TEMP 'mediabrah-ffmpeg-essentials.zip'
  $extract = Join-Path $env:TEMP 'mediabrah-ffmpeg-extract'

  if (Test-Path $extract) { Remove-Item -Recurse -Force $extract }
  Invoke-Download $ffmpegUrl $zip
  Expand-Archive -Path $zip -DestinationPath $extract -Force

  $ffmpegSource = Get-ChildItem $extract -Recurse -Filter 'ffmpeg.exe' |
    Select-Object -First 1
  $ffprobeSource = Get-ChildItem $extract -Recurse -Filter 'ffprobe.exe' |
    Select-Object -First 1
  if (-not $ffmpegSource -or -not $ffprobeSource) {
    throw 'FFmpeg archive did not contain ffmpeg.exe and ffprobe.exe.'
  }

  Copy-Item $ffmpegSource.FullName $ffmpeg -Force
  Copy-Item $ffprobeSource.FullName $ffprobe -Force

  Remove-Item $zip -Force
  Remove-Item $extract -Recurse -Force
} else {
  Write-Host 'FFmpeg already present (use -Force to refresh).'
}

# Version stamps are handy for the settings screen and for bug reports.
& $ytDlp --version | Set-Content -Path (Join-Path $engineDir 'yt-dlp.version')
& $ffmpeg -version |
  Select-Object -First 1 |
  Set-Content -Path (Join-Path $engineDir 'ffmpeg.version')

Write-Host ''
Write-Host "Engine ready in $engineDir"
Get-ChildItem $engineDir | Select-Object Name, @{
  Name = 'SizeMB'
  Expression = { [math]::Round($_.Length / 1MB, 1) }
} | Format-Table -AutoSize
