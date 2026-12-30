# Unified project registry A16B06: registry-only merge history, commit and undo.
# Existing shortcut/workspace keys remain valid. No names or folders imply a merge.
function ConvertTo-PSUnifiedKey([string]$Kind,[string]$Id) {
    if ($Kind -notin @('profile','workspace')) { throw 'Invalid identity kind.' }
    $g=[guid]::Empty
    if (-not [guid]::TryParse($Id,[ref]$g) -or $g -eq [guid]::Empty) { throw 'Invalid identity GUID.' }
    return ($Kind.ToLowerInvariant()+'-'+$g.ToString('N'))
}
function Assert-PSUnifiedPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -notmatch '^[A-Za-z]:[\\/]') { throw 'Dedicated absolute local path required.' }
    $full=[IO.Path]::GetFullPath($Path)
    foreach($legacy in @($env:APPDATA,$env:LOCALAPPDATA)) {
        if ($legacy) {
            $l=[IO.Path]::GetFullPath($legacy).TrimEnd([char]92)
            if ($full.Equals($l,[StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($l+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'AppData root refused.' }
        }
    }
    $p=$full
    while($p) {
        if ([IO.File]::Exists($p) -or [IO.Directory]::Exists($p)) {
            if (([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Reparse point refused.' }
        }
        $parent=[IO.Path]::GetDirectoryName($p)
        if (-not $parent -or $parent -eq $p) { break }
        $p=$parent
    }
    return $full
}
function Get-PSUnifiedRegistryPath([string]$Root) {
    $r=Assert-PSUnifiedPath $Root
    if (-not [IO.Directory]::Exists($r)) { throw 'Selected dedicated root is missing.' }
    return (Assert-PSUnifiedPath ([IO.Path]::Combine($r,'Projects','registry.json')))
}
function Assert-PSUnifiedRegistry($Registry) {
    if (-not $Registry -or $Registry.Version -ne 1 -or
        ($Registry.Revision -isnot [int] -and $Registry.Revision -isnot [long]) -or
        $Registry.Revision -lt 0 -or $null -eq $Registry.Projects -or
        $Registry.Projects -isnot [array] -or $Registry.History -isnot [array] -or $Registry.History.Count -gt 100) { throw 'Invalid registry schema.' }
    $eventIds=@{};$previousRevision=0
    foreach($event in $Registry.History){
        $eventId=[string]$event.Id;$g=[guid]::Empty
        if(-not [guid]::TryParse($eventId,[ref]$g) -or $g -eq [guid]::Empty -or $eventIds.ContainsKey($eventId) -or
            $event.Kind -cnotin @('merge','undo') -or
            ($event.AfterRevision -isnot [int] -and $event.AfterRevision -isnot [long]) -or
            $event.AfterRevision -le $previousRevision -or $event.AfterRevision -gt $Registry.Revision -or
            $event.AfterProjectsHash -cnotmatch '^[0-9a-f]{64}$' -or $event.BeforeProjects -isnot [array] -or
            $event.Aliases -isnot [array]){throw 'Invalid merge history.'}
        foreach($alias in $event.Aliases){if($alias -cnotmatch '^(profile|workspace)-[0-9a-f]{32}$'){throw 'Invalid history alias.'}}
        if($event.Kind -eq 'merge'){
            if($event.UndoOf -or $event.BeforeProjects.Count -lt 2 -or $event.BeforeProjectsHash -cnotmatch '^[0-9a-f]{64}$'){throw 'Invalid merge record.'}
        }elseif(-not $eventIds.ContainsKey([string]$event.UndoOf) -or $event.BeforeProjects.Count -ne 0){throw 'Invalid undo record.'}
        $eventIds[$eventId]=$true;$previousRevision=$event.AfterRevision
    }
    $seen=@{}; $ids=@{}; $locationIds=@{}
    foreach ($p in $Registry.Projects) {
        $id=[string]$p.Id
        if ($id -cnotmatch '^(profile|workspace)-[0-9a-f]{32}$' -or $ids.ContainsKey($id) -or
            [string]::IsNullOrWhiteSpace([string]$p.Name) -or $p.Aliases -isnot [array] -or
            $p.Aliases.Count -lt 1 -or $id -cnotin $p.Aliases) { throw 'Invalid canonical project or aliases.' }
        $ids[$id]=$true
        if($p.Locations -isnot [array]){throw 'Invalid location collection.'}
        $paths=@{}; $projectLocationIds=@{}
        foreach($loc in $p.Locations){
            $lid=[string]$loc.Id
            if($lid -cnotmatch '^loc-[0-9a-f]{64}$' -or $locationIds.ContainsKey($lid) -or
                $loc.Role -cnotin @('development','testing','other') -or
                $loc.Aliases -isnot [array] -or $lid -cnotin $loc.Aliases){
                throw 'Invalid or duplicate location identity.'
            }
            $canonical=ConvertTo-PSUnifiedLocationPath ([string]$loc.Path)
            if($canonical -cne [string]$loc.Path -or $paths.ContainsKey($canonical)){throw 'Noncanonical or duplicate location path.'}
            $paths[$canonical]=$true;$projectLocationIds[$lid]=$true
            foreach($la in $loc.Aliases){
                if($la -isnot [string] -or $la -cnotmatch '^loc-[0-9a-f]{64}$' -or $locationIds.ContainsKey($la)){throw 'Location alias invalid or assigned twice.'}
                $locationIds[$la]=$true
            }
        }
        if($p.Locations.Count -eq 0){
            if($p.PrimaryLocationId){throw 'Empty project has a primary location.'}
        }elseif(-not $projectLocationIds.ContainsKey([string]$p.PrimaryLocationId)){throw 'Primary location is not part of this project.'}
        foreach ($a in $p.Aliases) {
            if ($a -isnot [string] -or $a -cnotmatch '^(profile|workspace)-[0-9a-f]{32}$' -or $seen.ContainsKey($a)) { throw 'Alias is invalid or assigned more than once.' }
            $seen[$a]=$true
        }
    }
}

function ConvertTo-PSUnifiedLocationPath([string]$Path) {
    $full=Assert-PSUnifiedPath $Path
    $base=[IO.Path]::GetPathRoot($full)
    if($full.Length -gt $base.Length){$full=$full.TrimEnd([char[]]@([char]92,[char]47))}
    return $full
}
function New-PSUnifiedLocationKey([string]$ProjectId,[string]$Path) {
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes($ProjectId+'|'+$Path.ToUpperInvariant())
        return ('loc-'+[BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','').ToLowerInvariant())
    }finally{$algorithm.Dispose()}
}
function Add-PSUnifiedLocationCore($Project,[string]$Path,[string]$Role) {
    if($Role -cnotin @('development','testing','other')){throw 'Invalid location role.'}
    $canonical=ConvertTo-PSUnifiedLocationPath $Path
    $existing=@($Project.Locations|Where-Object {$_.Path -ieq $canonical})
    if($existing.Count -gt 1){throw 'Ambiguous location.'}
    if($existing.Count -eq 1){return $existing[0]}
    $id=New-PSUnifiedLocationKey ([string]$Project.Id) $canonical
    $loc=[pscustomobject]@{Id=$id;Path=$canonical;Role=$Role;Aliases=@($id)}
    $Project.Locations=@($Project.Locations)+@($loc)
    if(-not $Project.PrimaryLocationId){$Project.PrimaryLocationId=$id}
    return $loc
}
function Add-PSUnifiedProjectLocation($Registry,[string]$Alias,[string]$Path,[string]$Role='other') {
    $project=Resolve-PSUnifiedProject $Registry $Alias
    $canonical=ConvertTo-PSUnifiedLocationPath $Path
    if(-not [IO.Directory]::Exists($canonical)){throw 'Location folder is missing.'}
    $loc=Add-PSUnifiedLocationCore $project $canonical $Role
    Assert-PSUnifiedRegistry $Registry
    return $loc
}
function Set-PSUnifiedLocationRole($Registry,[string]$Alias,[string]$LocationId,[string]$Role) {
    if($Role -cnotin @('development','testing','other')){throw 'Invalid location role.'}
    $project=Resolve-PSUnifiedProject $Registry $Alias
    $loc=@($project.Locations|Where-Object {$LocationId -cin $_.Aliases})
    if($loc.Count -ne 1){throw 'Location does not belong to selected project.'}
    $loc[0].Role=$Role
    Assert-PSUnifiedRegistry $Registry
}
function Set-PSUnifiedPrimaryLocation($Registry,[string]$Alias,[string]$LocationId) {
    $project=Resolve-PSUnifiedProject $Registry $Alias
    $loc=@($project.Locations|Where-Object {$LocationId -cin $_.Aliases})
    if($loc.Count -ne 1){throw 'Location does not belong to selected project.'}
    $path=ConvertTo-PSUnifiedLocationPath ([string]$loc[0].Path)
    if(-not [IO.Directory]::Exists($path)){throw 'Primary folder unavailable.'}
    $project.PrimaryLocationId=[string]$loc[0].Id
    Assert-PSUnifiedRegistry $Registry
}
function Get-PSUnifiedPrimaryLocation($Registry,[string]$Alias) {
    $project=Resolve-PSUnifiedProject $Registry $Alias
    $loc=@($project.Locations|Where-Object {$_.Id -ceq $project.PrimaryLocationId})
    if($loc.Count -ne 1){throw 'Primary location not configured.'}
    $path=ConvertTo-PSUnifiedLocationPath ([string]$loc[0].Path)
    if(-not [IO.Directory]::Exists($path)){throw 'Primary folder unavailable.'}
    return $loc[0]
}

function New-PSUnifiedRegistry($Profiles,$Workspaces) {
    $byId=@{}; $seenProfiles=@{}
    foreach ($w in @($Workspaces | Where-Object {$null -ne $_})) {
        $k=ConvertTo-PSUnifiedKey 'workspace' ([string]$w.Id)
        if($byId.ContainsKey($k)){throw 'Duplicate workspace ID.'}
        $byId[$k]=[pscustomobject]@{Id=$k;Name=[string]$w.Name;Aliases=@($k);Locations=@();PrimaryLocationId=''}
        if($w.Path){$null=Add-PSUnifiedLocationCore $byId[$k] ([string]$w.Path) 'other'}
    }
    foreach($p in @($Profiles | Where-Object {$null -ne $_})) {
        $k=ConvertTo-PSUnifiedKey 'profile' ([string]$p.Id)
        if($seenProfiles.ContainsKey($k)){throw 'Duplicate profile ID.'}
        $seenProfiles[$k]=$true
        if($p.WorkspaceId) {
            $w=ConvertTo-PSUnifiedKey 'workspace' ([string]$p.WorkspaceId)
            if(-not $byId.ContainsKey($w)){throw 'Unresolved workspace link.'}
            $byId[$w].Aliases=@($byId[$w].Aliases)+@($k)
            if($p.StartDirectory){$null=Add-PSUnifiedLocationCore $byId[$w] ([string]$p.StartDirectory) 'other'}
        } else {
            $byId[$k]=[pscustomobject]@{Id=$k;Name=[string]$p.Name;Aliases=@($k);Locations=@();PrimaryLocationId=''}
            if($p.StartDirectory){$null=Add-PSUnifiedLocationCore $byId[$k] ([string]$p.StartDirectory) 'other'}
        }
    }
    $r=[pscustomobject]@{Version=1;Revision=0;Projects=@($byId.Values | Sort-Object Id);History=@()}
    Assert-PSUnifiedRegistry $r
    return $r
}
function Resolve-PSUnifiedProject($Registry,[string]$Alias) {
    Assert-PSUnifiedRegistry $Registry
    $hits=@($Registry.Projects | Where-Object {$Alias -cin $_.Aliases})
    if($hits.Count -ne 1){throw 'Project alias is not uniquely registered.'}
    return $hits[0]
}

function Get-PSUnifiedRegistryFingerprint($Registry) {
    Assert-PSUnifiedRegistry $Registry
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes(($Registry|ConvertTo-Json -Depth 20 -Compress))
        return [BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
    }finally{$algorithm.Dispose()}
}
function New-PSUnifiedMergePreview($Registry,[string]$SurvivorAlias,[string]$SourceAlias,[string]$PrimaryLocationId='',[hashtable]$RoleChoices=@{}) {
    # Clone before changing anything. Preview is not authorization to save.
    $fingerprint=Get-PSUnifiedRegistryFingerprint $Registry
    $targetId=(Resolve-PSUnifiedProject $Registry $SurvivorAlias).Id
    $sourceId=(Resolve-PSUnifiedProject $Registry $SourceAlias).Id
    if($targetId -ceq $sourceId){throw 'Cannot merge a project with itself or its own alias.'}
    $copy=($Registry|ConvertTo-Json -Depth 20 -Compress)|ConvertFrom-Json
    $target=Resolve-PSUnifiedProject $copy $targetId
    $from=Resolve-PSUnifiedProject $copy $sourceId
    $duplicates=@();$conflicts=@();$used=@{}
    foreach($loc in $from.Locations){
        $found=@($target.Locations|Where-Object {$_.Path -ieq $loc.Path})
        if($found.Count -gt 1){throw 'Duplicate destination location.'}
        if($found.Count -eq 0){$target.Locations=@($target.Locations)+@($loc);continue}
        $existing=$found[0]
        $duplicates+=@([pscustomobject]@{Path=$existing.Path;SurvivorLocationId=$existing.Id;SourceLocationId=$loc.Id;PreservedAliases=@($loc.Aliases)})
        if($existing.Role -cne $loc.Role){
            if(-not $RoleChoices.ContainsKey([string]$existing.Id)){
                $conflicts+=@([pscustomobject]@{LocationId=$existing.Id;Path=$existing.Path;SurvivorRole=$existing.Role;SourceRole=$loc.Role})
            } else {
                $choice=[string]$RoleChoices[$existing.Id]
                if($choice -cnotin @($existing.Role,$loc.Role)){throw 'Role choice must select one of the conflicting roles.'}
                $existing.Role=$choice;$used[[string]$existing.Id]=$true
            }
        }
        $existing.Aliases=@($existing.Aliases)+@($loc.Aliases)
    }
    foreach($k in $RoleChoices.Keys){if(-not $used.ContainsKey([string]$k)){throw 'Unknown or unnecessary role choice.'}}
    $target.Aliases=@($target.Aliases)+@($from.Aliases)
    $copy.Projects=@($copy.Projects|Where-Object {$_.Id -cne $sourceId})
    $needsPrimary=$false
    if($target.Locations.Count -eq 0){
        if($PrimaryLocationId){throw 'No locations are available for primary selection.'}
        $target.PrimaryLocationId=''
    }else{
        if(-not $PrimaryLocationId){$needsPrimary=$true}
        else{
            $chosen=@($target.Locations|Where-Object {$PrimaryLocationId -cin $_.Aliases})
            if($chosen.Count -ne 1){throw 'Primary location is not part of the merge.'}
            if(-not [IO.Directory]::Exists((ConvertTo-PSUnifiedLocationPath $chosen[0].Path))){throw 'Selected primary folder unavailable.'}
            $target.PrimaryLocationId=[string]$chosen[0].Id
        }
    }
    # If the survivor originally had no location, a valid temporary primary is
    # needed for internal validation, but no unapproved draft is returned.
    if($target.Locations.Count -and -not $target.PrimaryLocationId){$target.PrimaryLocationId=$target.Locations[0].Id}
    Assert-PSUnifiedRegistry $copy
    $ready=($conflicts.Count -eq 0 -and -not $needsPrimary)
    $draft=if($ready){$copy}else{$null}
    if((Get-PSUnifiedRegistryFingerprint $Registry) -cne $fingerprint){throw 'Preview mutated input registry.'}
    return [pscustomobject]@{
        State=$(if($ready){'REGISTRY_PREVIEW_READY'}else{'REVIEW_REQUIRED'})
        ExpectedRevision=$Registry.Revision;InputFingerprint=$fingerprint
        SurvivorId=$targetId;SourceId=$sourceId;Aliases=@($target.Aliases)
        DuplicateLocations=@($duplicates);RoleConflicts=@($conflicts)
        PrimaryChoiceRequired=$needsPrimary;Locations=@($target.Locations)
        PrimaryLocationId=$(if($needsPrimary){''}else{$target.PrimaryLocationId})
        DraftRegistry=$draft;CommitAllowed=$false
        NextGate='AI data reconciliation and merge undo'
    }
}
function Get-PSUnifiedMergeStorageReview([string]$Root,$Preview) {
    $r=Assert-PSUnifiedPath $Root
    if(-not [IO.Directory]::Exists($r)){throw 'Dedicated data root missing.'}
    $found=@()
    foreach($alias in @($Preview.Aliases)){
        if($alias -cnotmatch '^(profile|workspace)-[0-9a-f]{32}$'){throw 'Invalid project alias.'}
        $p=Assert-PSUnifiedPath ([IO.Path]::Combine($r,'AI','Projects',$alias))
        if([IO.File]::Exists($p)){throw 'Unexpected AI project path file.'}
        if([IO.Directory]::Exists($p)){
            $found+=@([pscustomobject]@{Alias=$alias;DirectoryPresent=$true
                ProfilePresent=[IO.File]::Exists((Assert-PSUnifiedPath ([IO.Path]::Combine($p,'profile.json'))))
                ContextPresent=[IO.File]::Exists((Assert-PSUnifiedPath ([IO.Path]::Combine($p,'Context','context.json'))))
                RuntimePresent=[IO.Directory]::Exists((Assert-PSUnifiedPath ([IO.Path]::Combine($p,'Engines'))))})
        }
    }
    return [pscustomobject]@{State=$(if($found.Count){'AI_REVIEW_REQUIRED'}else{'NO_MANAGED_AI_DIRECTORIES_FOUND'});Existing=@($found);CommitAllowed=$false}
}


function ConvertFrom-PSUnifiedAIKey([string]$Alias) {
    if($Alias -cnotmatch '^(profile|workspace)-([0-9a-f]{32})$'){throw 'Invalid AI alias.'}
    $kind=$Matches[1];$id=[guid]::ParseExact($Matches[2],'N').ToString('D')
    return [pscustomobject]@{Kind=$kind;Id=$id;Name='AI review';Path=''}
}
function Read-PSUnifiedAIReviewDocument([string]$Path,[int]$Limit) {
    $safe=Assert-PSUnifiedPath $Path
    if(-not [IO.File]::Exists($safe)){throw 'Review document unavailable.'}
    $stream=[IO.File]::Open($safe,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try{
        if($stream.Length -lt 1 -or $stream.Length -gt $Limit){throw 'Review document size invalid.'}
        $bytes=New-Object byte[] ([int]$stream.Length)
        $offset=0
        while($offset -lt $bytes.Length){
            $n=$stream.Read($bytes,$offset,$bytes.Length-$offset)
            if($n -le 0){throw 'Review document read incomplete.'}
            $offset+=$n
        }
        $algorithm=[Security.Cryptography.SHA256]::Create()
        try{$hash=[BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()}finally{$algorithm.Dispose()}
        $encoding=[Text.UTF8Encoding]::new($false,$true)
        $text=$encoding.GetString($bytes).TrimStart([char]0xfeff)
        $obj=$text|ConvertFrom-Json -ErrorAction Stop
        return [pscustomobject]@{Object=$obj;Sha256=$hash}
    }finally{$stream.Dispose()}
}
function Get-PSUnifiedMergeAIReconciliation([string]$Root,$Preview,[string]$ModelChoice='') {
    if(-not $Preview -or $Preview.State -ne 'REGISTRY_PREVIEW_READY' -or $null -eq $Preview.DraftRegistry -or $Preview.CommitAllowed){
        throw 'Complete the registry preview before reviewing AI data.'
    }
    $project=Resolve-PSUnifiedProject $Preview.DraftRegistry ([string]$Preview.SurvivorId)
    if($project.Id -cne $Preview.SurvivorId -or $Preview.SourceId -ceq $Preview.SurvivorId -or
        $Preview.SourceId -cnotin $project.Aliases -or
        (ConvertTo-Json -InputObject @($project.Aliases) -Compress) -cne (ConvertTo-Json -InputObject @($Preview.Aliases) -Compress)){
        throw 'Merge preview identity mismatch.'
    }
    $storage=Get-PSUnifiedMergeStorageReview $Root $Preview
    $profiles=@();$contexts=@();$errors=@();$runtime=@()
    foreach($entry in $storage.Existing){
        $alias=[string]$entry.Alias
        $identity=ConvertFrom-PSUnifiedAIKey $alias
        $folder=Assert-PSUnifiedPath ([IO.Path]::Combine($Root,'AI','Projects',$alias))
        $pf=Assert-PSUnifiedPath ([IO.Path]::Combine($folder,'profile.json'))
        $cf=Assert-PSUnifiedPath ([IO.Path]::Combine($folder,'Context','context.json'))
        if($entry.ProfilePresent -or [IO.Directory]::Exists($pf)){
            try{
                $doc=Read-PSUnifiedAIReviewDocument $pf 65536
                Assert-ProjectShellAIProfile $doc.Object $identity
                $profiles+=@([pscustomobject]@{Alias=$alias;Sha256=$doc.Sha256;Value=$doc.Object})
            }catch{$errors+=@([pscustomobject]@{Alias=$alias;Type='invalid-or-unsafe-profile'})}
        }
        if($entry.ContextPresent -or [IO.Directory]::Exists($cf)){
            try{
                $doc=Read-PSUnifiedAIReviewDocument $cf 4194304
                Assert-ProjectShellAIContext $doc.Object $identity
                $contexts+=@([pscustomobject]@{Alias=$alias;Sha256=$doc.Sha256;Revision=$doc.Object.Revision;HistoryCount=$doc.Object.History.Count})
            }catch{$errors+=@([pscustomobject]@{Alias=$alias;Type='invalid-context'})}
        }
        if($entry.RuntimePresent){$runtime+=@($alias)}
    }
    $suggested=$null;$models=@();$modelRequired=$false
    if($profiles.Count){
        $models=@($profiles|ForEach-Object {$_.Value.Model}|Sort-Object -Unique)
        if($ModelChoice -and $ModelChoice -cnotin $models){throw 'Choose an exact model from the reviewed profiles.'}
        $modelRequired=($models.Count -gt 1 -and -not $ModelChoice)
        if(-not $errors.Count -and -not $modelRequired){
            $model=if($ModelChoice){$ModelChoice}else{$models[0]}
            $ctx=($profiles|ForEach-Object {$_.Value.ContextTokens}|Measure-Object -Minimum).Minimum
            $out=($profiles|ForEach-Object {$_.Value.OutputTokens}|Measure-Object -Minimum).Minimum
            $batch=($profiles|ForEach-Object {$_.Value.BatchSize}|Measure-Object -Minimum).Minimum
            $rank=@{'0'=0;'5m'=5;'15m'=15;'30m'=30}
            $keep=@($profiles|ForEach-Object {$_.Value.KeepAlive}|Sort-Object {$rank[$_]})[0]
            $survivor=ConvertFrom-PSUnifiedAIKey $Preview.SurvivorId
            $suggested=New-ProjectShellAIProfile $survivor $model ([int]$ctx) ([int]$out) ([int]$batch) $keep
            Assert-ProjectShellAIProfile $suggested $survivor -Draft
        }
    }elseif($ModelChoice){throw 'No reviewed profile model to select.'}
    $empty=($storage.Existing.Count -eq 0)
    $state=if($errors.Count){'BLOCKED_INVALID_AI_DATA'}elseif($empty){'REGISTRY_ONLY_ELIGIBLE'}else{'AI_REVIEW_REQUIRED'}
    # Context text and session DB contents never enter this review. Nonempty
    # managed directories remain blocked until an explicit archival workflow.
    return [pscustomobject]@{
        State=$state;RegistryOnlyEligible=$empty;CommitAllowed=$false
        ReviewedAliases=@($Preview.Aliases)
        ModelChoices=@($models);ModelChoiceRequired=$modelRequired
        SuggestedProfile=$suggested
        ProfileReferences=@($profiles|ForEach-Object {[pscustomobject]@{Alias=$_.Alias;Sha256=$_.Sha256;Revision=$_.Value.Revision}})
        ContextReferences=@($contexts);RuntimeAliases=@($runtime);Issues=@($errors)
        ExistingDirectories=@($storage.Existing|ForEach-Object {$_.Alias})
        ContextPolicy='retain separate original context and history; no automatic rewrite'
        SessionPolicy='retain runtime identities; no database read, merge or relocation'
        ExternalRuntimePolicy='standalone OpenCode storage is not imported'
    }
}

function Read-PSUnifiedRegistry([string]$Root) {
    $file=Get-PSUnifiedRegistryPath $Root
    if(-not [IO.File]::Exists($file)){
        if([IO.Directory]::Exists($file)){throw 'Registry file is a directory.'}
        return $null
    }
    if((Get-Item -LiteralPath $file).Length -gt 16777216){throw 'Registry file too large.'}
    $r=[IO.File]::ReadAllText($file)|ConvertFrom-Json
    Assert-PSUnifiedRegistry $r
    return $r
}
function Save-PSUnifiedRegistry([string]$Root,$Draft,[long]$ExpectedRevision,[string]$ExpectedFingerprint='',$MergeEvent=$null) {
    Assert-PSUnifiedRegistry $Draft
    if($Draft.Revision -ne $ExpectedRevision -or $ExpectedRevision -lt 0 -or $ExpectedRevision -ge [int]::MaxValue){throw 'Invalid draft revision.'}
    $file=Get-PSUnifiedRegistryPath $Root
    $dir=Assert-PSUnifiedPath ([IO.Path]::GetDirectoryName($file))
    $null=[IO.Directory]::CreateDirectory($dir)
    $lockPath=Assert-PSUnifiedPath ([IO.Path]::Combine($dir,'registry.lock'))
    $lock=[IO.File]::Open($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    $temp=$null
    try {
        $old=Read-PSUnifiedRegistry $Root
        $rev=if($null -eq $old){0}else{[long]$old.Revision}
        if($rev -ne $ExpectedRevision){throw 'Stale registry revision.'}
        $history=@();if($null -ne $old){$history=@($old.History)}
        if((ConvertTo-Json -InputObject @($history) -Depth 20 -Compress) -cne (ConvertTo-Json -InputObject @($Draft.History) -Depth 20 -Compress)){throw 'History changed outside transaction.'}
        if($ExpectedFingerprint){
            if($null -eq $old -or (Get-PSUnifiedRegistryFingerprint $old) -cne $ExpectedFingerprint){throw 'Registry fingerprint changed.'}
        }
        if($MergeEvent){
            if(-not $ExpectedFingerprint -or $null -eq $old){throw 'Transaction requires existing registry fingerprint.'}
            if($history.Count -ge 100){throw 'History limit reached; no records removed.'}
            if($MergeEvent.AfterRevision -ne ($rev+1) -or $MergeEvent.AfterProjectsHash -cne (Get-PSUnifiedProjectsHash $Draft.Projects)){throw 'Transaction revision or content mismatch.'}
            Assert-PSUnifiedNoManagedAI $Root @($MergeEvent.Aliases)
            $history=@($history)+@($MergeEvent)
        }
        $saved=[pscustomobject]@{Version=1;Revision=($rev+1);Projects=@($Draft.Projects);History=@($history)}
        Assert-PSUnifiedRegistry $saved
        $temp=Assert-PSUnifiedPath ([IO.Path]::Combine($dir,('registry-'+[guid]::NewGuid().ToString('N')+'.tmp')))
        $bytes=[Text.Encoding]::UTF8.GetBytes(($saved|ConvertTo-Json -Depth 20))
        if($bytes.Length -gt 16777216){throw 'Registry size limit reached; no history removed.'}
        $stream=[IO.File]::Open($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try{$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)}finally{$stream.Dispose()}
        if($MergeEvent){Assert-PSUnifiedNoManagedAI $Root @($MergeEvent.Aliases)}
        if($null -ne $old){
            $backup=Assert-PSUnifiedPath ([IO.Path]::Combine($dir,('registry-revision-'+$rev+'-'+[guid]::NewGuid().ToString('N')+'.bak')))
            [IO.File]::Replace($temp,$file,$backup)
        }else{[IO.File]::Move($temp,$file)}
        $temp=$null
        $actual=Read-PSUnifiedRegistry $Root
        if(($actual|ConvertTo-Json -Depth 20 -Compress) -cne ($saved|ConvertTo-Json -Depth 20 -Compress)){throw 'Registry verification failed.'}
        return $actual
    } finally {
        if($temp -and [IO.File]::Exists($temp)){[IO.File]::Delete($temp)}
        $lock.Dispose()
    }
}

function Get-PSUnifiedProjectsHash($Projects) {
    $algorithm=[Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject @($Projects) -Depth 20 -Compress))
        return [BitConverter]::ToString($algorithm.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
    }finally{$algorithm.Dispose()}
}
function Assert-PSUnifiedNoManagedAI([string]$Root,[string[]]$Aliases) {
    foreach($alias in $Aliases){
        if($alias -cnotmatch '^(profile|workspace)-[0-9a-f]{32}$'){throw 'Invalid transaction alias.'}
        $p=Assert-PSUnifiedPath ([IO.Path]::Combine($Root,'AI','Projects',$alias))
        if([IO.Directory]::Exists($p) -or [IO.File]::Exists($p)){throw 'Managed AI data exists; registry-only transaction blocked.'}
    }
}
function Invoke-PSUnifiedMergeCommit([string]$Root,$Preview,[hashtable]$RoleChoices=@{},[string]$Confirmation='') {
    if($Confirmation -cne 'MERGE PROJECTS'){throw 'Explicit merge confirmation required.'}
    if(-not $Preview -or $Preview.State -ne 'REGISTRY_PREVIEW_READY' -or $null -eq $Preview.DraftRegistry){throw 'Complete preview first.'}
    $current=Read-PSUnifiedRegistry $Root
    if($null -eq $current -or $current.Revision -ne $Preview.ExpectedRevision -or
       (Get-PSUnifiedRegistryFingerprint $current) -cne $Preview.InputFingerprint){throw 'Merge preview is stale.'}
    $fresh=New-PSUnifiedMergePreview $current $Preview.SurvivorId $Preview.SourceId $Preview.PrimaryLocationId $RoleChoices
    if($fresh.State -ne 'REGISTRY_PREVIEW_READY' -or
       (Get-PSUnifiedRegistryFingerprint $fresh.DraftRegistry) -cne (Get-PSUnifiedRegistryFingerprint $Preview.DraftRegistry)){throw 'Merge preview changed; review again.'}
    $review=Get-PSUnifiedMergeAIReconciliation $Root $fresh
    if(-not $review.RegistryOnlyEligible){throw 'Existing AI data requires independent archival review.'}
    $event=[pscustomobject]@{
        Id=[guid]::NewGuid().ToString('D');Kind='merge';Utc=[datetime]::UtcNow.ToString('o')
        AfterRevision=([long]$current.Revision+1);SurvivorId=$fresh.SurvivorId;SourceId=$fresh.SourceId
        Aliases=@($fresh.Aliases);UndoOf='';BeforeProjects=@($current.Projects)
        BeforeProjectsHash=(Get-PSUnifiedProjectsHash $current.Projects)
        AfterProjectsHash=(Get-PSUnifiedProjectsHash $fresh.DraftRegistry.Projects)
    }
    return (Save-PSUnifiedRegistry $Root $fresh.DraftRegistry $current.Revision $fresh.InputFingerprint $event)
}
function Invoke-PSUnifiedMergeUndo([string]$Root,[string]$TransactionId,[string]$Confirmation='') {
    if($Confirmation -cne 'UNDO MERGE'){throw 'Explicit undo confirmation required.'}
    $current=Read-PSUnifiedRegistry $Root
    if($null -eq $current -or $current.History.Count -lt 1){throw 'No merge history.'}
    $last=$current.History[-1]
    if($last.Kind -cne 'merge' -or $last.Id -cne $TransactionId -or $current.Revision -ne $last.AfterRevision -or
       (Get-PSUnifiedProjectsHash $current.Projects) -cne $last.AfterProjectsHash){throw 'Undo not applicable to current registry revision.'}
    if((Get-PSUnifiedProjectsHash $last.BeforeProjects) -cne $last.BeforeProjectsHash){throw 'Before-project snapshot mismatch.'}
    Assert-PSUnifiedNoManagedAI $Root @($last.Aliases)
    $draft=[pscustomobject]@{Version=1;Revision=$current.Revision;Projects=@($last.BeforeProjects);History=@($current.History)}
    Assert-PSUnifiedRegistry $draft
    $event=[pscustomobject]@{
        Id=[guid]::NewGuid().ToString('D');Kind='undo';Utc=[datetime]::UtcNow.ToString('o')
        AfterRevision=([long]$current.Revision+1);SurvivorId=$last.SurvivorId;SourceId=$last.SourceId
        Aliases=@($last.Aliases);UndoOf=$last.Id;BeforeProjects=@();BeforeProjectsHash=''
        AfterProjectsHash=(Get-PSUnifiedProjectsHash $draft.Projects)
    }
    return (Save-PSUnifiedRegistry $Root $draft $current.Revision (Get-PSUnifiedRegistryFingerprint $current) $event)
}



# A16B07: interactive registry integration. No engine launch from management menu.
function Get-PSUnifiedMenuSeed {
    return (New-PSUnifiedRegistry @(Read-Store) @((Read-WorkspaceStore).Workspaces))
}
function Add-PSUnifiedNewRegistrations($Registry,$Seed) {
    Assert-PSUnifiedRegistry $Registry
    Assert-PSUnifiedRegistry $Seed
    $copy=($Registry|ConvertTo-Json -Depth 20 -Compress)|ConvertFrom-Json
    $known=@{};foreach($p in $copy.Projects){foreach($a in $p.Aliases){$known[$a]=$p.Id}}
    foreach($entry in $Seed.Projects){
        $matched=@($entry.Aliases|Where-Object {$known.ContainsKey($_)})
        if($matched.Count -eq 0){$copy.Projects=@($copy.Projects)+@($entry);foreach($a in $entry.Aliases){$known[$a]=$entry.Id}}
        elseif($matched.Count -ne $entry.Aliases.Count -or @($matched|ForEach-Object {$known[$_]}|Sort-Object -Unique).Count -ne 1){
            throw 'Changed workspace link requires explicit reconciliation; no automatic merge.'
        }
    }
    Assert-PSUnifiedRegistry $copy
    return $copy
}
function Assert-PSUnifiedMenuMutation {
    # Initial release: close other ProjectShell and OpenCode sessions. Ollama's
    # idle server itself is not killed or stopped. Any unknown query fails closed.
    $active=@(Get-CimInstance Win32_Process -ErrorAction Stop|Where-Object {
        $_.ProcessId -ne $PID -and (
            $_.Name -match '^(opencode|opencode-cli|llama-server|ProjectShell)\.exe$' -or
            ($_.Name -match '^(powershell|pwsh)\.exe$' -and $_.CommandLine -match '(?i)ProjectShell\.ps1')
        )
    })
    if($active.Count){throw ('Close other ProjectShell/AI sessions first. PIDs: '+($active.ProcessId -join ', '))}
    $root=Get-ProjectShellAIDataRoot
    $drive=[IO.Path]::GetPathRoot($root).Substring(0,1)
    $disk=Get-Partition -DriveLetter $drive -ErrorAction Stop|Get-Disk -ErrorAction Stop
    if($disk.HealthStatus -ne 'Healthy' -or $disk.OperationalStatus -notcontains 'Online'){throw 'Selected data disk is not healthy and online.'}
    foreach($filter in @(
      @{LogName='System';ProviderName='disk';Id=7,51,153,157;StartTime=(Get-Date).AddMinutes(-30)},
      @{LogName='System';ProviderName='Microsoft-Windows-Ntfs';Id=55,140;StartTime=(Get-Date).AddMinutes(-30)}
    )){
        try{$events=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 1 -ErrorAction Stop)}
        catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){throw};$events=@()}
        if($events.Count){throw 'Recent storage errors; review before changing registry.'}
    }
}
function Select-PSUnifiedMenuItem($Items,[string]$Prompt,[string]$Type='project') {
    $visible=@($Items|Where-Object {$null -ne $_})
    if(-not $visible.Count){Write-Host 'No entries available.';return $null}
    for($i=0;$i -lt $visible.Count;$i++){
        $x=$visible[$i]
        $label=if($Type -eq 'location'){[string]$x.Role+' | '+$x.Path}else{[string]$x.Name+' | '+$x.Id}
        Write-Host ('  {0}. {1}' -f ($i+1),$label)
    }
    Write-Host '  0. Cancel'
    while($true){
        $reply=(Read-Host $Prompt).Trim()
        if($reply -eq '0'){return $null}
        $n=0
        if([int]::TryParse($reply,[ref]$n) -and $n -ge 1 -and $n -le $visible.Count){return $visible[$n-1]}
        Write-Host 'Choose a listed number.'
    }
}
function ConvertTo-PSUnifiedAIProject($Registry,$Record) {
    $loc=Get-PSUnifiedPrimaryLocation $Registry $Record.Id
    $identity=ConvertFrom-PSUnifiedAIKey $Record.Id
    return [pscustomobject]@{Id=$identity.Id;Kind=$identity.Kind;Name=$Record.Name;Path=$loc.Path}
}
function Resolve-PSUnifiedExistingAIProject($Project) {
    if(-not $script:CustomDataRoot){return $Project}
    $root=Get-ProjectShellAIDataRoot
    $r=Read-PSUnifiedRegistry $root
    if($null -eq $r){return $Project}
    $alias=ConvertTo-PSUnifiedKey ([string]$Project.Kind) ([string]$Project.Id)
    $record=Resolve-PSUnifiedProject $r $alias
    return (ConvertTo-PSUnifiedAIProject $r $record)
}
function Show-PSUnifiedAISelection($Profiles) {
    try{
        if(-not $script:CustomDataRoot){$selected=Select-Profile $Profiles 'AI project number';if($selected){Show-ProjectShellAIEngineMenu $selected};return}
        $root=Get-ProjectShellAIDataRoot
        $r=Read-PSUnifiedRegistry $root
        if($null -eq $r){
            Write-Host 'Unified registry not initialized. Use manager option 18 to initialize it.'
            $selected=Select-Profile $Profiles 'AI project number'
            if($selected){Show-ProjectShellAIEngineMenu $selected}
            return
        }
        $record=Select-PSUnifiedMenuItem @($r.Projects|Sort-Object Name,Id) 'AI project number'
        if($record){Show-ProjectShellAIEngineMenu $null -UnifiedProject (ConvertTo-PSUnifiedAIProject $r $record)}
    }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
}
function Show-PSUnifiedProjectManagement {
    while($true){
        Write-Host ''
        Write-Host 'PROJECT SHELL | PROJECT MANAGEMENT' -ForegroundColor Cyan
        Write-Host '  1. Initialize / register new project identities'
        Write-Host '  2. List logical projects and locations'
        Write-Host '  3. Attach a location'
        Write-Host '  4. Set primary location / role / project title'
        Write-Host '  5. Preview and merge two projects'
        Write-Host '  6. Merge history / undo latest merge'
        Write-Host '  0. Back'
        $choice=(Read-Host 'Number').Trim()
        if($choice -eq '0'){return}
        try{
            $root=Get-ProjectShellAIDataRoot
            $r=Read-PSUnifiedRegistry $root
            if($choice -eq '1'){
                $seed=Get-PSUnifiedMenuSeed
                $draft=if($null -eq $r){$seed}else{Add-PSUnifiedNewRegistrations $r $seed}
                if($r -and $draft.Projects.Count -eq $r.Projects.Count){Write-Host 'No new project identities.';continue}
                Write-Host ('Logical project count: '+$draft.Projects.Count+'; no group-name merges.')
                if((Read-Host 'Type INITIALIZE REGISTRY to confirm') -cne 'INITIALIZE REGISTRY'){continue}
                Assert-PSUnifiedMenuMutation
                $fp=if($r){Get-PSUnifiedRegistryFingerprint $r}else{''}
                $null=Save-PSUnifiedRegistry $root $draft $draft.Revision $fp
                Write-Host 'Registry saved. Existing shortcuts and files preserved.'
                continue
            }
            if($null -eq $r){Write-Host 'Initialize the registry using option 1 first.';continue}
            if($choice -eq '2'){
                foreach($p in $r.Projects|Sort-Object Name,Id){
                    Write-Host ($p.Name+' | '+$p.Id+' | '+$p.Aliases.Count+' alias(es)')
                    foreach($loc in $p.Locations){$mark=if($loc.Id -ceq $p.PrimaryLocationId){' [PRIMARY]'}else{''};Write-Host ('  '+$loc.Role+' | '+$loc.Path+$mark)}
                }
                continue
            }
            if($choice -eq '3' -or $choice -eq '4'){
                $fp=Get-PSUnifiedRegistryFingerprint $r
                $p=Select-PSUnifiedMenuItem @($r.Projects|Sort-Object Name,Id) 'Project number'
                if(-not $p){continue}
                if($choice -eq '3'){
                    $path=(Read-Host 'Existing folder path (blank cancels)').Trim()
                    if(-not $path){continue}
                    $role=(Read-Host 'Role: development, testing or other').Trim().ToLowerInvariant()
                    $loc=Add-PSUnifiedProjectLocation $r $p.Id $path $role
                }else{
                    $loc=Select-PSUnifiedMenuItem $p.Locations 'Location number' 'location'
                    if(-not $loc){continue}
                    $role=(Read-Host 'Role: development, testing or other (blank keeps current)').Trim().ToLowerInvariant()
                    if($role){Set-PSUnifiedLocationRole $r $p.Id $loc.Id $role}
                }
                if((Read-Host 'Make this the primary location? Type YES or leave blank') -ceq 'YES'){
                    if($p.PrimaryLocationId -cne $loc.Id){Assert-PSUnifiedNoManagedAI $root @($p.Aliases)}
                    Set-PSUnifiedPrimaryLocation $r $p.Id $loc.Id
                }
                $name=(Read-Host 'Logical project title (blank keeps current)').Trim()
                if($name){$p.Name=$name}
                Write-Host ('Project: '+$p.Name+' | '+$loc.Path+' | primary ID: '+$p.PrimaryLocationId)
                if((Read-Host 'Type SAVE LOCATION to confirm') -cne 'SAVE LOCATION'){continue}
                Assert-PSUnifiedMenuMutation
                $null=Save-PSUnifiedRegistry $root $r $r.Revision $fp
                Write-Host 'Saved registry only. Shortcut start folders unchanged.'
                continue
            }
            if($choice -eq '5'){
                $keep=Select-PSUnifiedMenuItem @($r.Projects|Sort-Object Name,Id) 'Surviving project'
                if(-not $keep){continue}
                $from=Select-PSUnifiedMenuItem @($r.Projects|Where-Object {$_.Id -cne $keep.Id}|Sort-Object Name,Id) 'Project to merge'
                if(-not $from){continue}
                $review=New-PSUnifiedMergePreview $r $keep.Id $from.Id
                $choices=@{}
                foreach($conflict in $review.RoleConflicts){
                    Write-Host ($conflict.Path+' | survivor='+$conflict.SurvivorRole+' | source='+$conflict.SourceRole)
                    $role=(Read-Host 'Choose one of those roles (blank cancels)').Trim()
                    if(-not $role){break}
                    $choices[$conflict.LocationId]=$role
                }
                if($choices.Count -ne $review.RoleConflicts.Count){continue}
                $review=New-PSUnifiedMergePreview $r $keep.Id $from.Id '' $choices
                $primary=''
                if($review.Locations.Count){$loc=Select-PSUnifiedMenuItem $review.Locations 'Choose primary location' 'location';if(-not $loc){continue};$primary=$loc.Id}
                $review=New-PSUnifiedMergePreview $r $keep.Id $from.Id $primary $choices
                $ai=Get-PSUnifiedMergeAIReconciliation $root $review
                Write-Host ('Merge '+$from.Name+' into '+$keep.Name+' | locations='+$review.Locations.Count+' | AI review='+$ai.State)
                if(-not $ai.RegistryOnlyEligible){Write-Host 'Managed AI data present; merge blocked pending archival support.';continue}
                $confirm=Read-Host 'Type MERGE PROJECTS to confirm'
                if($confirm -cne 'MERGE PROJECTS'){continue}
                Assert-PSUnifiedMenuMutation
                $null=Invoke-PSUnifiedMergeCommit $root $review $choices $confirm
                Write-Host 'Merge saved. Original shortcuts and location aliases retained.'
                continue
            }
            if($choice -eq '6'){
                foreach($event in $r.History){Write-Host ($event.Kind+' | '+$event.Id+' | '+$event.Utc+' | revision '+$event.AfterRevision)}
                if(-not $r.History.Count){Write-Host 'No merge history.';continue}
                $last=$r.History[-1]
                if($last.Kind -ne 'merge' -or $r.Revision -ne $last.AfterRevision){Write-Host 'Latest merge is not eligible for undo.';continue}
                $confirm=Read-Host 'Type UNDO MERGE to restore previous registration state'
                if($confirm -cne 'UNDO MERGE'){continue}
                Assert-PSUnifiedMenuMutation
                $null=Invoke-PSUnifiedMergeUndo $root $last.Id $confirm
                Write-Host 'Merge undone. Files and shortcuts preserved.'
                continue
            }
            Write-Host 'Choose a listed number.'
        }catch{Write-Host $_.Exception.Message -ForegroundColor Yellow}
    }
}
