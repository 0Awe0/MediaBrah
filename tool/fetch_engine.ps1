# Fetches the Windows download engine (yt-dlp + FFmpeg + QuickJS) into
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

$ytDlpUrl = 'https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.06/yt-dlp.exe'
$ffmpegUrl = 'https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip'
$qjsUrl = 'https://github.com/quickjs-ng/quickjs/releases/download/v0.18.0/qjs-windows-x86_64.exe'
$ffmpegZipHash = 'b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd'
$binaryHashes = @{
  'yt-dlp.exe' = 'ac8abef21e2c2a6a341cff7969b05497aad40390b22beb5ab1bd1cdcf8792df5'
  'ffmpeg.exe' = 'ed8f66cb877087a96f5bbb40a2944f0e764f2ad8870d5cb647360d912e62bc07'
  'ffprobe.exe' = 'df0199f606faa88e9ad192732a7c3987acfb647663534c297772e17730611a08'
  'qjs.exe' = 'ff03398d74ea6e6bd3a8e58058f7003225abcac229d7d57775b7aaae812a49c7'
}

$ytDlp = Join-Path $engineDir 'yt-dlp.exe'
$ffmpeg = Join-Path $engineDir 'ffmpeg.exe'
$ffprobe = Join-Path $engineDir 'ffprobe.exe'
$qjs = Join-Path $engineDir 'qjs.exe'

function Test-Hash([string]$Path, [string]$Expected) {
  (Test-Path -LiteralPath $Path -PathType Leaf) -and
    ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Expected)
}

function Get-VerifiedDownload([string]$Uri, [string]$OutFile, [string]$Expected) {
  Write-Host "  downloading $Uri"
  # curl.exe ships with Windows 10+ and is much faster than Invoke-WebRequest,
  # which can also hang while connecting. Fall back for older systems.
  $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
  if ($curl) {
    & $curl.Source -fsSL --retry 3 --retry-delay 2 --connect-timeout 30 `
      -o $OutFile $Uri
    if ($LASTEXITCODE -ne 0) {
      throw "Download failed for $Uri (curl exit code $LASTEXITCODE)."
    }
  } else {
    Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing -TimeoutSec 300
  }
  if (!(Test-Hash $OutFile $Expected)) {
    throw "SHA-256 mismatch for $Uri. The download was rejected."
  }
}

$stage = Join-Path $engineDir ('.engine-download-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage | Out-Null
$verified = @{}
try {
  if ($Force -or !(Test-Hash $ytDlp $binaryHashes['yt-dlp.exe'])) {
    $source = Join-Path $stage 'yt-dlp.exe'
    Get-VerifiedDownload $ytDlpUrl $source $binaryHashes['yt-dlp.exe']
    $verified['yt-dlp.exe'] = $source
  }

  if ($Force -or !(Test-Hash $qjs $binaryHashes['qjs.exe'])) {
    $source = Join-Path $stage 'qjs.exe'
    Get-VerifiedDownload $qjsUrl $source $binaryHashes['qjs.exe']
    $verified['qjs.exe'] = $source
  }

  if ($Force -or !(Test-Hash $ffmpeg $binaryHashes['ffmpeg.exe']) -or
      !(Test-Hash $ffprobe $binaryHashes['ffprobe.exe'])) {
    $zip = Join-Path $stage 'ffmpeg.zip'
    $extract = Join-Path $stage 'ffmpeg'
    Get-VerifiedDownload $ffmpegUrl $zip $ffmpegZipHash
    Expand-Archive -LiteralPath $zip -DestinationPath $extract

    foreach ($binary in @('ffmpeg.exe', 'ffprobe.exe')) {
      $source = Join-Path $extract "ffmpeg-9.1-essentials_build\bin\$binary"
      if (!(Test-Hash $source $binaryHashes[$binary])) {
        throw "Missing or invalid $binary in the FFmpeg archive."
      }
      $verified[$binary] = $source
    }
  }

  foreach ($binary in $verified.Keys) {
    Move-Item -LiteralPath $verified[$binary] -Destination (Join-Path $engineDir $binary) -Force
  }
} finally {
  Remove-Item -LiteralPath $stage -Recurse -Force
}

# Version stamps are handy for the settings screen and for bug reports.
$ytDlpVersion = & $ytDlp --version
if ($LASTEXITCODE -ne 0) { throw 'The verified yt-dlp could not start.' }
$ffmpegVersion = & $ffmpeg -version | Select-Object -First 1
if ($LASTEXITCODE -ne 0) { throw 'The verified FFmpeg could not start.' }
$qjsVersion = & $qjs --version
if ($LASTEXITCODE -ne 0) { throw 'The verified QuickJS runtime could not start.' }
$ytDlpVersion | Set-Content -Path (Join-Path $engineDir 'yt-dlp.version')
$ffmpegVersion | Set-Content -Path (Join-Path $engineDir 'ffmpeg.version')
$qjsVersion | Set-Content -Path (Join-Path $engineDir 'qjs.version')

Write-Host ''
Write-Host "Engine ready in $engineDir"
Get-ChildItem $engineDir | Select-Object Name, @{
  Name = 'SizeMB'
  Expression = { [math]::Round($_.Length / 1MB, 1) }
} | Format-Table -AutoSize
