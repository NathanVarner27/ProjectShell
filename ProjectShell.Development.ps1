# A23A: independent Development Workspace Builder. Read-only metadata inventory.
# No AI, package manager, build, file-content access, merging, copying or deletion.
function Test-PSDevelopmentExcludedName([string]$Name,[bool]$Directory){
    if($Name -match '^(?i:\.env(?:\..*)?|credentials(?:\..*)?|secrets?(?:\..*)?|tokens?(?:\..*)?|auth(?:\..*)?|id_rsa(?:\..*)?|id_ed25519(?:\..*)?)$' -or $Name -match '(?i)\.(pem|key|pfx|p12|kdbx|suo)$'){return 'SENSITIVE_REVIEW'}
    if($Directory -and $Name -in @('.git','.hg','.svn','.venv','venv','env','node_modules','__pycache__','.pytest_cache','.mypy_cache','.ruff_cache','.vs','.idea','.cache','.tox','build','dist','out','obj','bin','AppData','Windows','Program Files','Program Files (x86)','System Volume Information','$RECYCLE.BIN')){return 'GENERATED_OR_SYSTEM_REVIEW'}
    if(-not $Directory -and $Name -match '(?i)\.(pyc|pyo|log|tmp|bak|obj|dll|exe|msi|msix|zip|7z|rar)$'){return 'ARTIFACT_REVIEW'}
    return ''
}
function Get-PSDevelopmentFileKind([string]$Relative){
    $name=[IO.Path]::GetFileName($Relative)
    if($name -match '^(?i:pyproject\.toml|requirements(?:[-_.].*)?\.txt|Pipfile(?:\.lock)?|poetry\.lock|uv\.lock|package\.json|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|Cargo\.toml|Cargo\.lock|go\.mod|go\.sum|pom\.xml|build\.gradle(?:\.kts)?|gradle\.properties|CMakeLists\.txt|Makefile|Dockerfile|setup\.py|setup\.cfg|.*\.sln|.*\.(?:csproj|vcxproj|fsproj))$'){return 'BUILD_OR_DEPENDENCY_MARKER'}
    if($Relative -match '(^|[\\/])tests?([\\/]|$)' -or $name -match '(?i)^(test_.*|.*[._-]test)\.(py|ps1|js|ts|cs|rs|go|java)$'){return 'TEST_CANDIDATE'}
    if($name -match '(?i)^(main|__main__|app|index|cli|program|launch|start)(\.[A-Za-z0-9_-]+)?$'){return 'ENTRY_CANDIDATE'}
    if($name -match '(?i)^(README|LICENSE|NOTICE|CHANGELOG|CONTRIBUTING|AGENTS)(\.|$)' -or $Relative -match '(^|[\\/])docs?([\\/]|$)' -or $name -match '(?i)\.(md|rst|adoc)$'){return 'DOCUMENTATION_CANDIDATE'}
    if($name -match '(?i)\.(py|ps1|psm1|psd1|js|jsx|ts|tsx|html|css|scss|c|cc|cpp|h|hpp|cs|fs|java|kt|rs|go|rb|php|sh|bat|cmd|sql|lua|swift|xml|json|yaml|yml|toml|ini|cfg|txt|ui|qml)$'){return 'SOURCE_CANDIDATE'}
    return 'OTHER_REVIEW'
}
function Resolve-PSDevelopmentRoot([string]$Path){
    if(-not $Path -or $Path -notmatch '^[A-Za-z]:[\\/].+' -or $Path.StartsWith('\\')){throw 'Choose an explicit absolute local folder, not a whole drive.'}
    $full=[IO.Path]::GetFullPath($Path).TrimEnd('\')
    if([IO.Path]::GetPathRoot($full).TrimEnd('\') -ieq $full){throw 'Whole drives cannot be inventoried.'}
    if($full -match '(?i)(^|\\)(AppData|Windows|Program Files(?: \(x86\))?|System Volume Information|\$RECYCLE\.BIN|\.git|node_modules|\.venv)(\\|$)'){throw 'System, cache or sensitive root refused.'}
    foreach($legacy in @($env:APPDATA,$env:LOCALAPPDATA)){
        if($legacy){$parent=[IO.Path]::GetFullPath($legacy).TrimEnd('\');if($full -ieq $parent -or $full.StartsWith($parent+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'AppData refused.'}}
    }
    $d=[IO.DirectoryInfo]::new($full)
    if(-not $d.Exists){throw 'Selected folder not found.'}
    $cursor=$d
    while($cursor){if(($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Linked root/ancestor refused.'};$cursor=$cursor.Parent}
    return $full
}
function Assert-PSDevelopmentReadStorage([string[]]$Roots){
    # Separate from AI: metadata-only safety check, no disk repair or file read.
    foreach($drive in @($Roots|ForEach-Object {[IO.Path]::GetPathRoot($_).Substring(0,1)}|Sort-Object -Unique)){
        $mapping=@(Get-Partition -DriveLetter $drive -ErrorAction Stop)
        if($mapping.Count -ne 1 -or $null -eq $mapping[0].DiskNumber){throw 'Disk mapping unavailable.'}
        $disk=@(Get-Disk -Number $mapping[0].DiskNumber -ErrorAction Stop)
        if($disk.Count -ne 1 -or $disk[0].HealthStatus -ne 'Healthy' -or $disk[0].OperationalStatus -notcontains 'Online'){throw 'Selected storage is not healthy and online.'}
    }
    foreach($filter in @(
      @{LogName='System';ProviderName='disk';Id=7,11,51,153,157;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='Microsoft-Windows-Ntfs';Id=55,140;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='UASPStor';Id=129;StartTime=(Get-Date).AddMinutes(-30)}
    )){
        try{$events=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 1 -ErrorAction Stop)}
        catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){throw};$events=@()}
        if($events.Count){throw 'Recent storage events; inventory postponed.'}
    }
}
function Find-PSDevelopmentCandidateFolders([string]$Root,[int]$MaxDepth=3,[int]$MaxEntries=3000){
    if($MaxDepth -lt 0 -or $MaxDepth -gt 3 -or $MaxEntries -lt 1 -or $MaxEntries -gt 3000){throw 'Candidate search bounds exceeded.'}
    $root=Resolve-PSDevelopmentRoot $Root
    $q=New-Object 'System.Collections.Generic.Queue[object]'
    $q.Enqueue([pscustomobject]@{Path=$root;Depth=0})
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $rows=@();$count=0;$errors=0;$limited=$false
    while($q.Count -gt 0 -and -not $limited){
        $node=$q.Dequeue();$markers=@()
        try{
            foreach($item in ([IO.DirectoryInfo]::new($node.Path)).EnumerateFileSystemInfos()){
                if($count -ge $MaxEntries -or $watch.Elapsed.TotalSeconds -ge 10){$limited=$true;break}
                $count++
                if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){continue}
                $dir=($item.Attributes -band [IO.FileAttributes]::Directory) -ne 0
                if($dir -and $item.Name -ieq '.git'){$markers+='Git marker';continue}
                if(Test-PSDevelopmentExcludedName $item.Name $dir){continue}
                if($dir){if($node.Depth -lt $MaxDepth){$q.Enqueue([pscustomobject]@{Path=$item.FullName;Depth=$node.Depth+1})}}
                elseif((Get-PSDevelopmentFileKind $item.Name) -eq 'BUILD_OR_DEPENDENCY_MARKER'){$markers+=$item.Name}
            }
        }catch{$errors++}
        if($markers.Count){$rows+=[pscustomobject]@{Path=$node.Path;Markers=(@($markers|Sort-Object -Unique)-join ', ');Identity='UNVERIFIED_CANDIDATE'}}
    }
    [pscustomobject]@{Root=$root;Candidates=@($rows);EntriesExamined=$count;Limited=$limited;Errors=$errors;ContentsRead=$false;DepthLimit=$MaxDepth;Note='Folder markers indicate candidates, never proof they belong to the same project.'}
}
function Get-PSDevelopmentInventory($Roots,[int]$MaxEntries=10000,[int]$MaxDepth=8){
    if(@($Roots).Count -lt 1 -or @($Roots).Count -gt 8 -or $MaxEntries -lt 1 -or $MaxEntries -gt 10000 -or $MaxDepth -lt 0 -or $MaxDepth -gt 8){throw 'Choose 1-8 roots within inventory limits.'}
    $q=New-Object 'System.Collections.Generic.Queue[object]'
    $known=@{}
    $selected=@()
    foreach($r in $Roots){
        if($r.Role -cnotin @('development','testing','release','unknown')){throw 'Unknown source role.'}
        $path=Resolve-PSDevelopmentRoot ([string]$r.Path)
        foreach($prior in $selected){if($path -ieq $prior.Path -or $path.StartsWith($prior.Path+'\',[StringComparison]::OrdinalIgnoreCase) -or $prior.Path.StartsWith($path+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Duplicate or nested roots; select independent roots.'}}
        $id=($selected.Count+1);$selected+=[pscustomobject]@{Id=$id;Path=$path;Role=$r.Role}
        $q.Enqueue([pscustomobject]@{RootId=$id;Root=$path;Path=$path;Depth=0;Role=$r.Role})
    }
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $files=New-Object 'System.Collections.Generic.List[object]'
    $counts=@{SENSITIVE_REVIEW=0;GENERATED_OR_SYSTEM_REVIEW=0;ARTIFACT_REVIEW=0;LINKED=0;OTHER_REVIEW=0}
    $errors=0;$examined=0;$limited=$false;$depthLimited=$false
    while($q.Count -gt 0 -and -not $limited){
        $node=$q.Dequeue()
        try{
            foreach($item in ([IO.DirectoryInfo]::new($node.Path)).EnumerateFileSystemInfos()){
                if($examined -ge $MaxEntries -or $watch.Elapsed.TotalSeconds -ge 15){$limited=$true;break}
                $examined++
                if(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){$counts.LINKED++;continue}
                $dir=($item.Attributes -band [IO.FileAttributes]::Directory) -ne 0
                $reason=Test-PSDevelopmentExcludedName $item.Name $dir
                if($reason){$counts[$reason]++;continue}
                if($dir){
                    if($node.Depth -ge $MaxDepth){$depthLimited=$true;continue}
                    $q.Enqueue([pscustomobject]@{RootId=$node.RootId;Root=$node.Root;Path=$item.FullName;Depth=$node.Depth+1;Role=$node.Role});continue
                }
                $relative=$item.FullName.Substring($node.Root.Length+1)
                $kind=Get-PSDevelopmentFileKind $relative
                if($kind -eq 'OTHER_REVIEW'){$counts.OTHER_REVIEW++}
                $files.Add([pscustomobject]@{RootId=$node.RootId;Role=$node.Role;Relative=$relative;Length=[long]$item.Length;LastWriteUtc=$item.LastWriteTimeUtc.ToString('o');Kind=$kind;SHA256=$null})
            }
        }catch{$errors++}
    }
    $state=if($limited -or $depthLimited -or $errors){'PARTIAL'}else{'COMPLETE_SELECTED_SCOPE'}
    [pscustomobject]@{Roots=@($selected);Files=@($files.ToArray());Examined=$examined;Excluded=$counts;Errors=$errors;State=$state;Limited=$limited;DepthLimited=$depthLimited;ContentsRead=$false;CopyAuthorized=$false;ScopeVerified=$false}
}
function Get-PSDevelopmentOverlap($Files){
    foreach($g in @($Files|Group-Object {$_.Relative.ToUpperInvariant()}|Where-Object Count -gt 1)){
        $members=@($g.Group)
        $lengths=@($members|Select-Object -ExpandProperty Length -Unique)
        $status=if($lengths.Count -gt 1){'SIZE_CONFLICT'}else{'SAME_LENGTH_NEEDS_HASH'}
        [pscustomobject]@{Relative=$members[0].Relative;Occurrences=$members.Count;Roots=(@($members.RootId)-join ',');Status=$status;Resolved=$false}
    }
}
function Get-PSDevelopmentReadiness($Evidence){
    $defs=@(
      @{Key='Inventory';Label='Selected-root inventory';Weight=10},
      @{Key='SourceScope';Label='Source completeness reviewed';Weight=10},
      @{Key='Conflicts';Label='File conflicts resolved';Weight=15},
      @{Key='EntryPoint';Label='Launch entry verified';Weight=15},
      @{Key='Dependencies';Label='Required dependencies verified';Weight=15},
      @{Key='Build';Label='Build or compile verified';Weight=15},
      @{Key='Tests';Label='Tests verified';Weight=15},
      @{Key='Documentation';Label='Documentation reviewed';Weight=5}
    )
    $rows=@();$score=0;$coverage=0
    foreach($def in $defs){
        $state='UNKNOWN'
        if($Evidence -and $null -ne $Evidence.PSObject.Properties[$def.Key]){
            if([string]$Evidence.($def.Key) -cin @('PASS','FAIL','PARTIAL','UNKNOWN')){$state=[string]$Evidence.($def.Key)}
        }
        $points=0;if($state -ceq 'PASS'){$points=$def.Weight;$score+=$points}
        if($state -in @('PASS','FAIL')){$coverage+=$def.Weight}
        $rows+=[pscustomobject]@{Area=$def.Label;State=$state;Points=$points;Weight=$def.Weight}
    }
    $status=if(@($rows|Where-Object State -eq 'FAIL').Count){'NOT_READY'}elseif($score -eq 100){'EVIDENCE_COMPLETE_REVIEW_REQUIRED'}else{'EVIDENCE_INCOMPLETE'}
    [pscustomobject]@{Score=$score;OutOf=100;EvidenceCoverage=$coverage;Status=$status;Areas=$rows;ReadyForAutomaticBuild=$false;Note='Points are verified evidence, not subjective estimated completion. Unknown and partial earn zero.'}
}
function Show-PSDevelopmentWorkspaceBuilder($Entry=$null){
    $roots=@()
    while($true){
        Write-Host 'PROJECTSHELL | DEVELOPMENT WORKSPACE BUILDER'
        if($Entry){Write-Host ('Current shortcut: '+$Entry.Name+' | '+$Entry.StartDirectory)}
        Write-Host ('Selected roots: '+$roots.Count)
        Write-Host ' 1. Find candidate project folders under a selected parent'
        Write-Host ' 2. Add a source root and role (development/testing/release/unknown)'
        Write-Host ' 3. Review selected roots'
        Write-Host ' 4. Inventory selected roots and show readiness'
        Write-Host ' 5. Clear selected roots (in-memory only)'
        Write-Host ' 6. Fingerprint, resolve conflicts and assemble development source'
        Write-Host ' 7. Verify readiness using a private source copy'
        Write-Host ' 8. Promote verified development source / retire old registered locations'
        Write-Host ' 0. Back'
        try{
            switch((Read-Host 'Number').Trim()){
                '0' {return}
                '1' {
                    $path=(Read-Host 'Explicit parent folder (not an entire drive; Enter cancels)').Trim().Trim('"');if(-not $path){continue}
                    $full=Resolve-PSDevelopmentRoot $path
                    if((Read-Host 'Review candidate folders by names only, depth 3 and 3000 entries? [y/N]') -notmatch '^(y|yes)$'){continue}
                    Assert-PSDevelopmentReadStorage @($full)
                    $r=Find-PSDevelopmentCandidateFolders $full
                    $r.Candidates|Format-Table Path,Markers,Identity -Wrap|Out-Host
                    Write-Host ('Examined '+$r.EntriesExamined+' entries; limited: '+$r.Limited+'; errors: '+$r.Errors)
                }
                '2' {
                    if($roots.Count -ge 8){Write-Host 'Eight root limit.';continue}
                    $path=(Read-Host 'Explicit source folder (blank uses current shortcut if available)').Trim().Trim('"')
                    if(-not $path -and $Entry){$path=[string]$Entry.StartDirectory}
                    if(-not $path){continue}
                    $full=Resolve-PSDevelopmentRoot $path
                    $role=(Read-Host 'Role: development / testing / release / unknown').Trim().ToLowerInvariant()
                    if($role -cnotin @('development','testing','release','unknown')){continue}
                    if(@($roots|Where-Object {$_.Path -ieq $full -or $_.Path.StartsWith($full+'\',[StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($_.Path+'\',[StringComparison]::OrdinalIgnoreCase)}).Count){throw 'Duplicate or nested root; choose separate roots.'}
                    $roots+= [pscustomobject]@{Path=$full;Role=$role}
                }
                '3' {$roots|Format-Table Path,Role -Wrap|Out-Host}
                '5' {$roots=@()}
                '6' {Show-PSDevelopmentAssembly $roots}
                '7' {Show-PSDevelopmentReadinessReview}
                '8' {Show-PSDevelopmentPromotion}
                '4' {
                    if(-not $roots.Count){Write-Host 'Add source roots first.';continue}
                    $roots|Format-Table Path,Role -Wrap|Out-Host
                    if((Read-Host 'Inventory these selected folders by metadata only? Up to 10000 entries and 15 seconds. [y/N]') -notmatch '^(y|yes)$'){continue}
                    Assert-PSDevelopmentReadStorage @($roots.Path)
                    $inv=Get-PSDevelopmentInventory $roots
                    $over=@(Get-PSDevelopmentOverlap $inv.Files)
                    $inv.Files|Group-Object RootId,Kind|Select-Object Name,Count|Format-Table -Wrap|Out-Host
                    $over|Select-Object -First 100|Format-Table Relative,Occurrences,Status -Wrap|Out-Host
                    Write-Host ('Inventory '+$inv.State+' | examined '+$inv.Examined+' | errors '+$inv.Errors+' | overlapping paths '+$over.Count)
                    $inv.Excluded.GetEnumerator()|Format-Table Name,Value|Out-Host
                    $status=if($inv.State -eq 'COMPLETE_SELECTED_SCOPE'){'PASS'}else{'PARTIAL'}
                    $conflict=if(@($over|Where-Object Status -eq 'SIZE_CONFLICT').Count){'FAIL'}else{'UNKNOWN'}
                    $readiness=Get-PSDevelopmentReadiness ([pscustomobject]@{Inventory=$status;Conflicts=$conflict})
                    $readiness.Areas|Format-Table Area,State,Points,Weight -AutoSize|Out-Host
                    Write-Host ('Development readiness '+$readiness.Score+'/100 | evidence coverage '+$readiness.EvidenceCoverage+'% | '+$readiness.Status)
                    Write-Host 'Only selected scope reviewed. No contents read, no files copied or removed; fingerprints, consolidation, build and tests remain pending.'
                }
                default {Write-Host 'Choose a listed number.'}
            }
        }catch{Write-Warning ('Workspace review stopped: '+$_.Exception.Message)}
    }
}

# A23B: independent bounded SHA-256 consolidation and verified copy-only workspace.
function Assert-PSDevelopmentRelative([string]$Relative){
    if(-not $Relative -or $Relative -match '^[\\/]|[<>:"|?*\x00-\x1f]|/' -or $Relative.Length -gt 220){throw 'Unsafe relative workspace path.'}
    foreach($part in $Relative.Split('\')){
        if(-not $part -or $part -in @('.','..') -or $part.EndsWith('.') -or $part.EndsWith(' ') -or $part -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)'){throw 'Unsafe Windows path component.'}
    }
    if($Relative -ieq 'ProjectShell-Workspace-Manifest.json'){throw 'Reserved manifest filename in source.'}
}
function Get-PSDevelopmentSafeFile([string]$Root,[string]$Relative){
    Assert-PSDevelopmentRelative $Relative
    $Root=Resolve-PSDevelopmentRoot $Root
    $full=[IO.Path]::GetFullPath((Join-Path $Root $Relative))
    if(-not $full.StartsWith($Root+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'File escapes source root.'}
    $f=[IO.FileInfo]::new($full)
    if(-not $f.Exists -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Source file absent or linked.'}
    $cursor=$f.Directory
    while($cursor){if($cursor.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked source ancestor.'};$cursor=$cursor.Parent}
    $parts=$Relative.Split('\')
    for($i=0;$i -lt $parts.Count;$i++){if(Test-PSDevelopmentExcludedName $parts[$i] ($i -lt $parts.Count-1)){throw 'Excluded source path refused.'}}
    return $f
}
function Get-PSDevelopmentSHA256([string]$Path){
    $stream=$null;$hash=$null
    try{$stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read);$hash=[Security.Cryptography.SHA256]::Create();return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','').ToLowerInvariant()}
    finally{if($hash){$hash.Dispose()};if($stream){$stream.Dispose()}}
}
function Get-PSDevelopmentFingerprints($Inventory){
    if(-not $Inventory -or $Inventory.State -cne 'COMPLETE_SELECTED_SCOPE'){throw 'Complete bounded metadata inventory required.'}
    $rows=@($Inventory.Files|Where-Object {$_.Kind -cin @('SOURCE_CANDIDATE','BUILD_OR_DEPENDENCY_MARKER','TEST_CANDIDATE','ENTRY_CANDIDATE','DOCUMENTATION_CANDIDATE')})
    if(-not $rows.Count -or $rows.Count -gt 5000){throw 'Fingerprint scope must contain 1-5000 candidate files.'}
    $total=0L
    foreach($row in $rows){if($row.Length -lt 0 -or $row.Length -gt 16MB){throw 'File exceeds 16 MiB pilot cap; review large assets separately.'};$total+=[long]$row.Length}
    if($total -gt 512MB){throw 'Scope exceeds 512 MiB pilot cap; choose smaller independent source sets.'}
    $review=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in $rows){
        $root=@($Inventory.Roots|Where-Object Id -eq $row.RootId)
        if($root.Count -ne 1){throw 'Inventory root identity ambiguous.'}
        $file=Get-PSDevelopmentSafeFile $root[0].Path $row.Relative
        if($file.Length -ne $row.Length -or $file.LastWriteTimeUtc.ToString('o') -cne $row.LastWriteUtc){throw ('Source changed since inventory: '+$row.Relative)}
        $sha=Get-PSDevelopmentSHA256 $file.FullName
        $file.Refresh()
        if($file.Length -ne $row.Length -or $file.LastWriteTimeUtc.ToString('o') -cne $row.LastWriteUtc){throw ('Source changed during fingerprinting: '+$row.Relative)}
        $review.Add([pscustomobject]@{RootId=$row.RootId;Role=$row.Role;Root=$root[0].Path;Relative=$row.Relative;Length=[long]$row.Length;LastWriteUtc=$row.LastWriteUtc;Kind=$row.Kind;SHA256=$sha})
    }
    [pscustomobject]@{Roots=@($Inventory.Roots);Rows=@($review.ToArray());Bytes=$total;OtherHeld=@($Inventory.Files|Where-Object Kind -eq 'OTHER_REVIEW').Count;Excluded=$Inventory.Excluded;ScopeVerified=$false}
}
function Get-PSDevelopmentFingerprintGroups($Review){
    foreach($g in @($Review.Rows|Group-Object {$_.Relative.ToUpperInvariant()}|Sort-Object Name)){
        $members=@($g.Group|Sort-Object @{Expression={if($_.Role -ceq 'development'){0}else{1}}},RootId)
        if(@($members.RootId|Sort-Object -Unique).Count -ne $members.Count){throw 'Duplicate case-equivalent path within one root.'}
        $hashes=@($members|Select-Object -ExpandProperty SHA256 -Unique)
        $status=if($members.Count -eq 1){'UNIQUE'}elseif($hashes.Count -eq 1){'EXACT_DUPLICATE'}else{'CONTENT_CONFLICT'}
        [pscustomobject]@{Key=$g.Name;Relative=$members[0].Relative;Status=$status;Members=$members}
    }
}
function New-PSDevelopmentAssemblyPlan($Review,[hashtable]$Choices){
    $groups=@(Get-PSDevelopmentFingerprintGroups $Review)
    if(-not $groups.Count){throw 'No approved candidate file groups.'}
    $files=New-Object 'System.Collections.Generic.List[object]'
    $duplicates=0;$resolved=0;$unresolved=@();$used=@{};$paths=@{}
    foreach($group in $groups){
        if($group.Status -ceq 'CONTENT_CONFLICT'){
            if(-not $Choices.ContainsKey($group.Key)){$unresolved+=$group.Relative;continue}
            $matches=@($group.Members|Where-Object RootId -eq $Choices[$group.Key])
            if($matches.Count -ne 1){throw ('Invalid conflict choice for '+$group.Relative)}
            $chosen=$matches[0];$used[$group.Key]=$true;$resolved++
        }else{
            if($Choices.ContainsKey($group.Key)){throw 'Choice specified for nonconflicting file.'}
            $chosen=$group.Members[0]
            if($group.Status -ceq 'EXACT_DUPLICATE'){$duplicates+=($group.Members.Count-1)}
        }
        Assert-PSDevelopmentRelative $chosen.Relative
        if($chosen.SHA256 -cnotmatch '^[a-f0-9]{64}$' -or $paths.ContainsKey($chosen.Relative)){throw 'Invalid hash or duplicate selected path.'}
        $paths[$chosen.Relative]=$true;$files.Add($chosen)
    }
    foreach($key in $Choices.Keys){if(-not $used.ContainsKey($key)){throw 'Unknown or unused conflict selection.'}}
    foreach($f in $files){
        $parent=[IO.Path]::GetDirectoryName($f.Relative)
        while($parent){if($paths.ContainsKey($parent)){throw 'File/directory collision across sources; no automatic rename.'};$parent=[IO.Path]::GetDirectoryName($parent)}
    }
    $bytes=0L;foreach($f in $files){$bytes+=[long]$f.Length}
    [pscustomobject]@{Roots=@($Review.Roots);Files=@($files.ToArray());ExactDuplicates=$duplicates;ResolvedConflicts=$resolved;Unresolved=@($unresolved);Bytes=$bytes;OtherHeld=$Review.OtherHeld;Excluded=$Review.Excluded;CopyEligible=($unresolved.Count -eq 0 -and $files.Count -gt 0);CopyAuthorized=$false}
}
function Resolve-PSDevelopmentDestination([string]$Destination,$Roots){
    if($Destination -notmatch '^[D-Zd-z]:\\.+' -or $Destination -match '(?i)(^|\\)(AppData|Windows|Program Files(?: \(x86\))?|\.git|node_modules|\.venv)(\\|$)'){throw 'Use an explicit new non-C development folder outside system/cache paths.'}
    $full=[IO.Path]::GetFullPath($Destination).TrimEnd('\')
    Assert-PSDevelopmentRelative ([IO.Path]::GetFileName($full))
    $parent=Resolve-PSDevelopmentRoot ([IO.Path]::GetDirectoryName($full))
    foreach($root in $Roots){if($full -ieq $root.Path -or $full.StartsWith($root.Path+'\',[StringComparison]::OrdinalIgnoreCase) -or $root.Path.StartsWith($full+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Destination overlaps a source tree.'}}
    if(Test-Path -LiteralPath $full){throw 'Destination already exists. No overwrite.'}
    return $full
}
function Assert-PSDevelopmentAssemblyStorage($Roots,[string]$Destination,[string]$BackupDrive,[long]$RequiredBytes){
    if($BackupDrive -notmatch '^[D-Zd-z]:$'){throw 'Independent non-C backup required.'}
    $paths=@($Roots.Path)
    if($Destination){$paths+=@($Destination)}
    Assert-PSDevelopmentReadStorage $paths
    $sys=@(Get-Partition -DriveLetter C -ErrorAction Stop)
    $bp=@(Get-Partition -DriveLetter $BackupDrive.Substring(0,1) -ErrorAction Stop)
    if($sys.Count -ne 1 -or $bp.Count -ne 1 -or $null -eq $sys[0].DiskNumber -or $null -eq $bp[0].DiskNumber -or $bp[0].DiskNumber -eq $sys[0].DiskNumber){throw 'Independent backup mapping unverified.'}
    foreach($drive in @($paths|ForEach-Object {[IO.Path]::GetPathRoot($_).Substring(0,1)}|Sort-Object -Unique)){
        $p=@(Get-Partition -DriveLetter $drive -ErrorAction Stop)
        if($p.Count -ne 1 -or $null -eq $p[0].DiskNumber -or $p[0].DiskNumber -eq $bp[0].DiskNumber){throw 'Backup shares a source/destination disk.'}
    }
    $disk=@(Get-Disk -Number $bp[0].DiskNumber -ErrorAction Stop)
    if($disk.Count -ne 1 -or $disk[0].HealthStatus -ne 'Healthy' -or $disk[0].OperationalStatus -notcontains 'Online' -or $disk[0].BusType -notin @('USB','SATA','NVMe','ATA','SAS','SD','MMC')){throw 'Independent healthy physical backup disk not verified.'}
    if($Destination){
        $v=@(Get-Volume -DriveLetter ([IO.Path]::GetPathRoot($Destination).Substring(0,1)) -ErrorAction Stop)
        if($v.Count -ne 1 -or $v[0].HealthStatus -ne 'Healthy' -or $v[0].OperationalStatus -notcontains 'OK' -or $null -eq $v[0].SizeRemaining -or $v[0].SizeRemaining -lt $RequiredBytes+64MB){throw 'Destination volume or capacity not verified.'}
    }
}
function Invoke-PSDevelopmentWorkspaceCopy($Plan,[string]$Destination,[string]$BackupDrive,[string]$Confirmation){
    if($Confirmation -cne 'CREATE DEVELOPMENT SOURCE' -or -not $Plan.CopyEligible -or $Plan.Unresolved.Count -or -not $Plan.Files.Count){throw 'Complete reviewed plan and exact copy approval required.'}
    $destination=Resolve-PSDevelopmentDestination $Destination $Plan.Roots
    Assert-PSDevelopmentAssemblyStorage $Plan.Roots $destination $BackupDrive $Plan.Bytes
    $stage=$destination+'.review-'+[guid]::NewGuid().ToString('N').Substring(0,8)
    if(Test-Path -LiteralPath $stage){throw 'Stage collision.'}
    Write-Host ('Review staging folder: '+$stage)
    $null=[IO.Directory]::CreateDirectory($stage)
    $records=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in $Plan.Files){
        $root=@($Plan.Roots|Where-Object Id -eq $row.RootId)
        if($root.Count -ne 1 -or $root[0].Path -cne $row.Root){throw 'Selected source identity changed.'}
        $f=Get-PSDevelopmentSafeFile $root[0].Path $row.Relative
        if($f.Length -ne $row.Length -or $f.LastWriteTimeUtc.ToString('o') -cne $row.LastWriteUtc){throw ('Source changed: '+$row.Relative)}
        $target=[IO.Path]::GetFullPath((Join-Path $stage $row.Relative))
        if(-not $target.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Target escaped stage.'}
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        $inputStream=$null;$output=$null;$hash=$null
        try{
            $inputStream=[IO.File]::Open($f.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
            if($inputStream.Length -ne $row.Length){throw 'Locked source size changed.'}
            $hash=[Security.Cryptography.SHA256]::Create()
            $actual=[BitConverter]::ToString($hash.ComputeHash($inputStream)).Replace('-','').ToLowerInvariant()
            if($actual -cne $row.SHA256){throw ('Source hash changed: '+$row.Relative)}
            $inputStream.Position=0
            $output=[IO.File]::Open($target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            $inputStream.CopyTo($output)
        }finally{if($output){$output.Dispose()};if($hash){$hash.Dispose()};if($inputStream){$inputStream.Dispose()}}
        if((Get-PSDevelopmentSHA256 $target) -cne $row.SHA256 -or ([IO.FileInfo]::new($target)).Length -ne $row.Length){throw ('Destination bytes mismatch: '+$row.Relative)}
        $records.Add([pscustomobject]@{Relative=$row.Relative;RootId=$row.RootId;Role=$row.Role;Bytes=$row.Length;SHA256=$row.SHA256})
    }
    if($records.Count -ne $Plan.Files.Count){throw 'Verified file count mismatch.'}
    foreach($record in $records){
        $finalCheck=Get-PSDevelopmentSafeFile $stage $record.Relative
        if($finalCheck.Length -ne $record.Bytes -or (Get-PSDevelopmentSHA256 $finalCheck.FullName) -cne $record.SHA256){throw 'Staged file changed before finalization.'}
    }
    $receipt=[ordered]@{Schema='ProjectShell-Workspace-v1';CreatedUtc=[DateTime]::UtcNow.ToString('o');OriginalRoots=$Plan.Roots;Files=@($records.ToArray());ExactDuplicates=$Plan.ExactDuplicates;ResolvedConflicts=$Plan.ResolvedConflicts;OtherHeld=$Plan.OtherHeld;Excluded=$Plan.Excluded;SourceComplete=$false;BuildVerified=$false;TestsVerified=$false;OriginalsPreserved=$true}
    [IO.File]::WriteAllText((Join-Path $stage 'ProjectShell-Workspace-Manifest.json'),($receipt|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
    Assert-PSDevelopmentAssemblyStorage $Plan.Roots $destination $BackupDrive 0
    if(Test-Path -LiteralPath $destination){throw 'Destination appeared, stage retained; no overwrite.'}
    [IO.Directory]::Move($stage,$destination)
    [pscustomobject]@{State='COPIED_VERIFIED_SCOPE';Destination=$destination;Files=$records.Count;Bytes=$Plan.Bytes;OriginalsPreserved=$true;SourceComplete=$false;BuildVerified=$false;TestsVerified=$false}
}
function Show-PSDevelopmentAssembly($Roots){
    if(-not @($Roots).Count){Write-Host 'Add source roots first.';return}
    $Roots|Format-Table Path,Role -Wrap|Out-Host
    Write-Host 'Fingerprint recognized source/build/test/docs files only (max 5000 files, 16 MiB each, 512 MiB total). Unknown file types, generated folders and sensitive-looking filenames stay outside the plan. Filename exclusion does not detect every embedded secret. No external service receives project data.'
    $destination=(Read-Host 'New non-C development source folder (must not exist; blank cancels)').Trim().Trim('"')
    if(-not $destination){return}
    $backup=(Read-Host 'Verified separate non-C backup drive (e.g. E:; Enter cancels)').Trim()
    if(-not $backup -or (Read-Host 'Type BACKUP VERIFIED only after verifying the critical files on that physical disk') -cne 'BACKUP VERIFIED'){return}
    Assert-PSDevelopmentReadStorage @($Roots.Path)
    $inv=Get-PSDevelopmentInventory $Roots
    if($inv.State -cne 'COMPLETE_SELECTED_SCOPE'){throw 'Bounded inventory incomplete; narrow the selected roots.'}
    $dest=Resolve-PSDevelopmentDestination $destination $inv.Roots
    Assert-PSDevelopmentAssemblyStorage $inv.Roots $dest $backup 0
    if((Read-Host 'Type FINGERPRINT SOURCE to hash recognized files on selected roots') -cne 'FINGERPRINT SOURCE'){return}
    $review=Get-PSDevelopmentFingerprints $inv
    $groups=@(Get-PSDevelopmentFingerprintGroups $review)
    $conflicts=@($groups|Where-Object Status -eq 'CONTENT_CONFLICT')
    if($conflicts.Count -gt 100){throw 'More than 100 content conflicts; narrow roots for this first consolidation pilot.'}
    $choices=@{}
    foreach($g in $conflicts){
        Write-Host ('Conflicting file: '+$g.Relative)
        $g.Members|Select-Object RootId,Role,Length,SHA256|Format-Table -Wrap|Out-Host
        $id=0
        if(-not [int]::TryParse((Read-Host 'Choose exact source RootId, 0 cancels all copy'),[ref]$id) -or $id -eq 0){return}
        if(@($g.Members|Where-Object RootId -eq $id).Count -ne 1){throw 'Source selection not present.'}
        $choices[$g.Key]=$id
    }
    $plan=New-PSDevelopmentAssemblyPlan $review $choices
    $plan.Files|Group-Object RootId,Kind|Select-Object Name,Count|Format-Table -Wrap|Out-Host
    Write-Host ('Selected files: '+$plan.Files.Count+' | identical duplicates omitted: '+$plan.ExactDuplicates+' | explicit conflicts resolved: '+$plan.ResolvedConflicts+' | other files held: '+$plan.OtherHeld)
    Write-Host ('Destination: '+$dest+' | bytes: '+$plan.Bytes)
    Write-Host 'All originals remain. This assembles a selected source snapshot, not a build or proof that all project files were located. No Git operation, launch or install.'
    $approval=Read-Host 'Type CREATE DEVELOPMENT SOURCE to copy the exact reviewed files (Enter cancels)'
    if($approval -cne 'CREATE DEVELOPMENT SOURCE'){return}
    $result=Invoke-PSDevelopmentWorkspaceCopy $plan $dest $backup $approval
    $result|Format-List|Out-Host
    Write-Host ('Saved to folder: '+$result.Destination)
    $ready=Get-PSDevelopmentReadiness ([pscustomobject]@{Inventory='PASS';Conflicts='PASS'})
    $ready.Areas|Format-Table Area,State,Points,Weight -AutoSize|Out-Host
    Write-Host ('Development readiness '+$ready.Score+'/100; scope completeness, entry, dependencies, build, tests and docs still unverified.')
}

# A23C: verified source snapshot and explicit private-copy evidence runner.
# No automatic command suggestions executed, package installs, Git writes or AI.
function Get-PSDevelopmentSnapshot($Root){
    $path=Resolve-PSDevelopmentRoot $Root
    $receiptPath=Join-Path $path 'ProjectShell-Workspace-Manifest.json'
    $f=[IO.FileInfo]::new($receiptPath)
    if(-not $f.Exists -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $f.Length -gt 4MB){throw 'Bounded assembly manifest missing or linked.'}
    $digest=Get-PSDevelopmentSHA256 $receiptPath
    $receipt=[IO.File]::ReadAllText($receiptPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if($receipt.Schema -cne 'ProjectShell-Workspace-v1' -or $receipt.OriginalsPreserved -isnot [bool] -or -not $receipt.OriginalsPreserved -or @($receipt.Files).Count -lt 1 -or @($receipt.Files).Count -gt 5000){throw 'Unsupported or incomplete workspace manifest.'}
    $declared=@{};[long]$total=0
    foreach($row in $receipt.Files){
        Assert-PSDevelopmentRelative ([string]$row.Relative)
        if($declared.ContainsKey([string]$row.Relative) -or $row.SHA256 -cnotmatch '^[a-f0-9]{64}$' -or $row.Bytes -isnot [int] -and $row.Bytes -isnot [long] -or $row.Bytes -lt 0 -or $row.Bytes -gt 16MB){throw 'Invalid manifest entry.'}
        $declared[[string]$row.Relative]=$row
        $total+=[long]$row.Bytes
        if($total -gt 512MB){throw 'Manifest exceeds the reviewed source size bound.'}
    }
    $inv=Get-PSDevelopmentInventory @([pscustomobject]@{Path=$path;Role='development'})
    if($inv.State -cne 'COMPLETE_SELECTED_SCOPE'){throw 'Current workspace metadata inventory incomplete.'}
    $observed=@($inv.Files|Where-Object {$_.Relative -ine 'ProjectShell-Workspace-Manifest.json'})
    if($observed.Count -ne $declared.Count){throw 'Workspace files differ from assembled manifest; make a fresh source snapshot.'}
    $checked=New-Object 'System.Collections.Generic.List[object]'
    foreach($row in $observed){
        if(-not $declared.ContainsKey($row.Relative)){throw ('Unmanifested source file: '+$row.Relative)}
        $m=$declared[$row.Relative]
        $file=Get-PSDevelopmentSafeFile $path $row.Relative
        if($file.Length -ne $m.Bytes -or (Get-PSDevelopmentSHA256 $file.FullName) -cne $m.SHA256){throw ('Source fingerprint differs from manifest: '+$row.Relative)}
        $checked.Add([pscustomobject]@{RootId=1;Role='development';Root=$path;Relative=$row.Relative;Length=[long]$file.Length;LastWriteUtc=$file.LastWriteTimeUtc.ToString('o');Kind=$row.Kind;SHA256=[string]$m.SHA256})
    }
    if((Get-PSDevelopmentSHA256 $receiptPath) -cne $digest){throw 'Manifest changed during verification.'}
    [pscustomobject]@{Root=$path;ManifestSHA256=$digest;Roots=@($inv.Roots);Files=@($checked.ToArray());Bytes=$total;Excluded=$receipt.Excluded;OtherHeld=$receipt.OtherHeld;SourceComplete=$false;InventoryVerified=$true;ConflictsVerified=$true}
}
function Quote-PSDevelopmentWindowsArg([string]$Value){
    # Native Windows argv quoting. Avoid shell evaluation entirely.
    if($Value -match '[\x00-\x1f]'){throw 'Control character in command argument.'}
    $b=New-Object Text.StringBuilder;$null=$b.Append('"');$slashes=0
    foreach($c in $Value.ToCharArray()){
        if($c -eq [char]92){$slashes++;continue}
        if($c -eq [char]34){
            $null=$b.Append([char]92,(2*$slashes+1));$null=$b.Append([char]34)
        }else{
            if($slashes){$null=$b.Append([char]92,$slashes)};$null=$b.Append($c)
        }
        $slashes=0
    }
    if($slashes){$null=$b.Append([char]92,2*$slashes)}
    $null=$b.Append('"')
    return $b.ToString()
}
function New-PSDevelopmentCommandPlan([string]$Area,[string]$Executable,[string[]]$Arguments,[string]$WorkingDirectory,[string]$RuntimeDirectory,[int]$TimeoutSeconds=180){
    if($Area -cnotin @('EntryPoint','Dependencies','Build','Tests')){throw 'Unknown readiness check area.'}
    if($Executable -notmatch '^[A-Za-z]:\\.+' -or [IO.Path]::GetExtension($Executable) -ine '.exe' -or $Executable -match '[\x00-\x1f]'){throw 'An explicit native executable path is required, not a shell command.'}
    if([IO.Path]::GetFileName($Executable) -in @('cmd.exe','wscript.exe','cscript.exe','mshta.exe','rundll32.exe')){throw 'Shell/script-host wrappers are not supported in this pilot.'}
    if($Arguments.Count -gt 40 -or $TimeoutSeconds -lt 5 -or $TimeoutSeconds -gt 600){throw 'Command argument or time limit exceeded.'}
    $exe=[IO.FileInfo]::new($Executable)
    if(-not $exe.Exists -or ($exe.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Executable unavailable or linked.'}
    $work=Resolve-PSDevelopmentRoot $WorkingDirectory
    if($RuntimeDirectory -notmatch '^[A-Za-z]:\\.+' -or (Test-Path -LiteralPath $RuntimeDirectory)){throw 'New isolated runtime folder required.'}
    $quoted=@()
    foreach($arg in $Arguments){
        if($null -eq $arg -or $arg.Length -gt 2048){throw 'Invalid argument length.'}
        $quoted+=Quote-PSDevelopmentWindowsArg $arg
    }
    [pscustomobject]@{Area=$Area;Executable=$exe.FullName;ExecutableSHA256=(Get-PSDevelopmentSHA256 $exe.FullName);Arguments=@($Arguments);ArgumentLine=($quoted -join ' ');WorkingDirectory=$work;RuntimeDirectory=$RuntimeDirectory;TimeoutSeconds=$TimeoutSeconds;Authorized=$false}
}
function Invoke-PSDevelopmentEvidenceCommand($Plan,[string]$Confirmation){
    if($Confirmation -cne ('RUN '+$Plan.Area.ToUpperInvariant())){throw 'Exact command approval required.'}
    if((Get-PSDevelopmentSHA256 $Plan.Executable) -cne $Plan.ExecutableSHA256){throw 'Executable changed since command review.'}
    if(Test-Path -LiteralPath $Plan.RuntimeDirectory){throw 'Runtime directory already exists.'}
    $null=[IO.Directory]::CreateDirectory($Plan.RuntimeDirectory)
    $si=New-Object Diagnostics.ProcessStartInfo
    $si.FileName=$Plan.Executable;$si.Arguments=$Plan.ArgumentLine;$si.WorkingDirectory=$Plan.WorkingDirectory
    $si.UseShellExecute=$false;$si.CreateNoWindow=$false
    $si.EnvironmentVariables.Clear()
    foreach($key in @('SystemRoot','WINDIR','ComSpec','PATH','PATHEXT','PROCESSOR_ARCHITECTURE','NUMBER_OF_PROCESSORS','OS','SystemDrive')){
        $v=[Environment]::GetEnvironmentVariable($key,'Process');if($v){$si.EnvironmentVariables[$key]=$v}
    }
    foreach($pair in @(@('HOME','Home'),@('USERPROFILE','Home'),@('APPDATA','AppData'),@('LOCALAPPDATA','LocalAppData'),@('TEMP','Temp'),@('TMP','Temp'),@('XDG_DATA_HOME','Data'),@('XDG_CONFIG_HOME','Config'),@('XDG_CACHE_HOME','Cache'))){
        $p=Join-Path $Plan.RuntimeDirectory $pair[1];$null=[IO.Directory]::CreateDirectory($p);$si.EnvironmentVariables[$pair[0]]=$p
    }
    $p=$null;$watch=[Diagnostics.Stopwatch]::StartNew()
    try{
        $p=[Diagnostics.Process]::Start($si)
        if(-not $p){throw 'Process did not start.'}
        if(-not $p.WaitForExit($Plan.TimeoutSeconds*1000)){
            return [pscustomobject]@{Area=$Plan.Area;State='TIMEOUT';ExitCode=$null;ProcessId=$p.Id;Seconds=[math]::Round($watch.Elapsed.TotalSeconds,2);ProcessStarted=$true}
        }
        return [pscustomobject]@{Area=$Plan.Area;State=$(if($p.ExitCode -eq 0){'EXIT_ZERO_REVIEW_REQUIRED'}else{'EXIT_NONZERO'});ExitCode=$p.ExitCode;Seconds=[math]::Round($watch.Elapsed.TotalSeconds,2);ProcessStarted=$true}
    }finally{if($p){$p.Dispose()}}
}
function ConvertTo-PSDevelopmentCommandEvidence($Result,[bool]$UserVerified,[bool]$SourceUnchanged){
    if(-not $Result -or $Result.ProcessStarted -isnot [bool] -or -not $Result.ProcessStarted -or -not $SourceUnchanged){return 'UNKNOWN'}
    if($Result.State -ceq 'EXIT_NONZERO' -and $null -ne $Result.ExitCode -and $Result.ExitCode -ne 0){return 'FAIL'}
    if($Result.State -ceq 'EXIT_ZERO_REVIEW_REQUIRED' -and $null -ne $Result.ExitCode -and $Result.ExitCode -eq 0){if($UserVerified){return 'PASS'};return 'PARTIAL'}
    return 'UNKNOWN'
}
function Save-PSDevelopmentReadinessReceipt([string]$Folder,[string]$ManifestSHA,$Evidence,$Runs){
    if($ManifestSHA -cnotmatch '^[a-f0-9]{64}$'){throw 'Invalid manifest fingerprint.'}
    $score=Get-PSDevelopmentReadiness $Evidence
    $path=Join-Path $Folder ('Readiness-'+[guid]::NewGuid().ToString('N')+'.json')
    $record=[ordered]@{Schema='ProjectShell-Readiness-v1';ManifestSHA256=$ManifestSHA;Utc=[DateTime]::UtcNow.ToString('o');Evidence=$Evidence;Score=$score.Score;EvidenceCoverage=$score.EvidenceCoverage;Status=$score.Status;Runs=@($Runs);Notice='PASS for command checks includes explicit user verification of expected behavior, not only exit zero.'}
    $bytes=[Text.Encoding]::UTF8.GetBytes(($record|ConvertTo-Json -Depth 8))
    $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try{$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
    return $path
}
function Test-PSDevelopmentValidationBaseline($Snapshot,[string]$ValidationRoot){
    foreach($row in $Snapshot.Files){
        try{$target=Get-PSDevelopmentSafeFile $ValidationRoot $row.Relative;if($target.Length -ne $row.Length -or (Get-PSDevelopmentSHA256 $target.FullName) -cne $row.SHA256){return $false}}catch{return $false}
    }
    return $true
}
function Show-PSDevelopmentReadinessReview {
    $root=(Read-Host 'Assembled development folder with ProjectShell-Workspace-Manifest.json (blank cancels)').Trim().Trim('"')
    if(-not $root){return}
    $root=Resolve-PSDevelopmentRoot $root
    $dest=(Read-Host 'New private non-C validation copy folder (blank cancels)').Trim().Trim('"')
    if(-not $dest){return}
    $backup=(Read-Host 'Independent verified non-C backup drive (e.g. E:; Enter cancels)').Trim()
    if(-not $backup -or (Read-Host 'Type BACKUP VERIFIED only when critical-file backup has been verified') -cne 'BACKUP VERIFIED'){return}
    $roots=@([pscustomobject]@{Id=1;Path=$root;Role='development'})
    $dest=Resolve-PSDevelopmentDestination $dest $roots
    Assert-PSDevelopmentAssemblyStorage $roots $dest $backup 0
    if((Read-Host 'Type VERIFY SOURCE to validate the assembled file manifest and SHA-256s') -cne 'VERIFY SOURCE'){return}
    $snapshot=Get-PSDevelopmentSnapshot $root
    $snapshot.Files|Group-Object Kind|Select-Object Name,Count|Format-Table -AutoSize|Out-Host
    Write-Host ('Manifest SHA-256: '+$snapshot.ManifestSHA256+'; verified files: '+$snapshot.Files.Count+'; other held: '+$snapshot.OtherHeld)
    $e=[pscustomobject]@{Inventory='PASS';SourceScope='UNKNOWN';Conflicts='PASS';EntryPoint='UNKNOWN';Dependencies='UNKNOWN';Build='UNKNOWN';Tests='UNKNOWN';Documentation='UNKNOWN'}
    if($snapshot.Excluded){$snapshot.Excluded|Format-List|Out-Host}
    Write-Host 'Review held/excluded assets and independently confirm you have included the source you intend to develop. This is a user scope review, not proof no other copies exist.'
    if((Read-Host 'Type SCOPE REVIEWED only if you reviewed source completeness for this selected project') -ceq 'SCOPE REVIEWED'){$e.SourceScope='PASS'}
    if(@($snapshot.Files|Where-Object Kind -eq 'DOCUMENTATION_CANDIDATE').Count){
        if((Read-Host 'Type DOCS REVIEWED only if you checked the relevant documentation against this workspace') -ceq 'DOCS REVIEWED'){$e.Documentation='PASS'}
    }
    $plan=[pscustomobject]@{Roots=$snapshot.Roots;Files=$snapshot.Files;Bytes=$snapshot.Bytes;ExactDuplicates=0;ResolvedConflicts=0;OtherHeld=$snapshot.OtherHeld;Excluded=$snapshot.Excluded;Unresolved=@();CopyEligible=$true;CopyAuthorized=$false}
    Write-Host 'The verification commands will run only in the fresh private validation copy. Actual trusted project code can write files or access the network; this separate child environment is not an operating-system sandbox. Do not include credentials in command arguments.'
    if((Read-Host 'Type CREATE VALIDATION COPY to prepare an independent build/test workspace') -cne 'CREATE VALIDATION COPY'){return}
    $copy=Invoke-PSDevelopmentWorkspaceCopy $plan $dest $backup 'CREATE DEVELOPMENT SOURCE'
    $reviewRoot=$copy.Destination
    $runs=@()
    while($true){
        $score=Get-PSDevelopmentReadiness $e
        $score.Areas|Format-Table Area,State,Points,Weight -AutoSize|Out-Host
        Write-Host ('Readiness '+$score.Score+'/100 | evidence coverage '+$score.EvidenceCoverage+'%')
        Write-Host '1. Verify entrypoint   2. Verify required dependencies   3. Build/compile   4. Run tests   0. Finish'
        $choice=(Read-Host 'Select evidence check').Trim()
        if($choice -eq '0'){break}
        $area=switch($choice){'1'{'EntryPoint'} '2'{'Dependencies'} '3'{'Build'} '4'{'Tests'} default{''}}
        if(-not $area){continue}
        $exe=(Read-Host 'Exact approved executable (.exe) path; blank skips').Trim().Trim('"')
        if(-not $exe){continue}
        $raw=(Read-Host 'JSON array of arguments, e.g. ["-B","-m","unittest","discover","-s","tests"] (no shell; [] for none)').Trim()
        if($raw -notmatch '^\s*\['){Write-Warning 'Argument array required.';continue}
        try{
            $argList=@(ConvertFrom-Json -InputObject $raw -ErrorAction Stop)
            if(@($argList|Where-Object {$_ -isnot [string]}).Count){throw 'All arguments must be strings.'}
            $runtime=$reviewRoot+'.runtime-'+[guid]::NewGuid().ToString('N').Substring(0,8)
            $cmd=New-PSDevelopmentCommandPlan $area $exe $argList $reviewRoot $runtime
            $cmd|Select-Object Area,Executable,ExecutableSHA256,ArgumentLine,WorkingDirectory,TimeoutSeconds|Format-List|Out-Host
            $commandConfirm=Read-Host ('Type RUN '+$area.ToUpperInvariant()+' only if this is the reviewed, non-destructive check for the selected area')
            if($commandConfirm -cne ('RUN '+$area.ToUpperInvariant())){continue}
            Assert-PSDevelopmentAssemblyStorage $roots $reviewRoot $backup 0
            # All baseline files must remain exact; generated build artifacts may be present.
            if(-not (Test-PSDevelopmentValidationBaseline $snapshot $reviewRoot)){
                foreach($field in @('EntryPoint','Dependencies','Build','Tests')){$e.$field='UNKNOWN'}
                Write-Warning 'Validation baseline changed; command evidence invalidated. Start a fresh review.'
                break
            }
            $r=Invoke-PSDevelopmentEvidenceCommand $cmd $commandConfirm
            $r|Format-List|Out-Host
            if($r.State -ceq 'TIMEOUT'){
                foreach($field in @('EntryPoint','Dependencies','Build','Tests')){$e.$field='UNKNOWN'};$runs+=@([pscustomobject]@{Area=$area;State='TIMEOUT';ExecutableSHA256=$cmd.ExecutableSHA256;Utc=[DateTime]::UtcNow.ToString('o')})
                Write-Warning ('Timed-out child may remain active (PID '+$r.ProcessId+'). No stop or further commands attempted.')
                break
            }
            $unchanged=Test-PSDevelopmentValidationBaseline $snapshot $reviewRoot
            $verified=$false
            if($r.State -ceq 'EXIT_ZERO_REVIEW_REQUIRED' -and $unchanged){
                Write-Host 'Exit zero alone is not sufficient. Confirm expected entry behavior, full dependency checklist, actual build product, or tests actually executed as appropriate.'
                $verified=((Read-Host 'Type RESULT VERIFIED only after reviewing the expected outcome') -ceq 'RESULT VERIFIED')
            }
            $e.$area=ConvertTo-PSDevelopmentCommandEvidence $r $verified $unchanged
            $runs+=@([pscustomobject]@{Area=$area;State=$e.$area;ExitCode=$r.ExitCode;Seconds=$r.Seconds;ExecutableSHA256=$cmd.ExecutableSHA256;UserVerified=$verified;SourceUnchanged=$unchanged;Utc=[DateTime]::UtcNow.ToString('o')})
            if(-not $unchanged){foreach($field in @('EntryPoint','Dependencies','Build','Tests')){$e.$field='UNKNOWN'};Write-Warning 'Validation source changed; command evidence invalidated. No further commands.';break}
        }catch{Write-Warning ('Readiness check stopped: '+$_.Exception.Message)}
    }
    $path=Save-PSDevelopmentReadinessReceipt $reviewRoot $snapshot.ManifestSHA256 $e $runs
    $score=Get-PSDevelopmentReadiness $e
    $score.Areas|Format-Table Area,State,Points,Weight -AutoSize|Out-Host
    Write-Host ('Development readiness '+$score.Score+'/100 | verified evidence '+$score.EvidenceCoverage+'%')
    Write-Host ('Saved readiness receipt: '+$path)
    Write-Host ('Private validation folder: '+$reviewRoot+'; original assembled workspace unchanged by ProjectShell copy operations.')
}

# A25: promote a verified assembled source and retire its old registered locations.
# File trees, shortcut start directories, workspace records and AI state are retained.
# Registry revision and its existing atomic backup mechanism provide rollback evidence.
function New-PSDevelopmentPromotionDraft($Registry,[string]$Alias,[string]$Destination,[string[]]$OriginalPaths){
    $p=Resolve-PSUnifiedProject $Registry $Alias
    if($p.Locations.Count -lt 2 -or $OriginalPaths.Count -ne $p.Locations.Count){throw 'Select the entire registered multi-location project.'}
    $dest=ConvertTo-PSUnifiedLocationPath $Destination
    $old=@{}
    foreach($path in $OriginalPaths){
        $full=ConvertTo-PSUnifiedLocationPath $path
        if($old.ContainsKey($full)){throw 'Duplicate original root.'}
        $old[$full]=$true
    }
    foreach($loc in $p.Locations){
        if(-not $old.ContainsKey($loc.Path)){throw 'Assembly roots differ from registered locations.'}
        if($dest -ieq $loc.Path -or $dest.StartsWith($loc.Path+'\',[StringComparison]::OrdinalIgnoreCase) -or $loc.Path.StartsWith($dest+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'New development folder overlaps original location.'}
    }
    foreach($other in @($Registry.Projects|Where-Object Id -cne $p.Id)){
        foreach($loc in $other.Locations){
            foreach($path in @($OriginalPaths)+@($dest)){
                if($path -ieq $loc.Path -or $path.StartsWith($loc.Path+'\',[StringComparison]::OrdinalIgnoreCase) -or $loc.Path.StartsWith($path+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Another registered project overlaps selected locations.'}
            }
        }
    }
    $draft=($Registry|ConvertTo-Json -Depth 20 -Compress)|ConvertFrom-Json
    $record=Resolve-PSUnifiedProject $draft $Alias
    $new=Add-PSUnifiedLocationCore $record $dest 'development'
    # Preserve location IDs as aliases so existing identity references resolve canonically.
    $new.Aliases=@($new.Aliases)+@($record.Locations|Where-Object Id -cne $new.Id|ForEach-Object {$_.Aliases})
    $record.Locations=@($new)
    $record.PrimaryLocationId=$new.Id
    Assert-PSUnifiedRegistry $draft
    [pscustomobject]@{Draft=$draft;ProjectId=$record.Id;ProjectName=$record.Name;Destination=$dest;OriginalPaths=@($OriginalPaths);ExpectedRevision=$Registry.Revision;Fingerprint=(Get-PSUnifiedRegistryFingerprint $Registry)}
}
function Get-PSDevelopmentPromotionEvidence([string]$Destination,[string]$ReadinessReceipt,[string[]]$ExpectedRoots){
    $snapshot=Get-PSDevelopmentSnapshot $Destination
    $manifestPath=Join-Path $snapshot.Root 'ProjectShell-Workspace-Manifest.json'
    $manifest=[IO.File]::ReadAllText($manifestPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if((Get-PSDevelopmentSHA256 $manifestPath) -cne $snapshot.ManifestSHA256){throw 'Manifest changed during review.'}
    $roots=@($manifest.OriginalRoots)
    if($roots.Count -lt 2 -or $roots.Count -gt 8){throw 'Assembly must identify two or more registered original roots.'}
    if($ExpectedRoots.Count -ne $roots.Count){throw 'Original root count differs from registered project.'}
    $expected=@{};foreach($path in $ExpectedRoots){$expected[(ConvertTo-PSUnifiedLocationPath $path)]=$true}
    $seen=@{};foreach($r in $roots){$path=ConvertTo-PSUnifiedLocationPath ([string]$r.Path);if(-not $expected.ContainsKey($path) -or $seen.ContainsKey($path)){throw 'Assembly contains an unregistered or duplicate original root.'};$seen[$path]=$true}

    $checkPath=Assert-PSUnifiedPath $ReadinessReceipt
    $f=[IO.FileInfo]::new($checkPath)
    if(-not $f.Exists -or ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $f.Length -gt 1MB){throw 'Bounded readiness receipt required.'}
    $digest=Get-PSDevelopmentSHA256 $checkPath
    $ready=[IO.File]::ReadAllText($checkPath,[Text.Encoding]::UTF8)|ConvertFrom-Json -ErrorAction Stop
    if((Get-PSDevelopmentSHA256 $checkPath) -cne $digest -or $ready.Schema -cne 'ProjectShell-Readiness-v1' -or $ready.ManifestSHA256 -cne $snapshot.ManifestSHA256){throw 'Readiness belongs to a different or changed source snapshot.'}
    $score=Get-PSDevelopmentReadiness $ready.Evidence
    if($score.Score -ne 100 -or $ready.Score -ne $score.Score -or $ready.EvidenceCoverage -ne $score.EvidenceCoverage -or $ready.Status -cne $score.Status){throw 'All eight readiness areas must be verified for canonical promotion. Incomplete evidence remains a review workspace.'}
    foreach($area in @('EntryPoint','Dependencies','Build','Tests')){
        $run=@($ready.Runs|Where-Object Area -ceq $area)
        if(-not $run.Count){throw ('Missing verified command evidence: '+$area)}
        $last=$run[-1]
        if($last.State -cne 'PASS' -or $last.ExitCode -ne 0 -or $last.UserVerified -isnot [bool] -or -not $last.UserVerified -or $last.SourceUnchanged -isnot [bool] -or -not $last.SourceUnchanged -or $last.ExecutableSHA256 -cnotmatch '^[a-f0-9]{64}$'){throw ('Invalid latest command evidence: '+$area)}
    }
    # Reinventory and hash all eligible original files. Every path group must have
    # an exact selected copy; conflicting unselected originals are displayed again.
    $inv=Get-PSDevelopmentInventory $roots
    $review=Get-PSDevelopmentFingerprints $inv
    $groups=@(Get-PSDevelopmentFingerprintGroups $review)
    if($groups.Count -ne $snapshot.Files.Count){throw 'Original source path groups changed since assembly.'}
    $copy=@{};foreach($row in $snapshot.Files){$copy[$row.Relative]=$row}
    $conflicts=@()
    foreach($g in $groups){
        if(-not $copy.ContainsKey($g.Relative)){throw ('Original path missing from assembly: '+$g.Relative)}
        $selected=$copy[$g.Relative]
        if(-not @($g.Members|Where-Object {$_.SHA256 -ceq $selected.SHA256 -and $_.Length -eq $selected.Length}).Count){throw ('No current source matches assembled file: '+$g.Relative)}
        if($g.Status -ceq 'CONTENT_CONFLICT'){$conflicts+=@([pscustomobject]@{Relative=$g.Relative;SelectedSHA256=$selected.SHA256;Versions=@($g.Members|Select-Object Root,Length,SHA256)})}
    }
    $critical=[ordered]@{Manifest=$snapshot.ManifestSHA256;Receipt=$digest;Roots=@($review.Roots);Rows=@($review.Rows|Sort-Object RootId,Relative|Select-Object RootId,Relative,Length,SHA256);Excluded=$review.Excluded;OtherHeld=$review.OtherHeld}
    # Serialize counts in fixed order (PowerShell hashtables need not enumerate alike).
    $critical.Excluded=@($review.Excluded.GetEnumerator()|Sort-Object Name|ForEach-Object { [pscustomobject]@{Name=$_.Name;Value=$_.Value} })
    $sha=[Security.Cryptography.SHA256]::Create()
    try{$fingerprint=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($critical|ConvertTo-Json -Depth 12 -Compress)))).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
    [pscustomobject]@{Destination=$snapshot.Root;Roots=@($review.Roots);ManifestSHA256=$snapshot.ManifestSHA256;ReceiptSHA256=$digest;Fingerprint=$fingerprint;Conflicts=@($conflicts);Excluded=$review.Excluded;OtherHeld=$review.OtherHeld;Files=$snapshot.Files.Count;Readiness=$score.Score}
}
function Invoke-PSDevelopmentPromotion([string]$RegistryRoot,$Preview,$Evidence,[string]$Receipt,[string]$BackupDrive,[string]$Confirmation){
    if($Confirmation -cne 'PROMOTE DEVELOPMENT SOURCE'){throw 'Explicit promotion approval required.'}
    if($Preview.Destination -notmatch '^[D-Zd-z]:\\.+' -or $RegistryRoot -notmatch '^[D-Zd-z]:\\.+'){throw 'Dedicated non-C source and registry required.'}
    $storage=@($Evidence.Roots)+@([pscustomobject]@{Path=$RegistryRoot},[pscustomobject]@{Path=$Preview.Destination},[pscustomobject]@{Path=$Receipt})
    Assert-PSDevelopmentAssemblyStorage $storage '' $BackupDrive 0
    Assert-PSUnifiedMenuMutation
    $fresh=Get-PSDevelopmentPromotionEvidence $Preview.Destination $Receipt @($Preview.OriginalPaths)
    if($fresh.Fingerprint -cne $Evidence.Fingerprint){throw 'Source or readiness changed since promotion review.'}
    $current=Read-PSUnifiedRegistry $RegistryRoot
    if(-not $current -or $current.Revision -ne $Preview.ExpectedRevision -or (Get-PSUnifiedRegistryFingerprint $current) -cne $Preview.Fingerprint){throw 'Registry changed since preview.'}
    $draft=New-PSDevelopmentPromotionDraft $current $Preview.ProjectId $fresh.Destination @($fresh.Roots.Path)
    if((Get-PSUnifiedRegistryFingerprint $draft.Draft) -cne (Get-PSUnifiedRegistryFingerprint $Preview.Draft)){throw 'Promotion draft changed.'}
    # Existing managed AI project state is not implicitly relocated or invalidated.
    $record=Resolve-PSUnifiedProject $current $Preview.ProjectId
    Assert-PSUnifiedNoManagedAI $RegistryRoot @($record.Aliases)
    Assert-PSDevelopmentAssemblyStorage $storage '' $BackupDrive 0
    return (Save-PSUnifiedRegistry $RegistryRoot $draft.Draft $draft.ExpectedRevision $draft.Fingerprint)
}
function Show-PSDevelopmentPromotion {
    $registryRoot=Get-ProjectShellAIDataRoot
    Assert-PSDevelopmentReadStorage @($registryRoot)
    $registry=Read-PSUnifiedRegistry $registryRoot
    if(-not $registry){throw 'Initialize Project Management registry first.'}
    $project=Select-PSUnifiedMenuItem @($registry.Projects|Where-Object {$_.Locations.Count -ge 2}|Sort-Object Name,Id) 'Select project to consolidate'
    if(-not $project){return}
    Assert-PSUnifiedNoManagedAI $registryRoot @($project.Aliases)
    $project.Locations|Format-Table Path,Role -Wrap|Out-Host
    $destination=(Read-Host 'Verified assembled workspace folder from option 6 (blank cancels)').Trim().Trim('"')
    if(-not $destination){return}
    $receipt=(Read-Host 'Exact readiness receipt from option 7 (blank cancels)').Trim().Trim('"')
    if(-not $receipt){return}
    $backup=(Read-Host 'Verified independent non-C backup drive (e.g. E:; blank cancels)').Trim()
    if(-not $backup -or (Read-Host 'Type BACKUP VERIFIED only after checking the original source and registry backup') -cne 'BACKUP VERIFIED'){return}
    $storage=@($project.Locations)+@([pscustomobject]@{Path=$registryRoot},[pscustomobject]@{Path=$destination},[pscustomobject]@{Path=$receipt})
    Assert-PSDevelopmentAssemblyStorage $storage '' $backup 0
    if((Read-Host 'Type REVIEW PROMOTION to recheck source, manifest and readiness evidence') -cne 'REVIEW PROMOTION'){return}
    $e=Get-PSDevelopmentPromotionEvidence $destination $receipt @($project.Locations.Path)
    $preview=New-PSDevelopmentPromotionDraft $registry $project.Id $e.Destination @($e.Roots.Path)
    Write-Host ('Canonical source: '+$preview.Destination+' | '+$e.Files+' verified files | readiness '+$e.Readiness+'/100')
    Write-Host 'Old registered paths to retire:';$preview.OriginalPaths|Out-Host
    if($e.Conflicts.Count){Write-Host 'Recheck conflicting original variants and selected checksums:';$e.Conflicts|ConvertTo-Json -Depth 6|Out-Host}
    Write-Host ('Other files held: '+$e.OtherHeld);$e.Excluded.GetEnumerator()|Format-Table Name,Value|Out-Host
    Write-Host 'Original source trees, Git metadata, excluded files, shortcut start paths and workspace records remain on disk. Only the logical development location is replaced. Existing shortcuts that point to old locations require a separate reviewed migration.'
    Write-Host 'The existing registry save creates a revision backup. No physical deletion or GitHub change.'
    $approval=Read-Host 'Type PROMOTE DEVELOPMENT SOURCE only if the reviewed exclusions, conflicts and retained original paths are acceptable'
    if($approval -cne 'PROMOTE DEVELOPMENT SOURCE'){return}
    $saved=Invoke-PSDevelopmentPromotion $registryRoot $preview $e $receipt $backup $approval
    $after=Resolve-PSUnifiedProject $saved $preview.ProjectId
    if($after.Locations.Count -ne 1 -or $after.Locations[0].Path -ine $preview.Destination){throw 'Canonical location readback failed.'}
    Write-Host ('PASS: '+$after.Name+' has one registered development location: '+$after.Locations[0].Path)
    Write-Host ('Saved to folder: '+(Split-Path (Get-PSUnifiedRegistryPath $registryRoot) -Parent))
    Write-Host 'Original folders retained. Review shortcut references before any archive or removal.'
}
