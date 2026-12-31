param([switch]$SelfTest,[string]$DevToolsRoot='')
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -lt 7){throw 'Run this script with PowerShell 7 (pwsh), not Windows PowerShell 5.1.'}
$required=[ordered]@{'@opencode-ai/plugin'='1.19.6';'@opentui/core'='0.4.5';'@opentui/solid'='0.4.5';'@opentui/keymap'='0.4.5';'solid-js'='1.9.12'}
function Assert-LocalChain([string]$Path){
    $p=[IO.Path]::GetFullPath($Path)
    while($p){
        if(Test-Path -LiteralPath $p){
            if((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw ('Linked path refused: '+$p)}
        }
        $parent=[IO.Path]::GetDirectoryName($p)
        if(-not $parent -or $parent -eq $p){break}
        $p=$parent
    }
}
function Assert-Storage {
    $drive=[IO.Path]::GetPathRoot($base).Substring(0,1)
    $p=@(Get-Partition -DriveLetter $drive -ErrorAction Stop)
    if($p.Count -ne 1){throw 'Tools drive mapping unverified.'}
    $d=@(Get-Disk -Number $p[0].DiskNumber -ErrorAction Stop)
    if($d.Count -ne 1 -or $d[0].HealthStatus -ne 'Healthy' -or $d[0].OperationalStatus -notcontains 'Online'){throw 'Tools drive not healthy/online.'}
    foreach($filter in @(
      @{LogName='System';ProviderName='disk';Id=7,11,51,153,157;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='Microsoft-Windows-Ntfs';Id=55,140;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='UASPStor';Id=129;StartTime=(Get-Date).AddMinutes(-30)}
    )){
        try{$events=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 1 -ErrorAction Stop)}
        catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){throw};$events=@()}
        if($events.Count){throw 'Recent storage errors; no managed dependency installation.'}
    }
}
function Get-Sha([string]$Path){
    $f=[IO.File]::OpenRead($Path);$h=[Security.Cryptography.SHA256]::Create()
    try{return [BitConverter]::ToString($h.ComputeHash($f)).Replace('-','')}
    finally{$h.Dispose();$f.Dispose()}
}
function Assert-ReviewedLock($Lock,$Required){
    if($Lock.lockfileVersion -ne 3 -or -not $Lock.packages){throw 'Expected npm lockfile version 3.'}
    $entries=@($Lock.packages.GetEnumerator())
    if($entries.Count -gt 250 -or $entries.Count -lt ($Required.Count+1)){throw 'Unexpected dependency tree size.'}
    $root=$Lock.packages['']
    if(-not $root -or $root.dependencies.Count -ne $Required.Count){throw 'Lock root dependency list differs.'}
    foreach($name in $Required.Keys){
        $entry=$Lock.packages[('node_modules/'+$name)]
        if(-not $entry -or $entry.version -cne $Required[$name] -or $root.dependencies[$name] -cne $Required[$name]){throw ('Root version mismatch: '+$name)}
    }
    foreach($p in $entries){
        if($p.Key -eq ''){continue}
        if($p.Key -notmatch '^node_modules/(?:@[^/]+/)?[^/]+(?:/node_modules/(?:@[^/]+/)?[^/]+)*$' -or $p.Key -match '[\\:]|(^|/)\.\.?(/|$)'){throw 'Unexpected package path.'}
        $v=$p.Value;$uri=$null
        if($v.link -or -not [uri]::TryCreate([string]$v.resolved,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -cne 'https' -or $uri.Host -cne 'registry.npmjs.org' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or -not $uri.AbsolutePath.EndsWith('.tgz') -or [string]$v.integrity -notmatch '^sha512-[A-Za-z0-9+/]+={0,2}$'){throw ('Unreviewable package source: '+$p.Key)}
        if([Convert]::FromBase64String(([string]$v.integrity).Substring(7)).Length -ne 64){throw 'Invalid SHA-512 digest length.'}
    }
    return ($entries.Count-1)
}
if($SelfTest){
    $root=[ordered]@{dependencies=$required};$packages=[ordered]@{''=$root}
    foreach($n in $required.Keys){$packages['node_modules/'+$n]=@{version=$required[$n];resolved='https://registry.npmjs.org/example/-/example.tgz';integrity=('sha512-'+[Convert]::ToBase64String([byte[]]::new(64)))}}
    $fixture=([ordered]@{lockfileVersion=3;packages=$packages}|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable)
    if((Assert-ReviewedLock $fixture $required) -ne 5){throw 'Valid fixture failed.'}
    $fixture.packages['node_modules/solid-js'].resolved='https://example.com/other.tgz'
    $refused=$false;try{$null=Assert-ReviewedLock $fixture $required}catch{$refused=$true}
    if(-not $refused){throw 'Unexpected registry accepted.'}
    Write-Host 'PASS: exact direct versions and publisher-only package-lock source gate; no network or installation.'
    return
}
try{
    if(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Use standard non-administrator PowerShell.'}
    if(-not $DevToolsRoot){$DevToolsRoot=(Read-Host 'Existing configured non-C DevTools folder (blank cancels)').Trim()}
    if(-not $DevToolsRoot){return}
    if($DevToolsRoot -notmatch '^[D-Zd-z]:\\.+' -or $DevToolsRoot -match '(?i)(^|\\)(AppData|Windows|Program Files(?: \(x86\))?|\.git|node_modules|\.venv)(\\|$)'){throw 'Explicit non-C tools folder required.'}
    $DevToolsRoot=[IO.Path]::GetFullPath($DevToolsRoot).TrimEnd('\')
    if(-not(Test-Path -LiteralPath $DevToolsRoot -PathType Container)){throw 'Selected tools folder missing.'}
    $base=Join-Path $DevToolsRoot 'Nathans-Dependencies\Environments'
    Assert-LocalChain $base;Assert-Storage
    $npm=Get-Command npm.cmd -CommandType Application -ErrorAction Stop|Select-Object -First 1
    $node=Get-Command node.exe -CommandType Application -ErrorAction Stop|Select-Object -First 1
    if(-not $npm -or -not $node){throw 'Existing Node and npm are required; no automatic installation.'}
    $cli=Join-Path (Split-Path -Parent $npm.Source) 'node_modules\npm\bin\npm-cli.js'
    if(-not(Test-Path -LiteralPath $cli -PathType Leaf)){throw 'Could not locate the existing npm CLI script alongside npm.cmd.'}
    Assert-LocalChain $cli;Assert-LocalChain $node.Source
    $dest=Join-Path $base ('ProjectShell-TUI-1.19.6-'+[guid]::NewGuid().ToString('N').Substring(0,8))
    Write-Host 'Exact OpenCode plugin and OpenTUI published peer dependencies (Solid 1.9.12 in private extension only):'
    foreach($name in $required.Keys){Write-Host ('  '+$name+'@'+$required[$name])}
    Write-Host ('Dedicated environment: '+$dest)
    Write-Host 'First phase resolves registry metadata and writes a private package-lock. Second phase downloads only the reviewed locked tree; lifecycle scripts disabled. No global npm install, PATH change, project edit or OpenCode launch.'
    if((Read-Host 'Type REVIEW TUI DEPENDENCIES to approve metadata lookup (Enter cancels)') -cne 'REVIEW TUI DEPENDENCIES'){return}
    Assert-Storage
    if(Test-Path -LiteralPath $dest){throw 'Environment collision.'}
    Assert-LocalChain $base
    $null=[IO.Directory]::CreateDirectory($base)
    $null=New-Item -ItemType Directory -Path $dest
    foreach($folder in @('Cache','Temp','Home','AppData','LocalAppData')){$null=New-Item -ItemType Directory -Path (Join-Path $dest $folder)}
    $utf8=[Text.UTF8Encoding]::new($false)
    $manifest=[ordered]@{name='projectshell-tui-review';version='0.0.0';private=$true;dependencies=$required}
    [IO.File]::WriteAllText((Join-Path $dest 'package.json'),($manifest|ConvertTo-Json -Depth 8),$utf8)
    $userConfig=Join-Path $dest 'review.npmrc';$globalConfig=Join-Path $dest 'review-global.npmrc'
    [IO.File]::WriteAllText($userConfig,"registry=https://registry.npmjs.org/`nignore-scripts=true`naudit=false`nfund=false`n",$utf8)
    [IO.File]::WriteAllText($globalConfig,'',$utf8)
    function Invoke-PrivateNpm([string[]]$ArgsList){
        # Here each argument is fixed by this script, never from a package's text.
        $si=New-Object Diagnostics.ProcessStartInfo
        $si.FileName=$node.Source
        $si.Arguments='"'+$cli+'" '+(($ArgsList|ForEach-Object {'"'+$_+'"'}) -join ' ')
        $si.WorkingDirectory=$dest;$si.UseShellExecute=$false;$si.CreateNoWindow=$true
        $si.RedirectStandardOutput=$true;$si.RedirectStandardError=$true
        $si.EnvironmentVariables.Clear()
        foreach($key in @('SystemRoot','WINDIR','ComSpec','PATH','PATHEXT','PROCESSOR_ARCHITECTURE','PROCESSOR_IDENTIFIER','NUMBER_OF_PROCESSORS','OS','SystemDrive')){
            $value=[Environment]::GetEnvironmentVariable($key,'Process')
            if($value){$si.EnvironmentVariables[$key]=$value}
        }
        foreach($key in @('HOME','USERPROFILE')){$si.EnvironmentVariables[$key]=Join-Path $dest 'Home'}
        $si.EnvironmentVariables['APPDATA']=Join-Path $dest 'AppData'
        $si.EnvironmentVariables['LOCALAPPDATA']=Join-Path $dest 'LocalAppData'
        foreach($key in @('TEMP','TMP')){$si.EnvironmentVariables[$key]=Join-Path $dest 'Temp'}
        $si.EnvironmentVariables['npm_config_cache']=Join-Path $dest 'Cache'
        $si.EnvironmentVariables['npm_config_userconfig']=$userConfig
        $si.EnvironmentVariables['npm_config_globalconfig']=$globalConfig
        $si.EnvironmentVariables['npm_config_registry']='https://registry.npmjs.org/'
        $si.EnvironmentVariables['npm_config_ignore_scripts']='true'
        $si.EnvironmentVariables['npm_config_audit']='false';$si.EnvironmentVariables['npm_config_fund']='false'
        $si.EnvironmentVariables['npm_config_update_notifier']='false'
        $si.EnvironmentVariables['npm_config_fetch_retries']='0'
        $si.EnvironmentVariables['npm_config_fetch_timeout']='30000'
        $p=[Diagnostics.Process]::Start($si)
        try{
            $stdout=$p.StandardOutput.ReadToEndAsync();$stderr=$p.StandardError.ReadToEndAsync()
            $sw=[Diagnostics.Stopwatch]::StartNew()
            while(-not $p.WaitForExit(5000)){
                Write-Host ('npm working: '+[int]$sw.Elapsed.TotalSeconds+'s')
                if($sw.Elapsed.TotalSeconds -ge 300){$p.Kill();throw 'npm timed out; no automatic retry.'}
            }
            if(-not $stdout.Wait(3000) -or -not $stderr.Wait(3000)){throw 'npm output incomplete.'}
            if($p.ExitCode -ne 0){Write-Host $stderr.Result;throw ('npm stopped with exit '+$p.ExitCode)}
            return $stdout.Result
        }finally{$p.Dispose()}
    }
    foreach($name in $required.Keys){
        $meta=Invoke-PrivateNpm @('view',($name+'@'+$required[$name]),'name','version','license','dist.integrity','--json')|ConvertFrom-Json
        if($meta.name -cne $name -or $meta.version -cne $required[$name] -or -not $meta.license -or $meta.license -notmatch '^(MIT|Apache-2\.0|BSD-2-Clause|BSD-3-Clause|ISC)$'){throw ('Unexpected package metadata: '+$name)}
        Write-Host ($meta.name+'@'+$meta.version+' | '+$meta.license)
    }
    $null=Invoke-PrivateNpm @('install','--package-lock-only','--ignore-scripts','--no-audit','--no-fund','--save-exact')
    $lockPath=Join-Path $dest 'package-lock.json'
    $count=Assert-ReviewedLock (Get-Content -LiteralPath $lockPath -Raw|ConvertFrom-Json -AsHashtable) $required
    $sha=Get-Sha $lockPath
    Write-Host ("PASS: exact direct versions; "+$count+" locked registry packages with SHA-512 integrity.")
    Write-Host ('Lock SHA-256: '+$sha)
    Write-Host ('Saved to folder: '+$dest)
    if((Read-Host 'Type INSTALL REVIEWED TUI DEPENDENCIES to fetch the locked tree (Enter cancels)') -cne 'INSTALL REVIEWED TUI DEPENDENCIES'){return}
    Assert-Storage
    if((Get-Sha $lockPath) -cne $sha){throw 'Lock changed after review.'}
    $null=Invoke-PrivateNpm @('ci','--ignore-scripts','--no-audit','--no-fund')
    if((Get-Sha $lockPath) -cne $sha){throw 'Lock changed during installation.'}
    foreach($name in $required.Keys){
        $pkg=Join-Path (Join-Path $dest ('node_modules/'+$name)) 'package.json'
        Assert-LocalChain $pkg
        $data=Get-Content -LiteralPath $pkg -Raw|ConvertFrom-Json
        if($data.name -cne $name -or $data.version -cne $required[$name]){throw ('Installed package mismatch: '+$name)}
        Write-Host ('PASS: '+$data.name+'@'+$data.version)
    }
    $receipt=[ordered]@{schema=1;root=$dest;openCodeVersion='1.19.6';lockSHA256=$sha;directVersions=$required;lockedPackages=$count;ignoreScripts=$true;utc=[datetime]::UtcNow.ToString('o')}
    [IO.File]::WriteAllText((Join-Path $dest 'ProjectShell-Tui-Dependencies-Receipt.json'),($receipt|ConvertTo-Json -Depth 8),$utf8)
    Write-Host 'PASS: isolated TUI dependencies installed and verified. No existing project, profile or installed OpenCode changed.'
    Write-Host ('Saved to folder: '+$dest)
}catch{Write-Warning ('STOP: '+$_.Exception.Message);exit 1}
