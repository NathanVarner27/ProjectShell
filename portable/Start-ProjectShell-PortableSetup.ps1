[CmdletBinding()]
param([switch]$SelfTest)
$ErrorActionPreference='Stop'
function Resolve-A42Path([string]$Path,[switch]$Existing){
    if($Path -notmatch '^[D-Zd-z]:\\.+' -or $Path.Substring(2).Contains(':') -or $Path -match '(?i)(^|\\)(AppData|Windows|Program Files(?: \(x86\))?|\.git|node_modules|\.venv|System Volume Information|\$RECYCLE\.BIN)(\\|$)'){throw 'Select a dedicated absolute non-C folder outside system/cache locations.'}
    $full=[IO.Path]::GetFullPath($Path).TrimEnd('\')
    if($full -notmatch '^[D-Zd-z]:\\.+' -or $full -match '(?i)(^|\\)(AppData|Windows|Program Files(?: \(x86\))?|\.git|node_modules|\.venv|System Volume Information|\$RECYCLE\.BIN)(\\|$)'){throw 'Invalid canonical folder.'}
    if($Existing -and -not(Test-Path -LiteralPath $full -PathType Container)){throw 'Selected folder does not exist.'}
    $cursor=$full
    while($cursor){
        if(Test-Path -LiteralPath $cursor){
            $item=Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
            if(-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Linked or non-directory path refused.'}
        }
        $parent=[IO.Path]::GetDirectoryName($cursor)
        if(-not $parent -or $parent -eq $cursor){break}
        $cursor=$parent
    }
    return $full
}
function Assert-A42Storage([string[]]$Paths){
    foreach($letter in @($Paths|ForEach-Object {[IO.Path]::GetPathRoot($_).Substring(0,1)}|Sort-Object -Unique)){
        $p=@(Get-Partition -DriveLetter $letter -ErrorAction Stop)
        if($p.Count -ne 1 -or $null -eq $p[0].DiskNumber){throw 'Physical disk mapping unavailable.'}
        $d=@(Get-Disk -Number $p[0].DiskNumber -ErrorAction Stop)
        if($d.Count -ne 1 -or $d[0].HealthStatus -ne 'Healthy' -or $d[0].OperationalStatus -notcontains 'Online'){throw 'Selected disk not healthy/online.'}
        $volume=Get-Volume -DriveLetter $letter -ErrorAction Stop
        if($volume.SizeRemaining -lt 100MB){throw 'Less than 100 MiB free: setup deferred.'}
    }
    foreach($filter in @(
      @{LogName='System';ProviderName='disk';Id=7,11,51,153,157;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='Microsoft-Windows-Ntfs';Id=55,140;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='UASPStor';Id=129;StartTime=(Get-Date).AddMinutes(-30)}
    )){
        try{$events=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 1 -ErrorAction Stop)}
        catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){throw};$events=@()}
        if($events.Count){throw 'Recent storage errors; no managed setup.'}
    }
}
function Get-A42Hash([string]$Path){
    $f=[IO.File]::OpenRead($Path);$h=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($h.ComputeHash($f)).Replace('-','')}
    finally{$h.Dispose();$f.Dispose()}
}
function Write-A42NewJson([string]$Path,$Value){
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes(($Value|ConvertTo-Json -Depth 12))
    $f=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$f.Write($bytes,0,$bytes.Length);$f.Flush($true)}finally{$f.Dispose()}
}
try{
    $files=@(
        @{Name='ProjectShell.AI.ps1';SHA='e9494b34d9e644839839a010895984beeb8b3b144998191737896395c16f87f5'}
        @{Name='ProjectShell.Catalogue.ps1';SHA='f55f3aa44740289c28864454212d834271278ae59f945cbb6dda0265a3efabc4'}
        @{Name='ProjectShell.Development.ps1';SHA='d1ba72adb9abe7e15f357316d71a9bf8ed3c4247632df486f05814091ffcfb10'}
        @{Name='ProjectShell.Migration.ps1';SHA='eeb10d824276ca10b4cccf8676d3a5f0bc0bc5f431718539fc32b21942aed9cb'}
        @{Name='ProjectShell.OpenCode.ps1';SHA='0eb5f60475471dceed7c0907498a06308f557516f37c274914de9adb9714d59e'}
        @{Name='ProjectShell.Projects.ps1';SHA='15b65307e5f2e9a90eb014d853a64a8d932a8f596ab4baadb5e45bd75b1f3cee'}
        @{Name='ProjectShell.Workspaces.ps1';SHA='1bcc2a1b6bc9f06e0a5020914ebc819ab245759d486f7c05b3e64bcd7a6faf83'}
        @{Name='ProjectShell.ps1';SHA='6f55e8214da6418f68ff5b0913d18abd1ec7f85ead8d289a8ee6e59f3185c16d'}
    )
    foreach($f in $files){
        $p=Join-Path (Join-Path $PSScriptRoot 'App') $f.Name
        if((Get-A42Hash $p) -ine $f.SHA){throw ('Reviewed source hash differs: '+$f.Name)}
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($p,[ref]$tokens,[ref]$errors)
        if(@($errors).Count){throw ('Source parse error: '+$f.Name+' '+($errors|ForEach-Object Message|Out-String))}
    }
    Write-Host 'PASS: eight exact A42 candidate modules parse and match.'
    if($SelfTest){
        . (Join-Path $PSScriptRoot 'App\ProjectShell.AI.ps1')
        . (Join-Path $PSScriptRoot 'App\ProjectShell.OpenCode.ps1')
        function Assert-ProjectShellAIPathChain {}
        function Check([bool]$ok,[string]$label){if(-not $ok){throw $label};Write-Host ('PASS: '+$label)}
        function Reject([scriptblock]$action,[string]$label){$refused=$false;try{& $action|Out-Null}catch{$refused=$true};Check $refused $label}
        Check ((Get-PS42TuiDependencyBase 'E:\Different Tools') -ceq 'E:\Different Tools\Nathans-Dependencies\Environments') 'configured E: TUI dependency base'
        Assert-PS42TuiDependencyLocation 'E:\Different Tools\Nathans-Dependencies\Environments\ProjectShell-TUI-1.19.6-1234abcd' 'E:\Different Tools'
        Reject {Assert-PS42TuiDependencyLocation 'D:\DevTools\Nathans-Dependencies\Environments\ProjectShell-TUI-1.19.6-1234abcd' 'E:\Different Tools'} 'different tools root rejected'
        Reject {Assert-PS42TuiDependencyLocation 'E:\Different Tools\Nathans-Dependencies\Environments\Other' 'E:\Different Tools'} 'unreviewed layout rejected'
        Reject {Get-PS42TuiDependencyBase 'C:\Tools'} 'managed C: remains refused'
        Reject {Resolve-A42Path 'C:\Work'} 'C: bootstrap refused'
        Reject {Resolve-A42Path '\\server\share'} 'network bootstrap refused'
        Reject {Resolve-A42Path 'E:\Work\..\Windows\Test'} 'canonical protected folder refused'
        $e=New-PSOpenCodeOllamaChildEnvironment 'E:\Different Tools\Run' 'E:\Models' 'E:\Tools\ollama.exe'
        Check ($e.HOMEDRIVE -ceq 'E:' -and $e.HOMEPATH -ceq '\Different Tools\Run\Home') 'isolated home drive derives from run location'
        Write-Host 'PASS: portable path fixtures; no files written, process started or model accessed.'
        return
    }
    if(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Run the portable pilot in normal PowerShell, not Administrator.'}
    Write-Host 'PROJECTSHELL | NEW PORTABLE REVIEW'
    Get-CimInstance Win32_OperatingSystem|Select-Object @{n='RAM_GiB';e={[math]::Round($_.TotalVisibleMemorySize/1MB,2)}},@{n='FreeRAM_GiB';e={[math]::Round($_.FreePhysicalMemory/1MB,2)}}|Format-List|Out-Host
    Get-CimInstance Win32_VideoController|Select-Object Name|Format-Table|Out-Host
    Get-Volume|Where-Object DriveLetter|Select-Object DriveLetter,FileSystem,HealthStatus,@{n='FreeGiB';e={[math]::Round($_.SizeRemaining/1GB,2)}}|Format-Table -AutoSize|Out-Host
    if(-not @(Get-Volume|Where-Object {$_.DriveLetter -match '^[D-Z]$'}).Count){throw 'No non-C volume detected. Existing software can be used on C:, but this managed development pilot requires a dedicated non-C volume. No automatic fallback.'}
    $parent=(Read-Host 'Existing non-C parent folder for a fresh portable instance (blank cancels)').Trim().Trim('"')
    if(-not $parent){return}
    $parent=Resolve-A42Path $parent -Existing
    $dest=Resolve-A42Path (Join-Path $parent ('ProjectShell-Portable-A42-'+[guid]::NewGuid().ToString('N').Substring(0,8)))
    $tools=(Read-Host 'Existing non-C DevTools folder for shared tools (blank = new private Tools folder)').Trim().Trim('"')
    $newTools=-not $tools
    if($newTools){$tools=Join-Path $dest 'Tools'}else{$tools=Resolve-A42Path $tools -Existing}
    $project=(Read-Host 'Existing non-C project source folder (blank = harmless synthetic project)').Trim().Trim('"')
    $synthetic=-not $project
    if($synthetic){$project=Join-Path $dest 'ExampleProject';$name='Portable Example'}
    else{
        $project=Resolve-A42Path $project -Existing
        $name=(Read-Host 'Project display name').Trim()
        if(-not $name -or $name.Length -gt 80 -or $name -match '[\x00-\x1f<>:"/\\|?*]'){throw 'Invalid project name.'}
    }
    Assert-A42Storage @($parent,$tools,$project)
    Write-Host ('New instance: '+$dest)
    Write-Host ('Tools root: '+$tools)
    Write-Host ('Project: '+$name+' | '+$project)
    Write-Host 'Fresh independent profiles, memory, receipts and links. No existing project edits, model download, global settings, existing shortcut changes, or Git commit.'
    if((Read-Host 'Type CREATE PORTABLE REVIEW (Enter cancels)') -cne 'CREATE PORTABLE REVIEW'){return}
    Assert-A42Storage @($parent,$tools,$project)
    if(Test-Path -LiteralPath $dest){throw 'New-instance collision.'}
    $null=New-Item -ItemType Directory -Path $dest -ErrorAction Stop
    foreach($folder in @('App','Data','Links')){$null=New-Item -ItemType Directory -Path (Join-Path $dest $folder)}
    if($newTools){$null=New-Item -ItemType Directory -Path $tools}
    if($synthetic){
        $null=New-Item -ItemType Directory -Path $project
        [IO.File]::WriteAllText((Join-Path $project 'README.md'),'Portable example: marker PROJECTSHELL_PORTABLE_42. No real project files.')
    }
    $app=Join-Path $dest 'App';$data=Join-Path $dest 'Data';$links=Join-Path $dest 'Links'
    foreach($f in $files){
        $to=Join-Path $app $f.Name
        [IO.File]::Copy((Join-Path (Join-Path $PSScriptRoot 'App') $f.Name),$to,$false)
        if((Get-A42Hash $to) -ine $f.SHA){throw 'Copy hash mismatch.'}
    }
    $id=[guid]::NewGuid().ToString('D')
    $profile=[ordered]@{Id=$id;Group=$name;Name=$name;StartDirectory=$project;StartupMode='Folder';StartupValue='';Admin=$false;Terminal='Console';MainLaunchable='';WorkspaceId='';ShortcutFile='Portable-Example.lnk'}
    Write-A42NewJson (Join-Path $data 'profiles.json') ([ordered]@{Version=1;Profiles=@($profile)})
    Write-A42NewJson (Join-Path $data 'settings.json') ([ordered]@{Version=1;DesktopPath=$links;NormalEngine='WindowsPowerShell'})
    Write-A42NewJson (Join-Path $data 'workspaces.json') ([ordered]@{Version=1;DevToolsRoot=$tools;Workspaces=@()})
    # Create the exact registry shape using the actual candidate, not a hand-built identity.
    . (Join-Path $app 'ProjectShell.Projects.ps1')
    $registry=New-PSUnifiedRegistry @([pscustomobject]$profile) @()
    $null=New-Item -ItemType Directory -Path (Join-Path $data 'Projects')
    Write-A42NewJson (Join-Path $data 'Projects\registry.json') $registry
    Write-A42NewJson (Join-Path $app 'ProjectShell-Portable.json') ([ordered]@{Schema=1;Kind='ProjectShellPortableA42'})
    $ps=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $main=Join-Path $app 'ProjectShell.ps1'
    & $ps -NoProfile -File $main -DataRootAudit
    if($LASTEXITCODE -ne 0){throw 'Portable data audit failed.'}
    & $ps -NoProfile -File $main -RefreshLinks
    if($LASTEXITCODE -ne 0){throw 'Portable shortcut creation failed.'}
    $lnk=Join-Path $links $profile.ShortcutFile
    if(-not(Test-Path -LiteralPath $lnk -PathType Leaf)){throw 'Portable shortcut missing.'}
    $shell=New-Object -ComObject WScript.Shell
    $link=$null
    try{
        $link=$shell.CreateShortcut($lnk)
        if($link.TargetPath -ine $ps -or $link.WorkingDirectory -ine $project -or -not $link.Arguments.Contains($main) -or -not $link.Arguments.Contains($id)){throw 'Portable link readback mismatch.'}
    }finally{if($link){[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($link)};[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell)}
    Write-Host ('PASS: isolated project shortcut verified: '+$lnk)
    Write-Host ('Saved to folder: '+$dest)
    Write-Host ('Reopen manager: & "'+$main+'"')
    Write-Host ('Reopen session: & "'+$main+'" -LaunchId "'+$id+'" -SessionMenu')
    Write-Host 'Existing project registry and memory are not imported. NDLog starts Off.'
    if((Read-Host 'Type OPEN PORTABLE REVIEW (Enter finishes)') -cne 'OPEN PORTABLE REVIEW'){return}
    & $ps -NoProfile -File $main -LaunchId $id -SessionMenu
    Write-Host ('Portable session exited: '+$LASTEXITCODE)
}catch{Write-Warning ('STOP: '+$_.Exception.Message);exit 1}
