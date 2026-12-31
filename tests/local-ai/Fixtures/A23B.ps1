
$ErrorActionPreference='Stop'
$asts=@{}
foreach($prop in $payload.sources.PSObject.Properties){
    $tokens=$null;$errors=$null
    $a=[Management.Automation.Language.Parser]::ParseInput([string]$prop.Value,[ref]$tokens,[ref]$errors)
    if(@($errors).Count){throw ('Actual source parse failed '+$prop.Name+': '+($errors|Out-String))}
    $asts[$prop.Name]=$a
}
$ast=$asts['ProjectShell.Development.ps1']
foreach($n in @('Test-PSDevelopmentExcludedName','Get-PSDevelopmentFileKind','Resolve-PSDevelopmentRoot','Get-PSDevelopmentInventory','Get-PSDevelopmentReadiness','Show-PSDevelopmentWorkspaceBuilder','Assert-PSDevelopmentRelative','Get-PSDevelopmentSafeFile','Get-PSDevelopmentSHA256','Get-PSDevelopmentFingerprints','Get-PSDevelopmentFingerprintGroups','New-PSDevelopmentAssemblyPlan','Resolve-PSDevelopmentDestination','Invoke-PSDevelopmentWorkspaceCopy')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n},$true))
    if($f.Count -ne 1){throw ('Missing helper '+$n)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
Write-Host 'PASS: cumulative application modules and actual assembly functions parse.'
function Refuse($action){$blocked=$false;try{&$action|Out-Null}catch{$blocked=$true};if(-not $blocked){throw 'Expected refusal'}}
function Start-Process {throw 'External process forbidden'}
function Invoke-WebRequest {throw 'Network forbidden'}
function Invoke-RestMethod {throw 'Network forbidden'}
$parent=[IO.Path]::GetFullPath([string]$payload.fixture_root).TrimEnd('\')
$root=Join-Path $parent ('A23B-Workspace-Fixture-'+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $root){throw 'Fixture root collision'}
try{
    $dev=Join-Path $root 'dev';$test=Join-Path $root 'test'
    $null=[IO.Directory]::CreateDirectory($dev);$null=[IO.Directory]::CreateDirectory($test)
    $null=[IO.Directory]::CreateDirectory((Join-Path $test 'tests'))
    [IO.File]::WriteAllText((Join-Path $dev 'main.py'),'dev')
    [IO.File]::WriteAllText((Join-Path $test 'main.py'),'new')
    [IO.File]::WriteAllText((Join-Path $dev 'README.md'),'same')
    [IO.File]::WriteAllText((Join-Path $test 'README.md'),'same')
    [IO.File]::WriteAllText((Join-Path $test 'tests\test_main.py'),'test')
    [IO.File]::WriteAllText((Join-Path $test '.env'),'fixture secret')
    [IO.File]::WriteAllText((Join-Path $test 'asset.bin'),'unknown asset')
    $roots=@([pscustomobject]@{Path=$dev;Role='development'},[pscustomobject]@{Path=$test;Role='testing'})
    $inv=Get-PSDevelopmentInventory $roots
    $review=Get-PSDevelopmentFingerprints $inv
    $groups=@(Get-PSDevelopmentFingerprintGroups $review)
    if($review.Rows.Count -ne 5 -or $review.OtherHeld -ne 1 -or $groups.Count -ne 3 -or ($groups|Where-Object Relative -eq 'main.py').Status -cne 'CONTENT_CONFLICT' -or ($groups|Where-Object Relative -eq 'README.md').Status -cne 'EXACT_DUPLICATE'){throw 'Exact fingerprint group distinction failed.'}
    $unresolved=New-PSDevelopmentAssemblyPlan $review @{}
    if($unresolved.CopyEligible -or $unresolved.Unresolved.Count -ne 1){throw 'Unresolved content conflict accepted.'}
    Refuse {New-PSDevelopmentAssemblyPlan $review @{'MAIN.PY'=99}}
    Refuse {New-PSDevelopmentAssemblyPlan $review @{'MAIN.PY'=2;'READme.md'=1}}
    $plan=New-PSDevelopmentAssemblyPlan $review @{'MAIN.PY'=2}
    if(-not $plan.CopyEligible -or $plan.CopyAuthorized -or $plan.Files.Count -ne 3 -or $plan.ExactDuplicates -ne 1 -or $plan.ResolvedConflicts -ne 1 -or ($plan.Files|Where-Object Relative -eq 'main.py').RootId -ne 2){throw 'Explicit resolved plan mismatch.'}
    Refuse {Assert-PSDevelopmentRelative '..\outside.py'}
    Refuse {Assert-PSDevelopmentRelative 'x:stream'}
    Refuse {Assert-PSDevelopmentRelative 'ProjectShell-Workspace-Manifest.json'}
    Refuse {Resolve-PSDevelopmentDestination 'C:\TestDest' $plan.Roots}
    # Synthetic conflict across parent/child paths must be refused.
    $collide=[pscustomobject]@{Roots=$review.Roots;Rows=@($review.Rows)+@([pscustomobject]@{RootId=2;Role='testing';Root=$test;Relative='main.py\child.py';Length=1;LastWriteUtc='';Kind='SOURCE_CANDIDATE';SHA256=('a'*64)});OtherHeld=0;Excluded=@{}}
    Refuse {New-PSDevelopmentAssemblyPlan $collide @{'MAIN.PY'=2}}
    Write-Host 'PASS: actual SHA-256 detects same-size different content, identical duplicates, explicit choices, excluded assets/secrets and cross-tree path collisions.'
    # Live storage checks remain uncalled. Restrict fixture destination to newly
    # created child folders of this exact disposable review root.
    $script:FixtureRoot=$root
    function Assert-PSDevelopmentAssemblyStorage($Roots,$Destination,$BackupDrive,$RequiredBytes){
        if(-not $Destination.StartsWith($script:FixtureRoot+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Fixture destination outside disposable tree'}
    }
    function Resolve-PSDevelopmentDestination([string]$Destination,$Roots){
        $d=[IO.Path]::GetFullPath($Destination)
        if(-not $d.StartsWith($script:FixtureRoot+'\',[StringComparison]::OrdinalIgnoreCase) -or (Test-Path -LiteralPath $d)){throw 'Unsafe/existing fixture destination'}
        return $d
    }
    $dest=Join-Path $root 'assembled'
    Refuse {Invoke-PSDevelopmentWorkspaceCopy $plan $dest 'E:' ''}
    Refuse {Invoke-PSDevelopmentWorkspaceCopy $unresolved $dest 'E:' 'CREATE DEVELOPMENT SOURCE'}
    $result=Invoke-PSDevelopmentWorkspaceCopy $plan $dest 'E:' 'CREATE DEVELOPMENT SOURCE'
    if($result.State -cne 'COPIED_VERIFIED_SCOPE' -or $result.Files -ne 3 -or -not $result.OriginalsPreserved -or $result.SourceComplete -or $result.BuildVerified){throw 'Assembly result mismatch.'}
    if([IO.File]::ReadAllText((Join-Path $dest 'main.py')) -cne 'new' -or [IO.File]::ReadAllText((Join-Path $dev 'main.py')) -cne 'dev' -or [IO.File]::ReadAllText((Join-Path $test 'main.py')) -cne 'new'){throw 'Selected/original content mismatch.'}
    if(Test-Path -LiteralPath (Join-Path $dest '.env')){throw 'Sensitive file copied'}
    $manifest=[IO.File]::ReadAllText((Join-Path $dest 'ProjectShell-Workspace-Manifest.json'))|ConvertFrom-Json
    if($manifest.Files.Count -ne 3 -or -not $manifest.OriginalsPreserved -or $manifest.SourceComplete -or $manifest.BuildVerified){throw 'Manifest evidence mismatch'}
    foreach($r in $manifest.Files){if((Get-PSDevelopmentSHA256 (Join-Path $dest $r.Relative)) -cne $r.SHA256){throw 'Manifest readback hash mismatch'}}
    Refuse {Invoke-PSDevelopmentWorkspaceCopy $plan $dest 'E:' 'CREATE DEVELOPMENT SOURCE'}
    # Deliberately change a fixture to same length, restore timestamp, prove hash guard.
    $row=$plan.Files|Where-Object Relative -eq 'main.py'
    $changed=Join-Path $test 'main.py'
    $timestamp=[IO.File]::GetLastWriteTimeUtc($changed)
    [IO.File]::WriteAllText($changed,'bad')
    [IO.File]::SetLastWriteTimeUtc($changed,$timestamp)
    Refuse {Invoke-PSDevelopmentWorkspaceCopy $plan (Join-Path $root 'changed-copy') 'E:' 'CREATE DEVELOPMENT SOURCE'}
    if(Test-Path -LiteralPath (Join-Path $root 'changed-copy')){throw 'Changed-source plan incorrectly finalized.'}
    Write-Host 'PASS: actual disposable copy, final verification, originals retained, manifest, overwrite/approval and changed-source refusal.'
    $ready=Get-PSDevelopmentReadiness ([pscustomobject]@{Inventory='PASS';Conflicts='PASS'})
    if($ready.Score -ne 25 -or $ready.Status -ne 'EVIDENCE_INCOMPLETE'){throw 'Assembly improperly credited build or complete source.'}
    $script:PassedRoots=@()
    function Show-PSDevelopmentAssembly($Roots){$script:PassedRoots=@($Roots)}
    $script:Answers=New-Object 'System.Collections.Generic.Queue[string]'
    foreach($answer in @('2',$dev,'development','2',$test,'testing','6','0')){$script:Answers.Enqueue($answer)}
    function Read-Host([string]$Prompt){if(-not $script:Answers.Count){throw 'Unexpected prompt'};return $script:Answers.Dequeue()}
    Show-PSDevelopmentWorkspaceBuilder
    if($script:Answers.Count -or $script:PassedRoots.Count -ne 2 -or $script:PassedRoots[0].Role -ne 'development'){throw 'Actual workspace assembly menu route failed.'}
    Write-Host 'PASS: actual independent Builder option 6 opens selected two-root assembly; readiness remains evidence-based.'
}finally{if(Test-Path -LiteralPath $root -PathType Container){[IO.Directory]::Delete($root,$true)}}
if(Test-Path -LiteralPath $root){throw 'Fixture cleanup incomplete.'}
Write-Host 'PASS: A23B copy-only workspace fixture completed.'
