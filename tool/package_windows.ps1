# Builds the Windows x64 Release ZIP and, optionally, an Inno Setup installer.
[CmdletBinding()]
param(
    [string]$InstallerCompiler,
    [switch]$ExternalEngines
)

$ErrorActionPreference = 'Stop'
$compiler = if ($InstallerCompiler) {
    (Get-Item -LiteralPath $InstallerCompiler).FullName
}
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$stage = $null
Push-Location $root
try {
    $versionLine = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(\S+)'
    if (-not $versionLine) { throw 'Missing pubspec version.' }
    $version = $versionLine.Matches[0].Groups[1].Value
    $revision = (& git rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Cannot determine Git revision.' }
    $dirty = [bool](& git status --porcelain)
    $stamp = [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')
    $flavor = if ($ExternalEngines) { '-external-engines' } else { '' }
    $name = "MediaBrah-$version-windows-x64$flavor-$stamp"
    $dist = Join-Path $root 'dist'
    $archive = Join-Path $dist "$name.zip"
    if (Test-Path $archive) { throw "Package already exists: $archive" }
    $installerName = "$name-setup"
    $installer = Join-Path $dist "$installerName.exe"
    if ($compiler -and (Test-Path $installer)) { throw "Package already exists: $installer" }

    & flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Windows Release build failed.' }
    $release = Join-Path $root 'build\windows\x64\runner\Release'
    $engineFiles = @('yt-dlp.exe', 'ffmpeg.exe', 'ffprobe.exe', 'qjs.exe')
    $required = @(
        'mediabrah.exe', 'flutter_windows.dll',
        'data\app.so', 'data\icudtl.dat'
    )
    if (-not $ExternalEngines) {
        $required += @($engineFiles | ForEach-Object { "engine\$_" })
    }
    foreach ($relative in $required) {
        $file = Join-Path $release $relative
        if (-not (Test-Path $file -PathType Leaf) -or
            (Get-Item $file).Length -eq 0) {
            throw "Missing Release runtime file: $relative. Fetch engines with tool/fetch_engine.ps1."
        }
    }
    if (-not (Test-Path (Join-Path $release 'data\flutter_assets') -PathType Container)) {
        throw 'Missing Flutter assets.'
    }

    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    $stage = Join-Path $dist ('.staging-' + [Guid]::NewGuid().ToString('N'))
    $bundle = Join-Path $stage $name
    New-Item -ItemType Directory -Path $bundle | Out-Null
    # Only runtime files from Release output; never copy the repository or
    # runtime user-data directories into the package.
    Copy-Item (Join-Path $release 'mediabrah.exe') $bundle
    Get-ChildItem $release -Filter '*.dll' -File | Copy-Item -Destination $bundle
    Copy-Item (Join-Path $release 'data') $bundle -Recurse
    if ($ExternalEngines) {
        Copy-Item 'tool\fetch_engine.ps1' $bundle
    } else {
        $engine = Join-Path $bundle 'engine'
        New-Item -ItemType Directory -Path $engine | Out-Null
        foreach ($binary in $engineFiles) {
            Copy-Item (Join-Path $release "engine\$binary") $engine
        }
    }
    Copy-Item 'docs\portable-windows.md' (Join-Path $bundle 'README.md')
    Copy-Item 'docs\known-limitations.md' $bundle
    Copy-Item 'docs\licenses' $bundle -Recurse

    $files = @(Get-ChildItem $bundle -Recurse -File | Sort-Object FullName | ForEach-Object {
        [ordered]@{
            path = $_.FullName.Substring($bundle.Length + 1).Replace('\', '/')
            bytes = $_.Length
            sha256 = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    })
    [ordered]@{
        application = 'MediaBrah'
        version = $version
        platform = 'windows-x64'
        configuration = 'Release'
        enginesBundled = -not $ExternalEngines
        gitRevision = $revision
        workingTreeDirty = $dirty
        builtAtUtc = [DateTime]::UtcNow.ToString('o')
        files = $files
    } | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $bundle 'manifest.json') -Encoding UTF8

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $temporaryZip = Join-Path $stage "$name.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory(
        $bundle, $temporaryZip, [IO.Compression.CompressionLevel]::Optimal, $true
    )
    if ($compiler) {
        & $compiler "/O$stage" "/F$installerName" "/DAppVersion=$version" "/DBundleDir=$bundle" 'tool\windows_installer.iss'
        if ($LASTEXITCODE -ne 0) { throw 'Windows installer compilation failed.' }
        Move-Item (Join-Path $stage "$installerName.exe") $installer
        $installerHash = (Get-FileHash $installer -Algorithm SHA256).Hash.ToLowerInvariant()
        "$installerHash  $installerName.exe" | Set-Content "$installer.sha256" -Encoding ASCII
        Write-Output "Installer: $installer"
        Write-Output "Installer SHA256: $installerHash"
    }
    Move-Item $temporaryZip $archive
    $hash = (Get-FileHash $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $name.zip" | Set-Content "$archive.sha256" -Encoding ASCII
    Write-Output "Package: $archive"
    Write-Output "SHA256: $hash"
} finally {
    if ($stage -and (Test-Path $stage)) {
        Remove-Item $stage -Recurse -Force
    }
    Pop-Location
}
