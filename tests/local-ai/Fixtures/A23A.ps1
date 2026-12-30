
$ErrorActionPreference='Stop'
$asts=@{}
foreach($prop in $payload.sources.PSObject.Properties){
    $tokens=$null;$errors=$null
    $a=[Management.Automation.Language.Parser]::ParseInput([string]$prop.Value,[ref]$tokens,[ref]$errors)
    if(@($errors).Count){throw ('Actual source parse failed '+$prop.Name+': '+($errors|Out-String))}
    $asts[$prop.Name]=$a
}
Write-Host 'PASS: five cumulative modules and independent development module parse.'
$defs=@{
    'ProjectShell.Development.ps1'=@('Test-PSDevelopmentExcludedName','Get-PSDevelopmentFileKind','Resolve-PSDevelopmentRoot','Find-PSDevelopmentCandidateFolders','Get-PSDevelopmentInventory','Get-PSDevelopmentOverlap','Get-PSDevelopmentReadiness','Show-PSDevelopmentWorkspaceBuilder')
    'ProjectShell.ps1'=@('Show-Manager','Show-OpenProjectMenu')
}
foreach($key in $defs.Keys){
    $ast=$asts[$key]
    foreach($n in $defs[$key]){
        $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n},$true))
        if($f.Count -ne 1){throw ('Missing helper '+$n)}
        . ([scriptblock]::Create($f[0].Extent.Text))
    }
}
function Refuse($action){$blocked=$false;try{&$action|Out-Null}catch{$blocked=$true};if(-not $blocked){throw 'Expected refusal'}}
function Start-Process {throw 'Real process invocation forbidden.'}
function Invoke-WebRequest {throw 'Network forbidden.'}
function Invoke-RestMethod {throw 'Network forbidden.'}
function Get-Content {throw 'Content read forbidden during metadata fixtures.'}
function Get-FileHash {throw 'Content hashing forbidden during metadata fixtures.'}
$parent=[IO.Path]::GetFullPath([string]$payload.fixture_root).TrimEnd('\')
$root=Join-Path $parent ('A23A-Workspace-Fixture-'+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $root){throw 'Fixture root collision'}
try{
    $dev=Join-Path $root 'development';$test=Join-Path $root 'testing'
    $null=[IO.Directory]::CreateDirectory($dev);$null=[IO.Directory]::CreateDirectory($test)
    $null=[IO.Directory]::CreateDirectory((Join-Path $dev 'node_modules'))
    $null=[IO.Directory]::CreateDirectory((Join-Path $dev 'tests'))
    [IO.File]::WriteAllText((Join-Path $dev 'pyproject.toml'),'fixture')
    [IO.File]::WriteAllText((Join-Path $dev 'main.py'),'123')
    [IO.File]::WriteAllText((Join-Path $test 'main.py'),'different length')
    [IO.File]::WriteAllText((Join-Path $dev 'README.md'),'abc')
    [IO.File]::WriteAllText((Join-Path $test 'README.md'),'xyz')
    [IO.File]::WriteAllText((Join-Path $dev '.env'),'SYNTHETIC_PRIVATE_FIXTURE')
    [IO.File]::WriteAllText((Join-Path $dev 'node_modules\cached.js'),'not production source')
    [IO.File]::WriteAllText((Join-Path $dev 'tests\test_demo.py'),'fixture')
    $search=Find-PSDevelopmentCandidateFolders $root
    if($search.Candidates.Count -ne 1 -or $search.Candidates[0].Path -ine $dev -or $search.ContentsRead){throw 'Candidate discovery marker mismatch.'}
    $rows=@([pscustomobject]@{Path=$dev;Role='development'},[pscustomobject]@{Path=$test;Role='testing'})
    $inv=Get-PSDevelopmentInventory $rows
    if($inv.State -cne 'COMPLETE_SELECTED_SCOPE' -or $inv.Files.Count -ne 6 -or $inv.ContentsRead -or $inv.CopyAuthorized -or $inv.ScopeVerified -or $inv.Excluded.SENSITIVE_REVIEW -ne 1 -or $inv.Excluded.GENERATED_OR_SYSTEM_REVIEW -ne 1){throw ('Inventory fixture mismatch: '+($inv|ConvertTo-Json -Depth 5 -Compress))}
    if(@($inv.Files|Where-Object {$_.Relative -match '\.env|node_modules' -or $null -ne $_.SHA256}).Count){throw 'Excluded/sensitive paths or hashes leaked.'}
    $over=@(Get-PSDevelopmentOverlap $inv.Files)
    if($over.Count -ne 2 -or ($over|Where-Object Relative -eq 'main.py').Status -ne 'SIZE_CONFLICT' -or ($over|Where-Object Relative -eq 'README.md').Status -ne 'SAME_LENGTH_NEEDS_HASH'){throw 'Overlap distinction failed.'}
    $partial=Get-PSDevelopmentInventory $rows 1
    if($partial.State -ne 'PARTIAL' -or -not $partial.Limited){throw 'Entry cap not enforced.'}
    Refuse {Get-PSDevelopmentInventory @($rows[0],$rows[0])}
    Refuse {Get-PSDevelopmentInventory @($rows[0],[pscustomobject]@{Path=(Join-Path $dev 'tests');Role='unknown'})}
    Refuse {Resolve-PSDevelopmentRoot 'C:\'}
    Refuse {Resolve-PSDevelopmentRoot 'C:\Windows'}
    Write-Host 'PASS: real bounded candidate discovery and two-root metadata inventory; secret/cache excluded, collision and scope limits verified.'
    $r=Get-PSDevelopmentReadiness ([pscustomobject]@{Inventory='PASS';Conflicts='FAIL';Build='UNKNOWN'})
    if($r.Score -ne 10 -or $r.EvidenceCoverage -ne 25 -or $r.Status -ne 'NOT_READY' -or $r.ReadyForAutomaticBuild){throw 'Readiness evidence weights wrong.'}
    $empty=Get-PSDevelopmentReadiness $null
    if($empty.Score -ne 0 -or $empty.EvidenceCoverage -ne 0 -or $empty.Status -ne 'EVIDENCE_INCOMPLETE'){throw 'Unknown evidence not zero.'}
    $partialScore=Get-PSDevelopmentReadiness ([pscustomobject]@{Inventory='PARTIAL';Dependencies='PASS';Tests='UNKNOWN';Build=$true})
    if($partialScore.Score -ne 15 -or $partialScore.EvidenceCoverage -ne 15){throw 'Partial/invalid evidence earned points.'}
    Write-Host 'PASS: readiness score only rewards explicit verified evidence; partial and unknown remain uncredited.'
    # Exercise actual main menu and session routing with AI entirely disabled.
    $script:AIAvailable=$false;$script:UnifiedProjectsAvailable=$false;$script:DevelopmentAvailable=$true;$script:Desktop='Fixture';$script:Hits=@()
    $script:Entry=[pscustomobject]@{Id='11111111-1111-1111-1111-111111111111';Name='Fixture development';StartDirectory=$dev}
    function Read-Store {return $script:Entry}
    function Test-IsAdmin {return $false}
    function Get-ProfileById($id){return $script:Entry}
    function Set-ProjectShellLaunchContext($entry){}
    function Set-ProjectTitle($name){}
    function Show-PSDevelopmentWorkspaceBuilder($Entry=$null){$script:Hits+=@([pscustomobject]@{Entry=$Entry})}
    function Read-Host([string]$Prompt){if(-not $script:Answers.Count){throw 'Unexpected prompt'};return $script:Answers.Dequeue()}
    $script:Answers=New-Object 'System.Collections.Generic.Queue[string]'
    foreach($answer in @('19','0')){$script:Answers.Enqueue($answer)}
    Show-Manager
    if($script:Answers.Count){throw 'Manager route missed'}
    $script:Answers=New-Object 'System.Collections.Generic.Queue[string]'
    foreach($answer in @('12','0')){$script:Answers.Enqueue($answer)}
    Show-OpenProjectMenu $script:Entry.Id
    if($script:Answers.Count -or $script:Hits.Count -ne 2 -or $script:Hits[0].Entry -or $script:Hits[1].Entry.Id -ne $script:Entry.Id){throw 'Workspace Builder menu route mismatch.'}
    Write-Host 'PASS: actual manager 19 and project session 12 reach standalone workspace builder with AI disabled.'
}finally{
    if(Test-Path -LiteralPath $root -PathType Container){[IO.Directory]::Delete($root,$true)}
}
if(Test-Path -LiteralPath $root){throw 'Synthetic test cleanup failed.'}
Write-Host 'PASS: A23A metadata-only workspace review completed.'
