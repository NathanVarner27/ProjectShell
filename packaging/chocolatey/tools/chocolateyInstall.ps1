function Get-DBPHash([string]$path) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $inputStream = [IO.File]::OpenRead($path)
        try { return [BitConverter]::ToString($algorithm.ComputeHash($inputStream)).Replace('-','').ToLowerInvariant() }
        finally { $inputStream.Dispose() }
    } finally { $algorithm.Dispose() }
}
$ErrorActionPreference = 'Stop'

$tools = Split-Path -Parent $MyInvocation.MyCommand.Definition

if (-not [Environment]::Is64BitOperatingSystem) {
    throw 'ProjectShell requires 64-bit Windows.'
}

$bin = Join-Path $env:ChocolateyInstall 'bin'
$launcher = Join-Path $bin 'projectshell.cmd'
$launcherHash = '6ee50fa96f72c8be26ecae082d6ce67f9df8f61d756f6ee5acab4400911fd787'
function Assert-ProjectShellLauncher([string]$bin, [string]$launcher, [string]$expected) {
    $dir = Get-Item -LiteralPath $bin -Force -ErrorAction Stop
    if (!$dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Chocolatey bin is not an ordinary directory.' }
    $existing = @(Get-ChildItem -LiteralPath $bin -Filter 'projectshell*' -Force)
    if ($existing.Count -eq 0) { return $false }
    if ($existing.Count -ne 1 -or $existing[0].FullName -ine $launcher -or $existing[0].PSIsContainer -or
        ($existing[0].Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        (Get-DBPHash $launcher) -ne $expected) { throw 'ProjectShell launcher conflict; refusing to overwrite.' }
    return $true
}
$hadLauncher = Assert-ProjectShellLauncher $bin $launcher $launcherHash

Install-ChocolateyZipPackage `
    -PackageName 'projectshell.portable' `
    -Url 'https://github.com/NathanVarner27/ProjectShell/releases/download/v1.3.0/ProjectShell-v1.3.0-Windows-x64.zip' `
    -Checksum 'C673879675784D0B8080FCE537FC2C051D74BA43AE817F4F00E6E43812CB8214' `
    -ChecksumType 'sha256' `
    -UnzipLocation $tools

# Suppress automatic installer EXE shims.
Get-ChildItem -LiteralPath $tools -Filter '*.exe' -File -Recurse |
    ForEach-Object {
        New-Item -ItemType File -Path ($_.FullName + '.ignore') -Force |
            Out-Null
    }
$entry = Join-Path $tools 'ProjectShell.ps1'
if (!(Test-Path -LiteralPath $entry -PathType Leaf)) { throw 'ProjectShell entry point missing.' }
$bytes = [Convert]::FromBase64String('QGVjaG8gb2ZmDQoiJVN5c3RlbVJvb3QlXFN5c3RlbTMyXFdpbmRvd3NQb3dlclNoZWxsXHYxLjBccG93ZXJzaGVsbC5leGUiIC1Ob0xvZ28gLU5vUHJvZmlsZSAtRXhlY3V0aW9uUG9saWN5IEJ5cGFzcyAtRmlsZSAiJX5kcDAuLlxsaWJccHJvamVjdHNoZWxsLnBvcnRhYmxlXHRvb2xzXFByb2plY3RTaGVsbC5wczEiDQpleGl0IC9iICVlcnJvcmxldmVsJQ0K')
$algorithm = [Security.Cryptography.SHA256]::Create()
try { $digest = [BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() } finally { $algorithm.Dispose() }
if ($digest -ne '6ee50fa96f72c8be26ecae082d6ce67f9df8f61d756f6ee5acab4400911fd787') { throw 'Embedded launcher hash mismatch.' }
$stillHasLauncher = Assert-ProjectShellLauncher $bin $launcher $launcherHash
if ($stillHasLauncher -ne $hadLauncher) { throw 'Launcher changed during installation; no launcher write.' }
if (!$stillHasLauncher) {
    $stream = [IO.File]::Open($launcher,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
}
if (!(Assert-ProjectShellLauncher $bin $launcher $launcherHash)) { throw 'Launcher missing after installation.' }
