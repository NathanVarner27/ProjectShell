# ProjectShell optional AI development engine selector (A03).
# No engine is launched by this initial discovery module.
function Get-ProjectShellAIEngines {
    @([pscustomobject]@{Number='1'; Id='opencode'; Name='OpenCode'; Implemented=$true},
      [pscustomobject]@{Number='2'; Id='nlaie'; Name="Nathan's Local AI Engine (NLAIE)"; Implemented=$false})
}
function New-ProjectShellAIProject($Entry,[switch]$Workspace) {
    if (-not $Entry) { throw 'Select a project first.' }
    $id=[string]$Entry.Id; $name=[string]$Entry.Name
    $folder=[string]$Entry.StartDirectory; $kind='Profile'
    if ($Workspace) { $folder=[string]$Entry.Path; $kind='Workspace' }
    elseif ($Entry.WorkspaceId) {
        $matches=@((Read-WorkspaceStore).Workspaces | Where-Object { $_.Id -eq $Entry.WorkspaceId })
        if ($matches.Count -ne 1) { throw 'Registered workspace cannot be resolved uniquely.' }
        $id=[string]$matches[0].Id; $name=[string]$matches[0].Name; $folder=[string]$matches[0].Path; $kind='Workspace'
    }
    if (-not $id -or -not (Test-Path -LiteralPath $folder -PathType Container)) { throw 'Project identity or folder is unavailable.' }
    [pscustomobject]@{Id=$id; Kind=$kind; Name=$name; Path=(Resolve-Path -LiteralPath $folder).ProviderPath}
}
function Get-ProjectShellAIEngineChoice([string]$Choice) {
    switch ($Choice) {
        '0' { return 'back' }
        '1' { return 'opencode' }
        '2' { return 'coming-soon' }
        '3' { return 'context' }
        '4' { return 'collaboration' }
        default { return 'invalid' }
    }
}
function Show-ProjectShellAIEngineMenu($Entry,[switch]$Workspace,$UnifiedProject=$null) {
    try {
        if ($UnifiedProject) { $project=$UnifiedProject } else {
            $project=New-ProjectShellAIProject $Entry -Workspace:$Workspace
            if ($script:UnifiedProjectsAvailable) { $project=Resolve-PSUnifiedExistingAIProject $project }
        }
    } catch { Write-Host $_.Exception.Message -ForegroundColor Yellow; return }
    while ($true) {
        Write-Host ''
        Write-Host 'PROJECT SHELL | AI DEVELOPMENT ENGINES' -ForegroundColor Cyan
        Write-Host ('Project: ' + $project.Name)
        Write-Host ('Folder:  ' + $project.Path)
        Write-Host '  1. OpenCode'
        Write-Host "  2. Nathan's Local AI Engine (NLAIE) - Coming soon"
        Write-Host '  3. Shared project context and history'
        Write-Host '  4. Portable collaboration profiles'
        Write-Host '  0. Back'
        switch (Get-ProjectShellAIEngineChoice ((Read-Host 'Number').Trim())) {
            'back' { return }
            'opencode' { Show-ProjectShellOpenCodeMenu $project }
            'context' { Show-ProjectShellAIContextMenu $project }
            'collaboration' { Show-ProjectShellAIPortableMenu $project }
            'coming-soon' { Write-Host 'NLAIE is coming soon. Nothing was installed or launched.' -ForegroundColor Yellow }
            default { Write-Host 'Choose a listed number.' -ForegroundColor Yellow }
        }
    }
}

# A05-A08: shared computer assessment and resource guidance. No automatic process termination.
function Get-ProjectShellAIGpuMemory {
    # Only inspect a known NVIDIA utility location; no dependency download or PATH execution.
    $candidates=@((Join-Path $env:SystemRoot 'System32\nvidia-smi.exe'))
    if ($env:ProgramFiles) { $candidates+=Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVSMI\nvidia-smi.exe' }
    foreach ($exe in $candidates) {
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { continue }
        $p=$null
        try {
            $si=New-Object System.Diagnostics.ProcessStartInfo
            $si.FileName=$exe; $si.Arguments='--query-gpu=name,memory.total,memory.free --format=csv,noheader,nounits'
            $si.UseShellExecute=$false; $si.CreateNoWindow=$true; $si.RedirectStandardOutput=$true; $si.RedirectStandardError=$true
            $p=[Diagnostics.Process]::Start($si); $read=$p.StandardOutput.ReadToEndAsync(); $err=$p.StandardError.ReadToEndAsync()
            if(-not $p.WaitForExit(5000)) { try {$p.Kill()} catch {}; continue }
            if($p.ExitCode -ne 0 -or -not $read.Wait(1000)) { continue }
            foreach($line in ($read.Result -split "`r?`n")) {
                if($line -match '^(.+),\s*(\d+),\s*(\d+)\s*$') {
                    [pscustomobject]@{Name=$Matches[1].Trim();TotalGB=[math]::Round([long]$Matches[2]/1024,2);FreeGB=[math]::Round([long]$Matches[3]/1024,2);Source='nvidia-smi'}
                }
            }
            return
        } catch {} finally {if($p){$p.Dispose()}}
    }
}
function Get-ProjectShellAIHardware {
    $os=Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $cpu=@(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)
    $gpu=@(Get-ProjectShellAIGpuMemory)
    $names=@(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object {$_.Name})
    $pages=@(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue)
    $gpuFree=$null; if($gpu.Count){$gpuFree=($gpu | Measure-Object FreeGB -Maximum).Maximum}
    [pscustomobject]@{CPU=($cpu.Name -join '; '); Cores=($cpu | Measure-Object NumberOfCores -Sum).Sum; Threads=($cpu | Measure-Object NumberOfLogicalProcessors -Sum).Sum; RAMGB=[math]::Round($os.TotalVisibleMemorySize/1MB,2); FreeRAMGB=[math]::Round($os.FreePhysicalMemory/1MB,2); GPU=($names -join '; '); GPUFreeGB=$gpuFree; MeasuredGPUs=$gpu; PageFileMB=($pages|Measure-Object AllocatedBaseSize -Sum).Sum; PageFileUsedMB=($pages|Measure-Object CurrentUsage -Sum).Sum}
}
function Get-ProjectShellAIStorageSummary($Project,[string]$ModelDirectory) {
    $roots=@(@([string]$Project.Path,[string]$ModelDirectory) | Where-Object {$_} | ForEach-Object {[IO.Path]::GetPathRoot($_)} | Select-Object -Unique)
    $volumes=@(foreach($root in $roots){if(-not $root){continue}; $drive=$root.TrimEnd('\').TrimEnd(':'); $d=Get-PSDrive -Name $drive -ErrorAction SilentlyContinue; [pscustomobject]@{Drive=$root;Available=[bool]$d;FreeGB=$(if($d -and $null -ne $d.Free){[math]::Round($d.Free/1GB,2)}else{$null})}})
    $disks=@(); if(Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue){try{$disks=@(Get-PhysicalDisk -ErrorAction Stop | Select-Object FriendlyName,HealthStatus,OperationalStatus)}catch{}}
    $events=@(); $eventsAvailable=$true
    try {$events=@(Get-WinEvent -FilterHashtable @{LogName='System';Level=1,2,3;StartTime=(Get-Date).AddHours(-24);Id=7,51,55,129,140,153,157,2004} -MaxEvents 100 -ErrorAction Stop | Where-Object {$_.ProviderName -match 'disk|ntfs|stor|volmgr|resource-exhaustion|WHEA'} | Select-Object TimeCreated,ProviderName,Id)}catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){$eventsAvailable=$false}}
    [pscustomobject]@{Volumes=$volumes;Disks=$disks;RecentSystemEventCount=$events.Count;EventQueryAvailable=$eventsAvailable;Events=$events;Note='System events are not proof of errors on a particular drive; a healthy status does not prove stability.'}
}
function Get-ProjectShellAIMemoryReview([object[]]$Processes) {
    # Grouped working sets can count shared pages twice; do not promise the sum will be recovered.
    $review=@('chatgpt','chrome','msedge','firefox','discord','prism','camtasia','camtasiastudio','obs64','steam','spotify','teams','ms-teams','epicgameslauncher')
    @($Processes | Group-Object ProcessName | ForEach-Object {
        $n=[string]$_.Name; $sum=($_.Group | Measure-Object WorkingSet64 -Sum).Sum
        [pscustomobject]@{Application=$n;Processes=$_.Count;WorkingSetMB=[math]::Round($sum/1MB,1);Recommendation=$(if($review -contains $n){'Review manually; save work first'}else{'Do not close automatically'})}
    } | Sort-Object WorkingSetMB -Descending | Select-Object -First 20)
}
function Get-ProjectShellAIRecommendation($Hardware,[string[]]$InstalledModels=@()) {
    $free=[double]$Hardware.FreeRAMGB; $ram=[double]$Hardware.RAMGB; $gpu=[double]$Hardware.GPUFreeGB
    $candidates=@(); $warning='Benchmark before using for project edits. Context and model memory are estimates.'; $context=2048; $mode='Low resource'
    if($free -lt 1.5){$warning='High memory pressure: close unused applications manually and reassess before loading a coding model.'; $candidates=@('qwen3:0.6b (diagnostic only)')}
    elseif($ram -le 9){$candidates=@('qwen3:1.7b','qwen2.5-coder:3b'); if($gpu -ge 3){$candidates=@('qwen3:4b')+$candidates}; $warning='Limited system memory. Use one model, small context, and benchmark startup before coding.'}
    elseif($free -ge 5 -or $gpu -ge 7){$mode='Balanced'; $context=4096; $candidates=@('qwen3:4b','qwen2.5-coder:7b'); $warning='Candidate sizes only; larger models require measured memory and tool tests.'}
    else {$candidates=@('qwen3:4b','qwen3:1.7b')}
    $installed=@($candidates | ForEach-Object {$_ -replace ' \(diagnostic only\)$',''} | Where-Object {$InstalledModels -contains $_})
    [pscustomobject]@{Mode=$mode; ContextTokens=$context; ParallelRequests=1; LoadedModels=1; KeepAlive=$(if($mode -eq 'Balanced'){'30m'}else{'5m'}); CloudFallback=$false; CandidateModels=$candidates; InstalledCandidates=$installed; MemoryWarning=$warning; ReadyForAutonomousCoding=$false}
}
function Show-ProjectShellAIHardware($Project,[string]$Models) {
    $h=Get-ProjectShellAIHardware; $h|Format-List|Out-Host
    $storage=Get-ProjectShellAIStorageSummary $Project $Models
    Write-Host 'Storage volumes:'; $storage.Volumes|Format-Table -AutoSize|Out-Host
    Write-Host 'Physical disk status:'; $storage.Disks|Format-Table -AutoSize|Out-Host
    Write-Host ('Recent matching system events: '+$storage.RecentSystemEventCount+'; query available: '+$storage.EventQueryAvailable)
    $storage.Events|Format-Table -AutoSize|Out-Host; Write-Host $storage.Note
}
function Show-ProjectShellAIMemoryReview {
    Write-Host 'Memory review: save unsaved work, close selected applications manually, and rerun this assessment. No processes will be stopped.' -ForegroundColor Cyan
    Get-ProjectShellAIMemoryReview @(Get-Process -ErrorAction SilentlyContinue) | Format-Table -AutoSize | Out-Host
    Write-Host 'Windows services, Memory Compression, antivirus and unknown background processes are not closure candidates.'
}
function Show-ProjectShellAISetupPreview($Project) {
    Write-Host ('AI ENVIRONMENT SETUP | '+$Project.Name) -ForegroundColor Cyan
    $discovery=Get-ProjectShellOpenCodeDiscovery; $discovery|Format-List|Out-Host
    $h=Get-ProjectShellAIHardware; $h|Format-List|Out-Host
    Show-ProjectShellAIMemoryReview
    if((Read-Host 'After saving and closing unused apps, refresh hardware measurements? [y/N]') -match '^(y|yes)$'){$h=Get-ProjectShellAIHardware; $h|Format-List|Out-Host}
    $storage=Get-ProjectShellAIStorageSummary $Project $discovery.Models; $storage.Volumes|Format-Table -AutoSize|Out-Host; Write-Host ('Recent matching system events: '+$storage.RecentSystemEventCount)
    $installed=@(); if((Read-Host 'Check existing local Ollama model list? [y/N]') -match '^(y|yes)$'){$local=Get-ProjectShellLocalOllamaStatus; $installed=@($local.Models); $local|Format-List|Out-Host}
    $recommendation=Get-ProjectShellAIRecommendation $h $installed; $recommendation|Format-List|Out-Host
    Write-Host 'Setup preview complete. No processes closed, no models downloaded, and no settings saved. Benchmark and permission verification are required before launching.' -ForegroundColor Green
}

# A09: group the sampled system events rather than attribute them to a particular disk.
function Show-ProjectShellAIStorageEventReview($Project,[string]$ModelDirectory) {
    $s=Get-ProjectShellAIStorageSummary $Project $ModelDirectory
    $s.Volumes|Format-Table -AutoSize|Out-Host
    $s.Disks|Format-Table -AutoSize|Out-Host
    Write-Host ('Matching events in latest sampled records (up to 100): '+$s.RecentSystemEventCount+'; query available: '+$s.EventQueryAvailable)
    if($s.Events.Count) {
        $s.Events|Group-Object ProviderName,Id|Sort-Object Count -Descending|ForEach-Object {
            [pscustomobject]@{Count=$_.Count;Provider=$_.Group[0].ProviderName;EventId=$_.Group[0].Id;Latest=($_.Group|Sort-Object TimeCreated -Descending|Select-Object -First 1).TimeCreated}
        }|Format-Table -AutoSize|Out-Host
    }
    Write-Host 'The sample is capped; this is not a total event count or drive-specific diagnosis. No logs or disk settings changed.'
}

# A09B: engine-independent dependency inventory and replaceable acquisition provider.
function Get-ProjectShellAIAcquisitionCatalog {
    @(
        [pscustomobject]@{Id='opencode';Name='OpenCode CLI';Role='Required for OpenCode';Website='https://opencode.ai/docs/';ReleasePage='https://github.com/anomalyco/opencode/releases';WinGetId='SST.opencode';ChocoId='opencode';Managed=$true;Note='Choose a compatible CLI version. Do not overwrite an existing installation or mix runtime databases.'}
        [pscustomobject]@{Id='ollama';Name='Ollama';Role='Required for local OpenCode';Website='https://ollama.com/download/windows';ReleasePage='https://github.com/ollama/ollama/releases';WinGetId='Ollama.Ollama.Portable';ChocoId='ollama';Managed=$true;Note='Prefer standalone files in the dedicated DevTools folder; configure the model directory before starting the server.'}
        [pscustomobject]@{Id='git';Name='Git';Role='Optional development tool';Website='https://git-scm.com/download/win';ReleasePage='https://git-scm.com/download/win';WinGetId='Git.Git';ChocoId='git';Managed=$false;Note='Needed for Git workflows, not for local inference.'}
        [pscustomobject]@{Id='node';Name='Node.js / npm';Role='Optional development tool';Website='https://nodejs.org/en/download';ReleasePage='https://nodejs.org/en/download';WinGetId='OpenJS.NodeJS.LTS';ChocoId='nodejs-lts';Managed=$false;Note='Needed for Node projects or npm-based CLI installation; a standalone OpenCode CLI does not require it.'}
        [pscustomobject]@{Id='gh';Name='GitHub CLI';Role='Optional development tool';Website='https://cli.github.com/';ReleasePage='https://cli.github.com/';WinGetId='GitHub.cli';ChocoId='gh';Managed=$false;Note='Optional GitHub workflows. No authentication changes are made.'}
        [pscustomobject]@{Id='python';Name='Python';Role='Project-specific development tool';Website='https://www.python.org/downloads/windows/';ReleasePage='https://www.python.org/downloads/windows/';WinGetId='';ChocoId='';Managed=$true;Note='Select the version required by the project. No generic version will be installed. Nathan''s Catalogue can handle private Python runtimes later.'}
    )
}
function Get-ProjectShellAIAcquisitionProvider {
    [pscustomobject]@{Id='standalone';Version=1;Name='Direct links and package managers';FutureProvider='Nathan''s Catalogue (not connected)';AutoInstall=$false}
}
function Get-ProjectShellAIToolInventory($Discovery) {
    $root=[string]$Discovery.DevToolsRoot
    $node=Find-ProjectShellAIApplication @() @('node.exe')
    $npm=Find-ProjectShellAIApplication @() @('npm.cmd')
    $paths=@{
        opencode=$Discovery.OpenCode
        ollama=$Discovery.Ollama
        git=(Find-ProjectShellAIApplication @((Join-Path $root 'Git\cmd\git.exe')) @('git.exe'))
        node=$node
        gh=(Find-ProjectShellAIApplication @() @('gh.exe'))
        python=(Find-ProjectShellAIApplication @() @('py.exe','python.exe'))
    }
    foreach($item in Get-ProjectShellAIAcquisitionCatalog) {
        $p=[string]$paths[$item.Id];$status=if($p){'Detected (not executed)'}else{'Not detected'}
        if($item.Id -eq 'node' -and $p -and -not $npm){$status='Partial: npm not detected'}
        if($item.Id -eq 'python' -and $p){$status='Launcher or executable detected; runtime version unverified'}
        [pscustomobject]@{Id=$item.Id;Name=$item.Name;Role=$item.Role;Status=$status;Path=$p;Missing=(-not [bool]$p);Note=$item.Note}
    }
}
function Get-ProjectShellAIProjectToolHints($Project,$Tools) {
    # Top-level marker checks only; no project contents are opened or transmitted.
    $markers=@(
        [pscustomobject]@{Tool='git';Files=@('.git');Reason='Git repository marker detected'}
        [pscustomobject]@{Tool='node';Files=@('package.json');Reason='Node package manifest detected'}
        [pscustomobject]@{Tool='python';Files=@('pyproject.toml','requirements.txt','setup.py');Reason='Python project marker detected'}
    )
    foreach($marker in $markers){
        if(@($marker.Files|Where-Object {Test-Path -LiteralPath (Join-Path $Project.Path $_) -ErrorAction SilentlyContinue}).Count){
            $tool=$Tools|Where-Object Id -eq $marker.Tool|Select-Object -First 1
            [pscustomobject]@{Tool=$tool.Name;Reason=$marker.Reason;Recommendation=$(if($tool.Missing){'Review project requirements; tool not detected'}else{'Detected; verify required version'})}
        }
    }
}
function Get-ProjectShellAIPackageManagers {
    foreach($m in @(@{Id='winget';Name='WinGet';Exe='winget.exe';Url='https://learn.microsoft.com/windows/package-manager/winget/'},@{Id='choco';Name='Chocolatey';Exe='choco.exe';Url='https://chocolatey.org/install'},@{Id='scoop';Name='Scoop';Exe='scoop.cmd';Url='https://scoop.sh/'})){
        $p=Find-ProjectShellAIApplication @() @($m.Exe)
        [pscustomobject]@{Id=$m.Id;Name=$m.Name;Path=$p;Available=[bool]$p;Website=$m.Url}
    }
}
function Get-ProjectShellAIAcquisitionRoute([string]$ToolId,[string]$ManagerId,[string]$Version='') {
    $item=Get-ProjectShellAIAcquisitionCatalog|Where-Object Id -eq $ToolId|Select-Object -First 1
    if(-not $item){throw 'Unknown dependency.'}
    if($ManagerId -notin @('winget','choco')){throw 'Unsupported package-manager adapter.'}
    if($Version -and $Version -notmatch '^[0-9][0-9A-Za-z.+-]{0,39}$'){throw 'Invalid package version.'}
    $package=if($ManagerId -eq 'winget'){$item.WinGetId}else{$item.ChocoId}
    if(-not $package){return}
    if($ManagerId -eq 'winget'){
        $search=@('search','--id',$package,'--exact','--source','winget')
        $show=@('show','--id',$package,'--exact','--source','winget')
        $install=@('install','--id',$package,'--exact','--source','winget')
        if($Version){$show+=@('--version',$Version);$install+=@('--version',$Version)}
    }else{
        $source='https://community.chocolatey.org/api/v2/'
        $search=@('search',$package,'--exact','--source',$source)
        $show=@('info',$package,'--source',$source)
        $install=@('install',$package,'--source',$source)
        if($Version){$show+=@('--version',$Version);$install+=@('--version',$Version)}
    }
    [pscustomobject]@{Provider='standalone';Manager=$ManagerId;Package=$package;SearchArgs=$search;ShowArgs=$show;InstallArgs=$install;CanRunInstall=([bool]$Version -and -not $item.Managed);ManualOnly=[bool]$item.Managed}
}
function Show-ProjectShellAIAcquisition($Project,$Discovery) {
    while($true){
        $tools=@(Get-ProjectShellAIToolInventory $Discovery)
        $managers=@(Get-ProjectShellAIPackageManagers)
        Write-Host 'DEPENDENCIES | Direct and package-manager routes' -ForegroundColor Cyan
        Write-Host 'Existing tools are reused. Detected files have not been version-tested. Nathan''s Catalogue is not required.'
        for($i=0;$i -lt $tools.Count;$i++){Write-Host ('  '+($i+1)+'. '+$tools[$i].Name+' - '+$tools[$i].Status)}
        Write-Host '  0. Back'
        $managers|Select-Object Name,Available,Path,Website|Format-Table -Wrap|Out-Host
        $choice=0
        if(-not [int]::TryParse((Read-Host 'Dependency number'),[ref]$choice)){continue}
        if($choice -eq 0){return}
        if($choice -lt 1 -or $choice -gt $tools.Count){continue}
        $tool=$tools[$choice-1];$item=Get-ProjectShellAIAcquisitionCatalog|Where-Object Id -eq $tool.Id|Select-Object -First 1
        $item|Select-Object Name,Role,Website,ReleasePage,Note|Format-List|Out-Host
        if($tool.Path){Write-Host ('Existing path: '+$tool.Path)}
        if($item.Managed){Write-Host ('Dedicated root: '+$Discovery.DevToolsRoot+'; managed AI/Python installations are not automatically installed or upgraded by generic package managers.') -ForegroundColor Yellow}
        Write-Host '  1. Open official documentation/download page'
        Write-Host '  2. Open official release page'
        Write-Host '  3. WinGet catalog / CLI route'
        Write-Host '  4. Chocolatey catalog / CLI route'
        Write-Host '  0. Back'
        $action=(Read-Host 'Number').Trim()
        if($action -in @('1','2')){
            $url=if($action -eq '1'){$item.Website}else{$item.ReleasePage}
            if((Read-Host ('Open '+$url+' in your browser? [y/N]')) -match '^(y|yes)$'){Start-Process $url}
            continue
        }
        if($action -notin @('3','4')){continue}
        $mid=if($action -eq '3'){'winget'}else{'choco'}
        $route=Get-ProjectShellAIAcquisitionRoute $item.Id $mid
        if(-not $route){Write-Host 'No fixed package route; use the official download instructions.';continue}
        $manager=$managers|Where-Object Id -eq $mid|Select-Object -First 1
        Write-Host ('Catalog lookup: '+$mid+' '+($route.SearchArgs -join ' '))
        Write-Host ('Package details: '+$mid+' '+($route.ShowArgs -join ' '))
        Write-Host ('Install template (review first): '+$mid+' '+($route.InstallArgs -join ' ')+' --version VERSION')
        if($item.Managed){Write-Host 'Generic package managers may choose system/AppData locations or an incompatible engine version. Install manually to the dedicated root and rediscover; no automatic engine install.' -ForegroundColor Yellow}
        if(-not $manager.Available){Write-Host ('Package manager not detected. Official setup: '+$manager.Website);continue}
        if((Read-Host 'Run the package catalog search now? This accesses the network. [y/N]') -notmatch '^(y|yes)$'){continue}
        $argsToRun=@($route.SearchArgs);& $manager.Path @argsToRun|Out-Host
        Write-Host ('Catalog search exit code: '+$LASTEXITCODE)
        if(-not $tool.Missing -or $item.Managed){continue}
        $version=(Read-Host 'Optional: enter exact reviewed package version for details/install, or blank to return').Trim()
        if(-not $version){continue}
        try{$route=Get-ProjectShellAIAcquisitionRoute $item.Id $mid $version}catch{Write-Host $_.Exception.Message;continue}
        $argsToRun=@($route.ShowArgs);& $manager.Path @argsToRun|Out-Host
        if($LASTEXITCODE -ne 0){Write-Host 'Package details failed; install blocked.';continue}
        if(-not $route.CanRunInstall){continue}
        Write-Host ('Command: '+$manager.Path+' '+($route.InstallArgs -join ' '))
        Write-Host 'Optional tool installation may change machine/user software, use package-manager default locations and request elevation. ProjectShell will not elevate, force acceptance or run an upgrade.' -ForegroundColor Yellow
        if((Read-Host 'Type INSTALL to run this exact package/version, or anything else to cancel') -cne 'INSTALL'){continue}
        $fresh=@(Get-ProjectShellAIToolInventory $Discovery)|Where-Object Id -eq $tool.Id|Select-Object -First 1
        if(-not $fresh.Missing){Write-Host 'Tool is now detected; no installation attempted.';continue}
        $argsToRun=@($route.InstallArgs);& $manager.Path @argsToRun|Out-Host
        Write-Host ('Install exit code: '+$LASTEXITCODE+'; recheck detection. A new shell may be needed for PATH changes.')
        $Discovery=Get-ProjectShellOpenCodeDiscovery
    }
}
function Get-ProjectShellAIMachineGuidance($Hardware,$Processes) {
    $free=[double]$Hardware.FreeRAMGB
    $candidates=@(Get-ProjectShellAIMemoryReview $Processes | Where-Object Recommendation -eq 'Review manually; save work first')
    [pscustomobject]@{FreeRAMGB=$free;TargetFreeRAMGB=2.5;Status=$(if($free -lt 1.5){'Blocked: low RAM'}elseif($free -lt 2.5){'Constrained: review unused apps'}else{'Provisional headroom; benchmark required'});Candidates=$candidates;Note='Working-set sums include shared pages. Save work first. Close unused applications manually; never terminate Windows services, browser helper processes or another active engine session.'}
}
function Get-ProjectShellAIModelPlan($Hardware,$State) {
    $recommend=Get-ProjectShellAIRecommendation $Hardware @()
    foreach($candidate in $recommend.CandidateModels){
        $model=$candidate -replace ' \(diagnostic only\)$',''
        $status=if(-not $State.Reachable){'Unknown: local API unavailable'}elseif($State.Installed -contains $model){'Installed; benchmark required'}else{'Not installed; optional candidate'}
        $family=($model -split ':')[0]
        [pscustomobject]@{Model=$model;Purpose=$(if($model -eq 'qwen3:0.6b'){'Diagnostic only'}else{'Coding candidate'});Status=$status;Website=('https://ollama.com/library/'+$family);DownloadSuggested=($State.Reachable -and $State.Installed -notcontains $model -and [double]$Hardware.FreeRAMGB -ge 1.5)}
    }
}
# Match explicit event text to currently mapped drive letters; never emit device serials.
function Get-ProjectShellAIStorageEventMatch($Event,$Partitions,[string[]]$RelevantDrives) {
    $msg=[string]$Event.Message;$drive=''
    if($msg -match '(?i)VolumeId:\s*([A-Z]):'){$drive=$Matches[1].ToUpperInvariant()+':'}
    elseif($msg -match '(?i)\\Device\\Harddisk(\d+)\\DR\d+'){
        $disk=[int]$Matches[1]
        $letters=@($Partitions|Where-Object {$_.DiskNumber -eq $disk -and $_.DriveLetter}|ForEach-Object {([string]$_.DriveLetter).ToUpperInvariant()+':'})
        if($letters.Count -eq 1){$drive=$letters[0]}
        elseif(@($letters|Where-Object {$RelevantDrives -contains $_}).Count){$drive=($letters -join ',')}
    }
    $status=if(-not $drive){'Unmapped'}elseif(@(($drive -split ',')|Where-Object {$RelevantDrives -contains $_}).Count){'Relevant'}else{'Other drive'}
    [pscustomobject]@{Drive=$drive;Status=$status;Provider=$Event.ProviderName;Id=$Event.Id;Time=$Event.TimeCreated}
}
function Get-ProjectShellAIStorageRisk($Project,$Discovery) {
    $driveList=@(foreach($path in @($Project.Path,$Discovery.Models,$Discovery.OpenCode,$Discovery.Ollama,$Discovery.DevToolsRoot)){
        if($path -and [string]$path -match '^([A-Za-z]):'){ $Matches[1].ToUpperInvariant()+':' }
    })
    $drives=@($driveList|Select-Object -Unique)
    $parts=@();$events=@();$available=$true
    try{$parts=@(Get-Partition -ErrorAction Stop)}catch{$available=$false}
    foreach($query in @(@{ProviderName='disk';Id=7,51,153,157},@{ProviderName='Microsoft-Windows-Ntfs';Id=55,140})){
        try{$filter=@{LogName='System';ProviderName=$query.ProviderName;Id=$query.Id;StartTime=(Get-Date).AddHours(-24)}
            $events+=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 100 -ErrorAction Stop)
        }catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){$available=$false}}
    }
    $mapped=@(foreach($event in $events){Get-ProjectShellAIStorageEventMatch $event $parts $drives})
    $relevant=@($mapped|Where-Object Status -eq 'Relevant')
    [pscustomobject]@{Status=$(if($relevant.Count){'Blocked: recent relevant drive errors'}elseif(-not $available -or @($mapped|Where-Object Status -eq 'Unmapped').Count){'Review: incomplete or unmapped storage evidence'}else{'No matching errors in bounded sample'});RelevantDrives=$drives;RelevantEvents=$relevant;QueryAvailable=$available;BlockBenchmark=[bool]$relevant.Count}
}
function Show-ProjectShellAIGuidedEnvironment($Project) {
    while($true){
        $d=Get-ProjectShellOpenCodeDiscovery;$h=Get-ProjectShellAIHardware;$state=Get-ProjectShellLocalOllamaState
        $guide=Get-ProjectShellAIMachineGuidance $h @(Get-Process -ErrorAction SilentlyContinue)
        $risk=Get-ProjectShellAIStorageRisk $Project $d
        Write-Host ('GUIDED AI ENVIRONMENT | '+$Project.Name) -ForegroundColor Cyan
        $h|Format-List|Out-Host
        Get-ProjectShellAIAcquisitionProvider|Format-List|Out-Host
        $inventory=@(Get-ProjectShellAIToolInventory $d)
        $inventory|Select-Object Name,Role,Status,Path|Format-Table -Wrap|Out-Host
        Get-ProjectShellAIProjectToolHints $Project $inventory|Format-Table -Wrap|Out-Host
        $required=@($inventory|Where-Object {$_.Role -like 'Required*' -and $_.Missing})
        if($required.Count){Write-Host ('Missing required tools: '+($required.Name -join ', ')) -ForegroundColor Yellow}
        else{Write-Host 'Required engine files detected; runtime checks still needed.'}
        Write-Host ('Models folder: '+$d.Models+' | Exists: '+$d.ModelsDirectoryExists)
        Write-Host ('Local Ollama API: '+$state.Reachable+' | Running: '+($state.Running -join ', '))
        Write-Host ('RAM: '+$guide.Status+' | Target available: '+$guide.TargetFreeRAMGB+' GB')
        $guide.Candidates|Format-Table -AutoSize|Out-Host;Write-Host $guide.Note
        Write-Host ('Storage: '+$risk.Status)
        if($risk.BlockBenchmark){
            $risk.RelevantEvents|Group-Object Drive,Provider,Id|Select-Object Count,Name|Format-Table -AutoSize|Out-Host
            Write-Host 'Back up important files and investigate the affected drive before heavy writes or model downloads.' -ForegroundColor Yellow
        }
        Get-ProjectShellAIRecommendation $h $state.Installed|Format-List|Out-Host
        $plan=@(Get-ProjectShellAIModelPlan $h $state)
        $plan|Select-Object Model,Purpose,Status,Website|Format-Table -Wrap|Out-Host
        Write-Host '  1. Dependency download and package-manager routes'
        Write-Host '  2. Model download guidance'
        Write-Host '  3. Refresh after manually closing unused programs'
        Write-Host '  4. Detailed storage event review'
        Write-Host '  5. View or save project AI settings'
        Write-Host '  0. Back'
        switch((Read-Host 'Number').Trim()){
            '0' {return}
            '1' {Show-ProjectShellAIAcquisition $Project $d}
            '2' {
                foreach($m in $plan){Write-Host ($m.Model+' | '+$m.Status+' | '+$m.Website)
                    if($m.DownloadSuggested -and -not $risk.BlockBenchmark -and $d.ModelsDirectoryExists -and $d.Ollama){
                        Write-Host ('Manual command after confirming running server uses '+$d.Models+': & '+("'"+([string]$d.Ollama).Replace("'","''")+"'")+' pull '+$m.Model)
                    }
                }
                Write-Host 'No model download is started here. Use only the verified dedicated model store; no download under low RAM or known relevant storage errors.'
                $null=Read-Host 'Press Enter to return'
            }
            '3' {continue}
            '4' {Show-ProjectShellAIStorageEventReview $Project $d.Models;$null=Read-Host 'Press Enter to return'}
            '5' {Show-ProjectShellAIProfileMenu $Project}
        }
    }
}

# A10: versioned machine-local project AI profiles; never create them in legacy AppData.
function Get-ProjectShellAIProjectIdentity($Project) {
    if(-not $Project -or [string]$Project.Kind -notin @('Profile','Workspace')){throw 'Invalid registered project kind.'}
    $id=[guid]::Empty
    if(-not [guid]::TryParse([string]$Project.Id,[ref]$id) -or $id -eq [guid]::Empty){throw 'Invalid registered project ID.'}
    $kind=([string]$Project.Kind).ToLowerInvariant()
    [pscustomobject]@{Kind=$kind;Id=$id.ToString('D');Key=($kind+'-'+$id.ToString('N'))}
}
function Assert-ProjectShellAIPathChain([string]$Path) {
    $cursor=$Path
    while($cursor){
        if(Test-Path -LiteralPath $cursor){
            $item=Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
            if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked AI data paths are refused.'}
        }
        $parent=[IO.Path]::GetDirectoryName($cursor)
        if(-not $parent -or $parent -eq $cursor){break}
        $cursor=$parent
    }
}
function Get-ProjectShellAIDataRoot {
    if(-not $script:CustomDataRoot -or -not $script:AppRoot){throw 'Activate the verified dedicated ProjectShell data root before saving project AI settings.'}
    $root=[IO.Path]::GetFullPath([string]$script:AppRoot).TrimEnd('\')
    if($root -notmatch '^[A-Za-z]:\\.+' -or -not (Test-Path -LiteralPath $root -PathType Container)){throw 'Dedicated data root is unavailable; no fallback.'}
    foreach($legacy in @($env:APPDATA,$env:LOCALAPPDATA)){
        if($legacy){
            $parent=[IO.Path]::GetFullPath($legacy).TrimEnd('\')
            if($root -ieq $parent -or $root.StartsWith($parent+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Managed AI settings cannot be stored in AppData.'}
        }
    }
    Assert-ProjectShellAIPathChain $root
    return $root
}
function Get-ProjectShellAIProfileLocation($Project) {
    $identity=Get-ProjectShellAIProjectIdentity $Project
    $root=Get-ProjectShellAIDataRoot
    $folder=Join-Path (Join-Path (Join-Path $root 'AI') 'Projects') $identity.Key
    $file=Join-Path $folder 'profile.json'
    Assert-ProjectShellAIPathChain $file
    [pscustomobject]@{Root=$root;Directory=$folder;File=$file;Identity=$identity}
}
function New-ProjectShellAIProfile($Project,[string]$Model,[int]$ContextTokens=2048,[int]$OutputTokens=512,[int]$BatchSize=32,[string]$KeepAlive='5m') {
    $identity=Get-ProjectShellAIProjectIdentity $Project
    $profile=[pscustomobject][ordered]@{
        Version=1;Revision=0;ProjectKind=$identity.Kind;ProjectId=$identity.Id
        Engine='opencode';Model=$Model;ContextTokens=$ContextTokens;OutputTokens=$OutputTokens;BatchSize=$BatchSize
        ParallelRequests=1;LoadedModels=1;KeepAlive=$KeepAlive;CloudFallback=$false
        PermissionMode='read-only';UpdatedUtc=''
    }
    Assert-ProjectShellAIProfile $profile $Project -Draft
    return $profile
}
function Assert-ProjectShellAIProfile($Profile,$Project,[switch]$Draft) {
    $identity=Get-ProjectShellAIProjectIdentity $Project
    $keys=@('Version','Revision','ProjectKind','ProjectId','Engine','Model','ContextTokens','OutputTokens','BatchSize','ParallelRequests','LoadedModels','KeepAlive','CloudFallback','PermissionMode','UpdatedUtc')
    if(-not $Profile -or @($Profile.PSObject.Properties.Name).Count -ne $keys.Count){throw 'Invalid AI profile schema; no overwrite.'}
    foreach($key in $keys){if($null -eq $Profile.PSObject.Properties[$key]){throw ('Missing profile field: '+$key)}}
    if($Profile.Version -ne 1 -or $Profile.ProjectKind -cne $identity.Kind -or $Profile.ProjectId -cne $identity.Id){throw 'AI profile version or identity mismatch.'}
    if($Profile.Engine -cne 'opencode' -or $Profile.CloudFallback -isnot [bool] -or $Profile.CloudFallback -or $Profile.PermissionMode -cne 'read-only'){throw 'Unsupported engine or unsafe policy.'}
    if($Profile.Model -isnot [string] -or $Profile.Model -notmatch '^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}:[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$' -or $Profile.Model -match '(?i)(^|[:.-])cloud($|[:.-])'){throw 'Only explicit local model tags are supported.'}
    foreach($key in @('Version','Revision','ContextTokens','OutputTokens','BatchSize','ParallelRequests','LoadedModels')){
        if($Profile.$key -isnot [int] -and $Profile.$key -isnot [long]){throw ('Invalid numeric field: '+$key)}
    }
    if($Profile.ContextTokens -notin @(2048,4096,8192) -or $Profile.OutputTokens -notin @(256,512,1024,2048) -or $Profile.OutputTokens -gt ($Profile.ContextTokens/2) -or $Profile.BatchSize -notin @(16,32,64) -or $Profile.ParallelRequests -ne 1 -or $Profile.LoadedModels -ne 1 -or $Profile.KeepAlive -notin @('0','5m','15m','30m')){throw 'AI resource settings outside supported limits.'}
    if($Draft){if($Profile.Revision -ne 0 -or $Profile.UpdatedUtc -cne ''){throw 'Invalid draft revision.'}}
    else{
        $date=[datetimeoffset]::MinValue
        if($Profile.Revision -lt 1 -or $Profile.Revision -ge 2147483647 -or $Profile.UpdatedUtc -isnot [string] -or -not [datetimeoffset]::TryParseExact($Profile.UpdatedUtc,'yyyyMMddHHmmss.fffffffZ',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$date)){throw 'Invalid saved revision or timestamp.'}
    }
}
function Read-ProjectShellAIProfile($Project) {
    $loc=Get-ProjectShellAIProfileLocation $Project
    if(-not (Test-Path -LiteralPath $loc.File)){return $null}
    if(-not (Test-Path -LiteralPath $loc.File -PathType Leaf)){throw 'AI profile path is not a file.'}
    if((Get-Item -LiteralPath $loc.File -Force).Length -gt 65536){throw 'AI profile exceeds size limit.'}
    $profile=Get-Content -LiteralPath $loc.File -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    Assert-ProjectShellAIProfile $profile $Project
    return $profile
}
function Save-ProjectShellAIProfile($Project,$Draft,[int]$ExpectedRevision) {
    Assert-ProjectShellAIProfile $Draft $Project -Draft
    if($ExpectedRevision -lt 0){throw 'Invalid expected revision.'}
    $loc=Get-ProjectShellAIProfileLocation $Project
    $null=[IO.Directory]::CreateDirectory($loc.Directory)
    Assert-ProjectShellAIPathChain $loc.Directory
    $lockPath=Join-Path $loc.Directory 'profile.lock'
    Assert-ProjectShellAIPathChain $lockPath
    $lock=$null;$temp=$null
    try {
        $lock=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        Assert-ProjectShellAIPathChain $loc.File
        $old=Read-ProjectShellAIProfile $Project
        $revision=if($old){[int]$old.Revision}else{0}
        if($revision -ne $ExpectedRevision){throw 'AI profile changed in another session. Reopen settings before saving.'}
        if($revision -ge 2147483645){throw 'AI profile revision limit reached.'}
        $saved=$Draft|ConvertTo-Json -Depth 5|ConvertFrom-Json
        $saved.Revision=$revision+1;$saved.UpdatedUtc=[datetimeoffset]::UtcNow.ToString('yyyyMMddHHmmss.fffffffZ',[Globalization.CultureInfo]::InvariantCulture)
        Assert-ProjectShellAIProfile $saved $Project
        $temp=Join-Path $loc.Directory ('profile-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $bytes=[Text.Encoding]::UTF8.GetBytes(($saved|ConvertTo-Json -Depth 5))
        $fs=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try{$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
        Assert-ProjectShellAIPathChain $loc.File
        if($old){$backup=Join-Path $loc.Directory ('profile-revision-'+$revision+'-'+[guid]::NewGuid().ToString('N')+'.bak');[IO.File]::Replace($temp,$loc.File,$backup)}else{[IO.File]::Move($temp,$loc.File)}
        $temp=$null
        return (Read-ProjectShellAIProfile $Project)
    } finally {
        if($temp -and (Test-Path -LiteralPath $temp -PathType Leaf)){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
        if($lock){$lock.Dispose()}
    }
}
function Show-ProjectShellAIProfileMenu($Project) {
    while($true){
        try{$loc=Get-ProjectShellAIProfileLocation $Project;$saved=Read-ProjectShellAIProfile $Project}
        catch{Write-Host $_.Exception.Message -ForegroundColor Yellow;return}
        Write-Host ('PROJECT AI SETTINGS | '+$Project.Name) -ForegroundColor Cyan
        Write-Host ('Profile location: '+$loc.File)
        if($saved){$saved|Format-List|Out-Host}else{Write-Host 'Not configured. No project AI profile has been written.'}
        Write-Host '  1. Review and save a local model/resource profile'
        Write-Host '  0. Back'
        $choice=(Read-Host 'Number').Trim()
        if($choice -eq '0'){return};if($choice -ne '1'){continue}
        $d=Get-ProjectShellOpenCodeDiscovery;$state=Get-ProjectShellLocalOllamaState
        if(-not $state.Reachable){Write-Host 'Ollama not reachable; installed model list cannot be verified. No profile changed.';continue}
        $h=Get-ProjectShellAIHardware;$r=Get-ProjectShellAIRecommendation $h $state.Installed
        $r|Format-List|Out-Host
        $models=@($state.Installed|Where-Object {$_ -match '^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}:[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$' -and $_ -notmatch '(?i)(^|[:.-])cloud($|[:.-])'})
        if(-not $models.Count){Write-Host 'No eligible installed local model tags.';continue}
        for($i=0;$i -lt $models.Count;$i++){Write-Host ('  '+($i+1)+'. '+$models[$i])}
        $n=0;if(-not [int]::TryParse((Read-Host 'Model number (0 cancels)'),[ref]$n) -or $n -lt 1 -or $n -gt $models.Count){continue}
        $context=[int]$r.ContextTokens
        $typed=(Read-Host ('Context tokens [recommended '+$context+']; 2048, 4096 or 8192')).Trim()
        if($typed -and (-not [int]::TryParse($typed,[ref]$context) -or $context -notin @(2048,4096,8192))){Write-Host 'Invalid context';continue}
        if($context -gt $r.ContextTokens){Write-Host 'Above current hardware recommendation; use the suggested context or reassess resources.' -ForegroundColor Yellow;continue}
        $draft=New-ProjectShellAIProfile $Project $models[$n-1] $context 512 32 '5m'
        $draft|Format-List|Out-Host
        Write-Host 'Saved settings are not a benchmark result or launch authorization. Permissions remain read-only; no engine is launched.' -ForegroundColor Cyan
        if((Read-Host 'Save this profile? [y/N]') -notmatch '^(y|yes)$'){continue}
        $risk=Get-ProjectShellAIStorageRisk ([pscustomobject]@{Path=$loc.Root}) $d
        if($risk.BlockBenchmark){Write-Host 'Recent relevant drive errors detected. Back up and investigate storage before saving; no profile changed.' -ForegroundColor Yellow;continue}
        try{
            $rev=if($saved){[int]$saved.Revision}else{0}
            Save-ProjectShellAIProfile $Project $draft $rev|Format-List|Out-Host
            Write-Host 'Project AI settings saved.' -ForegroundColor Green
        }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
    }
}


# A12: persistent engine-independent context, separate from engine session databases.
function Get-ProjectShellAIContextLocation($Project) {
    $loc=Get-ProjectShellAIProfileLocation $Project
    $folder=Join-Path $loc.Directory 'Context'
    $file=Join-Path $folder 'context.json'
    Assert-ProjectShellAIPathChain $file
    [pscustomobject]@{Root=$loc.Root;Directory=$folder;File=$file;Identity=$loc.Identity}
}
function Get-ProjectShellAIContextUtc {
    [datetimeoffset]::UtcNow.ToString('yyyyMMddHHmmss.fffffffZ',[Globalization.CultureInfo]::InvariantCulture)
}
function Test-ProjectShellAIContextUtc([string]$Value) {
    $parsed=[datetimeoffset]::MinValue
    [datetimeoffset]::TryParseExact($Value,'yyyyMMddHHmmss.fffffffZ',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)
}
function Assert-ProjectShellAIContextText($Value,[int]$Limit,[string]$Field) {
    if($Value -isnot [string] -or $Value.Length -gt $Limit -or $Value -match '[\x00-\x08\x0B\x0C\x0E-\x1F]'){throw ('Invalid or oversized context field: '+$Field)}
}
function Assert-ProjectShellAIContext($Context,$Project) {
    $identity=Get-ProjectShellAIProjectIdentity $Project
    $keys=@('Version','Revision','ProjectKind','ProjectId','Summary','CurrentTask','NextSteps','UpdatedUtc','History')
    $names=@($Context.PSObject.Properties|ForEach-Object {$_.Name})
    if(-not $Context -or $names.Count -ne $keys.Count){throw 'Invalid context schema; no overwrite.'}
    foreach($key in $keys){if($names -cnotcontains $key){throw ('Missing context field: '+$key)}}
    if($Context.Version -isnot [int] -and $Context.Version -isnot [long]){throw 'Invalid context version type.'}
    if($Context.Version -ne 1 -or $Context.ProjectKind -cne $identity.Kind -or $Context.ProjectId -cne $identity.Id){throw 'Context identity or version mismatch.'}
    if(($Context.Revision -isnot [int] -and $Context.Revision -isnot [long]) -or $Context.Revision -lt 1 -or $Context.Revision -ge 2147483647){throw 'Invalid context revision.'}
    Assert-ProjectShellAIContextText $Context.Summary 16000 'Summary'
    Assert-ProjectShellAIContextText $Context.CurrentTask 4000 'CurrentTask'
    Assert-ProjectShellAIContextText $Context.NextSteps 8000 'NextSteps'
    if(-not (Test-ProjectShellAIContextUtc $Context.UpdatedUtc)){throw 'Invalid context timestamp.'}
    if($Context.History -isnot [array] -or $Context.History.Count -lt 1 -or $Context.History.Count -gt 500){throw 'Invalid context history count.'}
    $seen=@{}
    foreach($entry in $Context.History){
        $fields=@($entry.PSObject.Properties|ForEach-Object {$_.Name})
        if($fields.Count -ne 3 -or $fields -cnotcontains 'Id' -or $fields -cnotcontains 'Utc' -or $fields -cnotcontains 'Note'){throw 'Invalid history entry schema.'}
        $id=[guid]::Empty
        if(-not [guid]::TryParse([string]$entry.Id,[ref]$id) -or $id -eq [guid]::Empty -or $seen.ContainsKey($id.ToString('D'))){throw 'Invalid or duplicate history entry ID.'}
        $seen[$id.ToString('D')]=$true
        if(-not (Test-ProjectShellAIContextUtc $entry.Utc)){throw 'Invalid history timestamp.'}
        Assert-ProjectShellAIContextText $entry.Note 4000 'History note'
        if([string]::IsNullOrWhiteSpace($entry.Note)){throw 'Empty history note.'}
    }
}
function Read-ProjectShellAIContext($Project) {
    $loc=Get-ProjectShellAIContextLocation $Project
    if(-not (Test-Path -LiteralPath $loc.File)){return $null}
    if(-not (Test-Path -LiteralPath $loc.File -PathType Leaf)){throw 'Context path is not a file.'}
    if((Get-Item -LiteralPath $loc.File -Force).Length -gt 4194304){throw 'Context file exceeds size limit.'}
    $obj=Get-Content -LiteralPath $loc.File -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    Assert-ProjectShellAIContext $obj $Project
    return $obj
}
function Save-ProjectShellAIContext($Project,[string]$Summary,[string]$CurrentTask,[string]$NextSteps,[string]$HistoryNote,[int]$ExpectedRevision,[object[]]$ImportedHistory=@()) {
    Assert-ProjectShellAIPortableHistory @($ImportedHistory)
    if($ImportedHistory.Count -and $ExpectedRevision -ne 0){throw 'Imported notes require a new context.'}
    Assert-ProjectShellAIContextText $Summary 16000 'Summary'
    Assert-ProjectShellAIContextText $CurrentTask 4000 'CurrentTask'
    Assert-ProjectShellAIContextText $NextSteps 8000 'NextSteps'
    Assert-ProjectShellAIContextText $HistoryNote 4000 'History note'
    if([string]::IsNullOrWhiteSpace($HistoryNote) -or $ExpectedRevision -lt 0){throw 'A history note and valid expected revision are required.'}
    $loc=Get-ProjectShellAIContextLocation $Project
    $null=[IO.Directory]::CreateDirectory($loc.Directory)
    Assert-ProjectShellAIPathChain $loc.Directory
    $lockPath=Join-Path $loc.Directory 'context.lock'
    Assert-ProjectShellAIPathChain $lockPath
    $lock=$null;$temp=$null
    try{
        $lock=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
        $old=Read-ProjectShellAIContext $Project
        $revision=if($old){[int]$old.Revision}else{0}
        if($revision -ne $ExpectedRevision){throw 'Context changed in another session; reopen before saving.'}
        if($revision -ge 2147483645){throw 'Context revision limit reached.'}
        $history=@()
        if($old){$history=@($old.History)}
        if($history.Count -ge 500){throw 'History limit reached. No entries removed; archive support required before further updates.'}
        $now=Get-ProjectShellAIContextUtc
        foreach($importedNote in $ImportedHistory){$history+=@([pscustomobject]@{Id=[guid]::NewGuid().ToString('D');Utc=$importedNote.Utc;Note=$importedNote.Note})}
        $history+=@([pscustomobject]@{Id=[guid]::NewGuid().ToString('D');Utc=$now;Note=$HistoryNote})
        $obj=[pscustomobject][ordered]@{
            Version=1;Revision=$revision+1;ProjectKind=$loc.Identity.Kind;ProjectId=$loc.Identity.Id
            Summary=$Summary;CurrentTask=$CurrentTask;NextSteps=$NextSteps;UpdatedUtc=$now;History=@($history)
        }
        Assert-ProjectShellAIContext $obj $Project
        $temp=Join-Path $loc.Directory ('context-'+[guid]::NewGuid().ToString('N')+'.tmp')
        $bytes=[Text.Encoding]::UTF8.GetBytes(($obj|ConvertTo-Json -Depth 8))
        if($bytes.Length -gt 4194304){throw 'Context size limit reached; no entries removed.'}
        $fs=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try{$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
        Assert-ProjectShellAIPathChain $loc.File
        if($old){
            $backup=Join-Path $loc.Directory ('context-revision-'+$revision+'-'+[guid]::NewGuid().ToString('N')+'.bak')
            [IO.File]::Replace($temp,$loc.File,$backup)
        }else{[IO.File]::Move($temp,$loc.File)}
        $temp=$null
        return (Read-ProjectShellAIContext $Project)
    }finally{
        if($temp -and (Test-Path -LiteralPath $temp -PathType Leaf)){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
        if($lock){$lock.Dispose()}
    }
}
function Format-ProjectShellAIContextHandoff($Context,[int]$HistoryCount=10) {
    if(-not $Context){return 'No shared project context saved.'}
    if($HistoryCount -lt 0 -or $HistoryCount -gt 50){throw 'Handoff history count must be 0 to 50.'}
    $lines=@('PROJECT DEVELOPMENT CONTEXT','','Summary:',[string]$Context.Summary,'','Current task:',[string]$Context.CurrentTask,'','Next steps:',[string]$Context.NextSteps)
    if($HistoryCount -gt 0){
        $lines+=@('','Recent development notes (user-recorded; not verified test results):')
        foreach($entry in @($Context.History|Select-Object -Last $HistoryCount)){$lines+=@('['+[string]$entry.Utc+'] '+[string]$entry.Note)}
    }
    $lines -join [Environment]::NewLine
}
function Read-ProjectShellAIContextField([string]$Label,[string]$Current) {
    Write-Host ($Label+':')
    if($Current){Write-Host $Current}
    Write-Host 'Enter = keep; type CLEAR to empty; otherwise type replacement text.'
    $value=Read-Host 'Value'
    if($value -ceq 'CLEAR'){return ''}
    if($value -eq ''){return $Current}
    return $value
}
function Show-ProjectShellAIContextMenu($Project) {
    while($true){
        try{$loc=Get-ProjectShellAIContextLocation $Project;$ctx=Read-ProjectShellAIContext $Project}
        catch{Write-Host $_.Exception.Message -ForegroundColor Yellow;return}
        Write-Host ('SHARED PROJECT CONTEXT | '+$Project.Name) -ForegroundColor Cyan
        Write-Host ('Context file: '+$loc.File)
        if($ctx){Write-Host ('Revision '+$ctx.Revision+' | '+$ctx.History.Count+' history entries')}else{Write-Host 'No context saved.'}
        Write-Host '  1. View current context and recent history'
        Write-Host '  2. Edit summary, task and next steps'
        Write-Host '  3. Append development history note'
        Write-Host '  4. Show text handoff for manual copy'
        Write-Host '  5. View all recorded history'
        Write-Host '  0. Back'
        $choice=(Read-Host 'Number').Trim()
        if($choice -eq '0'){return}
        if($choice -in @('1','4')){
            Write-Host 'Review carefully before sharing; never include credentials or secrets. Nothing is sent to an engine automatically.'
            Write-Host (Format-ProjectShellAIContextHandoff $ctx 10)
            $null=Read-Host 'Press Enter to return';continue
        }
        if($choice -eq '5'){
            if($ctx){$ctx.History|Select-Object Utc,Note|Format-List|Out-Host}else{Write-Host 'No history.'}
            $null=Read-Host 'Press Enter to return';continue
        }
        if($choice -notin @('2','3')){continue}
        $summary=if($ctx){[string]$ctx.Summary}else{''}
        $task=if($ctx){[string]$ctx.CurrentTask}else{''}
        $next=if($ctx){[string]$ctx.NextSteps}else{''}
        if($choice -eq '2'){
            $summary=Read-ProjectShellAIContextField 'Summary' $summary
            $task=Read-ProjectShellAIContextField 'Current task' $task
            $next=Read-ProjectShellAIContextField 'Next steps' $next
        }
        Write-Host 'Enter a factual development note. Do not enter API keys, passwords, tokens, or private material you cannot share.'
        $note=Read-Host 'History note (blank cancels)'
        if([string]::IsNullOrWhiteSpace($note)){continue}
        if((Read-Host 'Save the context and history revision? [y/N]') -notmatch '^(y|yes)$'){continue}
        $risk=Get-ProjectShellAIStorageRisk ([pscustomobject]@{Path=$loc.Root}) (Get-ProjectShellOpenCodeDiscovery)
        if($risk.BlockBenchmark){Write-Host 'Recent relevant storage errors; investigate and back up important data before saving.' -ForegroundColor Yellow;continue}
        try{
            $revision=if($ctx){[int]$ctx.Revision}else{0}
            $saved=Save-ProjectShellAIContext $Project $summary $task $next $note $revision
            Write-Host ('Saved shared context revision '+$saved.Revision) -ForegroundColor Green
        }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
    }
}


# A13: portable collaboration is an explicit, reviewed data transfer, not an engine/session clone.
function Assert-ProjectShellAIPortableKeys($Object,[string[]]$Keys,[string]$Label) {
    if($null -eq $Object -or $Object -is [array]){throw ('Invalid portable '+$Label+' object.')}
    $names=@($Object.PSObject.Properties|ForEach-Object {$_.Name})
    if($names.Count -ne $Keys.Count){throw ('Unexpected portable '+$Label+' fields.')}
    foreach($key in $Keys){if($names -cnotcontains $key){throw ('Missing portable '+$Label+' field: '+$key)}}
}
function Assert-ProjectShellAIPortableHistory($Entries) {
    if($Entries -isnot [array] -or $Entries.Count -gt 10){throw 'Portable history must contain at most ten notes.'}
    foreach($entry in $Entries){
        Assert-ProjectShellAIPortableKeys $entry @('Utc','Note') 'history'
        if($entry.Utc -isnot [string] -or -not (Test-ProjectShellAIContextUtc $entry.Utc)){throw 'Invalid portable note timestamp.'}
        Assert-ProjectShellAIContextText $entry.Note 4000 'Portable history note'
        if([string]::IsNullOrWhiteSpace($entry.Note)){throw 'Empty portable history note.'}
    }
}
function Assert-ProjectShellAIPortableProfile($Bundle) {
    Assert-ProjectShellAIPortableKeys $Bundle @('Format','Version','ProjectLabel','CreatedUtc','Intent','Context') 'bundle'
    if($Bundle.Format -cne 'ProjectShell.Collaboration' -or ($Bundle.Version -isnot [int] -and $Bundle.Version -isnot [long]) -or $Bundle.Version -ne 1){throw 'Unsupported collaboration profile format/version.'}
    Assert-ProjectShellAIContextText $Bundle.ProjectLabel 128 'Project label'
    if([string]::IsNullOrWhiteSpace($Bundle.ProjectLabel)){throw 'Empty project label.'}
    if($Bundle.CreatedUtc -isnot [string] -or -not (Test-ProjectShellAIContextUtc $Bundle.CreatedUtc)){throw 'Invalid portable creation timestamp.'}
    Assert-ProjectShellAIPortableKeys $Bundle.Context @('Summary','CurrentTask','NextSteps','History') 'context'
    Assert-ProjectShellAIContextText $Bundle.Context.Summary 16000 'Summary'
    Assert-ProjectShellAIContextText $Bundle.Context.CurrentTask 4000 'CurrentTask'
    Assert-ProjectShellAIContextText $Bundle.Context.NextSteps 8000 'NextSteps'
    Assert-ProjectShellAIPortableHistory $Bundle.Context.History
    if($null -ne $Bundle.Intent){
        $intent=$Bundle.Intent
        Assert-ProjectShellAIPortableKeys $intent @('Engine','Model','ContextTokens','OutputTokens','BatchSize','KeepAlive','PermissionMode','CloudFallback') 'intent'
        if($intent.Engine -cne 'opencode' -or $intent.PermissionMode -cne 'read-only' -or $intent.CloudFallback -isnot [bool] -or $intent.CloudFallback){throw 'Unsafe or unsupported portable engine intent.'}
        foreach($key in @('ContextTokens','OutputTokens','BatchSize')){
            if($intent.$key -isnot [int] -and $intent.$key -isnot [long]){throw ('Invalid portable numeric field: '+$key)}
        }
        if($intent.Model -isnot [string] -or $intent.KeepAlive -isnot [string]){throw 'Invalid portable model settings.'}
        $dummy=[pscustomobject]@{Kind='Workspace';Id=[guid]::NewGuid().ToString('D')}
        # Reuse the profile field validation; this creates an in-memory draft only.
        $null=New-ProjectShellAIProfile $dummy $intent.Model $intent.ContextTokens $intent.OutputTokens $intent.BatchSize $intent.KeepAlive
    }
}
function New-ProjectShellAIPortableProfile($Project,[string]$Label,[int]$HistoryCount=0,[switch]$IncludeIntent) {
    if($HistoryCount -lt 0 -or $HistoryCount -gt 10){throw 'Choose zero to ten recent notes.'}
    $ctx=Read-ProjectShellAIContext $Project
    if(-not $ctx){throw 'Save shared project context before exporting a collaboration profile.'}
    $intent=$null
    if($IncludeIntent){
        $local=Read-ProjectShellAIProfile $Project
        if($local){
            $intent=[pscustomobject][ordered]@{Engine=$local.Engine;Model=$local.Model;ContextTokens=$local.ContextTokens;OutputTokens=$local.OutputTokens;BatchSize=$local.BatchSize;KeepAlive=$local.KeepAlive;PermissionMode='read-only';CloudFallback=$false}
        }
    }
    $notes=@()
    if($HistoryCount -gt 0){
        $notes=@($ctx.History|Select-Object -Last $HistoryCount|ForEach-Object {[pscustomobject]@{Utc=$_.Utc;Note=$_.Note}})
    }
    $bundle=[pscustomobject][ordered]@{Format='ProjectShell.Collaboration';Version=1;ProjectLabel=$Label;CreatedUtc=(Get-ProjectShellAIContextUtc);Intent=$intent;Context=[pscustomobject][ordered]@{Summary=$ctx.Summary;CurrentTask=$ctx.CurrentTask;NextSteps=$ctx.NextSteps;History=$notes}}
    Assert-ProjectShellAIPortableProfile $bundle
    return $bundle
}
function Write-ProjectShellAIPortableProfile($Project,$Bundle) {
    Assert-ProjectShellAIPortableProfile $Bundle
    $loc=Get-ProjectShellAIProfileLocation $Project
    $folder=Join-Path $loc.Directory 'Collaboration'
    Assert-ProjectShellAIPathChain $folder
    $null=[IO.Directory]::CreateDirectory($folder)
    Assert-ProjectShellAIPathChain $folder
    $id=[guid]::NewGuid().ToString('N')
    $file=Join-Path $folder ('Collaboration-'+$id+'.json')
    $temp=Join-Path $folder ('Collaboration-'+$id+'.tmp')
    $bytes=[Text.Encoding]::UTF8.GetBytes(($Bundle|ConvertTo-Json -Depth 10))
    if($bytes.Length -gt 262144){throw 'Portable profile exceeds size limit.'}
    try{
        $fs=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try{$fs.Write($bytes,0,$bytes.Length);$fs.Flush($true)}finally{$fs.Dispose()}
        Assert-ProjectShellAIPathChain $file
        [IO.File]::Move($temp,$file)
        $temp=$null
        return $file
    }finally{if($temp -and (Test-Path -LiteralPath $temp -PathType Leaf)){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}}
}
function Read-ProjectShellAIPortableProfile([string]$Path) {
    if($Path -notmatch '^[A-Za-z]:[\\/]'){throw 'Select an explicit local JSON file path.'}
    $full=[IO.Path]::GetFullPath($Path)
    if([IO.Path]::GetExtension($full) -ine '.json' -or -not (Test-Path -LiteralPath $full -PathType Leaf)){throw 'Expected an existing JSON file.'}
    Assert-ProjectShellAIPathChain $full
    if((Get-Item -LiteralPath $full -Force).Length -gt 262144){throw 'Portable profile exceeds size limit.'}
    $bundle=Get-Content -LiteralPath $full -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    Assert-ProjectShellAIPortableProfile $bundle
    return $bundle
}
function Import-ProjectShellAIPortableContext($Project,$Bundle) {
    Assert-ProjectShellAIPortableProfile $Bundle
    if(Read-ProjectShellAIContext $Project){throw 'Target already has shared context. No automatic overwrite or merge; use handoff review/manual notes.'}
    $note='Imported reviewed collaboration context from label: '+$Bundle.ProjectLabel+'. Imported history is supplied by a collaborator, not independently verified.'
    if($null -ne $Bundle.Intent){
        $i=$Bundle.Intent
        $note+=' Suggested settings only (not activated): '+$i.Engine+'/'+$i.Model+', context '+$i.ContextTokens+', output '+$i.OutputTokens+', batch '+$i.BatchSize+', keep-alive '+$i.KeepAlive+', read-only, cloud disabled.'
    }
    # Expected revision zero is rechecked under the context lock. One atomic write.
    Save-ProjectShellAIContext $Project $Bundle.Context.Summary $Bundle.Context.CurrentTask $Bundle.Context.NextSteps $note 0 -ImportedHistory @($Bundle.Context.History)
}
function Show-ProjectShellAIPortableReview($Bundle) {
    # Display every exported/imported field, no automated transfer.
    Write-Host 'PORTABLE REVIEW | User-supplied text may contain private information. Remove secrets and machine paths before sharing.' -ForegroundColor Yellow
    Write-Host ($Bundle|ConvertTo-Json -Depth 10)
}
function Show-ProjectShellAIPortableMenu($Project) {
    while($true){
        Write-Host ('PORTABLE COLLABORATION | '+$Project.Name) -ForegroundColor Cyan
        Write-Host '  1. Create and review an export'
        Write-Host '  2. Read and review an imported JSON file'
        Write-Host '  3. Review and import into this project (empty context only)'
        Write-Host '  0. Back'
        $choice=(Read-Host 'Number').Trim()
        if($choice -eq '0'){return}
        try{
            if($choice -eq '1'){
                $label=(Read-Host 'Shareable project label (blank cancels)').Trim()
                if(-not $label){continue}
                $count=0
                $typed=(Read-Host 'Recent history notes to include (0-10; default 0)').Trim()
                if($typed -and (-not [int]::TryParse($typed,[ref]$count) -or $count -lt 0 -or $count -gt 10)){Write-Host 'Invalid history count.';continue}
                $intent=(Read-Host 'Include suggested local model/resource settings? [y/N]') -match '^(y|yes)$'
                $bundle=New-ProjectShellAIPortableProfile $Project $label $count -IncludeIntent:$intent
                Show-ProjectShellAIPortableReview $bundle
                if((Read-Host 'Type EXPORT to save reviewed JSON, or anything else to cancel') -cne 'EXPORT'){continue}
                $root=Get-ProjectShellAIDataRoot
                $risk=Get-ProjectShellAIStorageRisk ([pscustomobject]@{Path=$root}) (Get-ProjectShellOpenCodeDiscovery)
                if($risk.BlockBenchmark){Write-Host 'Recent relevant storage errors: export deferred.' -ForegroundColor Yellow;continue}
                $file=Write-ProjectShellAIPortableProfile $Project $bundle
                Write-Host ('Saved portable JSON: '+$file) -ForegroundColor Green
                Write-Host 'Manually share the file only after reviewing it. No network transfer was made.'
            }elseif($choice -in @('2','3')){
                $path=(Read-Host 'Local collaboration JSON path (blank cancels)').Trim().Trim('"')
                if(-not $path){continue}
                $bundle=Read-ProjectShellAIPortableProfile $path
                Show-ProjectShellAIPortableReview $bundle
                if($choice -eq '2'){$null=Read-Host 'Press Enter to return';continue}
                Write-Host ('Import target: '+$Project.Name+'; context only. No engine settings, files, credentials or sessions will be imported.')
                if((Read-Host 'Type IMPORT to save reviewed context, or anything else to cancel') -cne 'IMPORT'){continue}
                $root=Get-ProjectShellAIDataRoot
                $risk=Get-ProjectShellAIStorageRisk ([pscustomobject]@{Path=$root}) (Get-ProjectShellOpenCodeDiscovery)
                if($risk.BlockBenchmark){Write-Host 'Recent relevant storage errors: import deferred.' -ForegroundColor Yellow;continue}
                $saved=Import-ProjectShellAIPortableContext $Project $bundle
                Write-Host ('Imported context revision '+$saved.Revision+'. Review suggested settings separately on this machine.') -ForegroundColor Green
            }
        }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
    }
}
