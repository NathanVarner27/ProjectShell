function Get-DBPHash([string]$path) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $inputStream = [IO.File]::OpenRead($path)
        try { return [BitConverter]::ToString($algorithm.ComputeHash($inputStream)).Replace('-','').ToLowerInvariant() }
        finally { $inputStream.Dispose() }
    } finally { $algorithm.Dispose() }
}
$ErrorActionPreference = 'Stop'
$launcher = Join-Path $env:ChocolateyInstall 'bin\projectshell.cmd'
if (Test-Path -LiteralPath $launcher) {
    $item = Get-Item -LiteralPath $launcher -Force -ErrorAction Stop
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked or non-file launcher; refusing removal.' }
    if ((Get-DBPHash $launcher) -ne '6ee50fa96f72c8be26ecae082d6ce67f9df8f61d756f6ee5acab4400911fd787') { throw 'Launcher ownership mismatch; refusing removal.' }
    Remove-Item -LiteralPath $launcher -Force
}
