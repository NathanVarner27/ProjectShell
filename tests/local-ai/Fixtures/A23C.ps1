
$ErrorActionPreference='Stop'
$asts=@{}
foreach($prop in $payload.sources.PSObject.Properties){
    $tokens=$null;$errors=$null
    $a=[Management.Automation.Language.Parser]::ParseInput([string]$prop.Value,[ref]$tokens,[ref]$errors)
    if(@($errors).Count){throw ('Actual source parse failed '+$prop.Name+': '+($errors|Out-String))}
    $asts[$prop.Name]=$a
}
$ast=$asts['ProjectShell.Development.ps1']
foreach($n in @('Test-PSDevelopmentExcludedName','Get-PSDevelopmentFileKind','Resolve-PSDevelopmentRoot','Get-PSDevelopmentInventory','Get-PSDevelopmentReadiness','Show-PSDevelopmentWorkspaceBuilder','Assert-PSDevelopmentRelative','Get-PSDevelopmentSafeFile','Get-PSDevelopmentSHA256','Get-PSDevelopmentSnapshot','Quote-PSDevelopmentWindowsArg','New-PSDevelopmentCommandPlan','Invoke-PSDevelopmentEvidenceCommand','ConvertTo-PSDevelopmentCommandEvidence','Save-PSDevelopmentReadinessReceipt','Test-PSDevelopmentValidationBaseline')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n},$true))
    if($f.Count -ne 1){throw ('Missing helper '+$n)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
Write-Host 'PASS: all cumulative source modules and readiness functions parse.'
function Refuse($action){$blocked=$false;try{&$action|Out-Null}catch{$blocked=$true};if(-not $blocked){throw 'Expected refusal'}}
$base=[IO.Path]::GetFullPath([string]$payload.fixture_root)
$root=Join-Path $base ('A23C-Fixture-'+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $root){throw 'Fixture folder collision.'}
try{
    $source=Join-Path $root 'source'
    $null=[IO.Directory]::CreateDirectory($source)
    $path=Join-Path $source 'main.py'
    [IO.File]::WriteAllText($path,'print("fixture only")')
    $manifest=[ordered]@{Schema='ProjectShell-Workspace-v1';OriginalsPreserved=$true;SourceComplete=$false;OtherHeld=0;Excluded=@{};Files=@([pscustomobject]@{Relative='main.py';Bytes=([IO.FileInfo]::new($path)).Length;SHA256=(Get-PSDevelopmentSHA256 $path)})}
    [IO.File]::WriteAllText((Join-Path $source 'ProjectShell-Workspace-Manifest.json'),($manifest|ConvertTo-Json -Depth 6))
    $snapshot=Get-PSDevelopmentSnapshot $source
    if(-not $snapshot.InventoryVerified -or $snapshot.SourceComplete -or $snapshot.Files.Count -ne 1 -or -not(Test-PSDevelopmentValidationBaseline $snapshot $source)){throw 'Snapshot evidence mismatch.'}
    [IO.File]::WriteAllText($path,'changed')
    Refuse {Get-PSDevelopmentSnapshot $source}
    if(Test-PSDevelopmentValidationBaseline $snapshot $source){throw 'Changed baseline accepted.'}
    [IO.File]::WriteAllText($path,'print("fixture only")')
    $extra=Join-Path $source 'extra.py';[IO.File]::WriteAllText($extra,'pass')
    Refuse {Get-PSDevelopmentSnapshot $source}
    [IO.File]::Delete($extra)
    Write-Host 'PASS: verified actual source manifest; changed or unmanifested files refused.'
    # Fixed known local Python executable, not a project or third-party command.
    $exe=[string]$payload.python
    $arg='space "quote" tail\'
    $code='import sys,os; assert sys.argv[1] == ''space "quote" tail\\''; assert "FIXTURE_PRIVATE_TOKEN" not in os.environ; assert os.path.isdir(os.environ["TEMP"]); print("FIXTURE CHILD PASS"); sys.exit(0)'
    $old=$env:FIXTURE_PRIVATE_TOKEN;$env:FIXTURE_PRIVATE_TOKEN='synthetic-secret'
    try{
        $plan=New-PSDevelopmentCommandPlan 'Build' $exe @('-B','-c',$code,$arg) $source (Join-Path $root 'run1') 30
        Refuse {Invoke-PSDevelopmentEvidenceCommand $plan ''}
        if(Test-Path -LiteralPath $plan.RuntimeDirectory){throw 'Cancelled check created runtime.'}
        $r=Invoke-PSDevelopmentEvidenceCommand $plan 'RUN BUILD'
        if($r.State -cne 'EXIT_ZERO_REVIEW_REQUIRED' -or $r.ExitCode -ne 0){throw ('Fixed local child failure: '+$r.State)}
        if((ConvertTo-PSDevelopmentCommandEvidence $r $false $true) -ne 'PARTIAL' -or (ConvertTo-PSDevelopmentCommandEvidence $r $true $true) -ne 'PASS' -or (ConvertTo-PSDevelopmentCommandEvidence $r $true $false) -ne 'UNKNOWN'){throw 'Exit-zero result improperly credited.'}
        $plan2=New-PSDevelopmentCommandPlan 'Tests' $exe @('-B','-c','import sys; sys.exit(7)') $source (Join-Path $root 'run2') 30
        $r2=Invoke-PSDevelopmentEvidenceCommand $plan2 'RUN TESTS'
        if($r2.ExitCode -ne 7 -or (ConvertTo-PSDevelopmentCommandEvidence $r2 $true $true) -ne 'FAIL'){throw 'Nonzero result not failed.'}
    }finally{$env:FIXTURE_PRIVATE_TOKEN=$old}
    Write-Host 'PASS: real fixed local child, Windows argument quoting, isolated environment, cancel and actual nonzero exit; zero alone remains partial.'
    $e=[pscustomobject]@{Inventory='PASS';Conflicts='PASS';Build='PASS';Tests='FAIL'}
    $receipt=Save-PSDevelopmentReadinessReceipt $source $snapshot.ManifestSHA256 $e @([pscustomobject]@{Area='Build';State='PASS';ExitCode=0},[pscustomobject]@{Area='Tests';State='FAIL';ExitCode=7})
    $saved=[IO.File]::ReadAllText($receipt)|ConvertFrom-Json
    if($saved.ManifestSHA256 -cne $snapshot.ManifestSHA256 -or $saved.Score -ne 40 -or $saved.EvidenceCoverage -ne 55 -or $saved.Status -ne 'NOT_READY'){throw 'Readiness receipt evidence/score mismatch.'}
    Write-Host 'PASS: manifest-bound readiness receipt separates verified, failed and unknown areas.'
    $script:Opened=$false
    function Show-PSDevelopmentReadinessReview {$script:Opened=$true}
    $script:Answers=New-Object 'System.Collections.Generic.Queue[string]'
    foreach($answer in @('7','0')){$script:Answers.Enqueue($answer)}
    function Read-Host([string]$Prompt){if(-not $script:Answers.Count){throw 'Unexpected prompt'};return $script:Answers.Dequeue()}
    Show-PSDevelopmentWorkspaceBuilder
    if(-not $script:Opened -or $script:Answers.Count){throw 'Actual option 7 route failed.'}
    Write-Host 'PASS: actual independent Workspace Builder option 7 reaches readiness review.'
}finally{if(Test-Path -LiteralPath $root -PathType Container){[IO.Directory]::Delete($root,$true)}}
if(Test-Path -LiteralPath $root){throw 'Fixture cleanup incomplete.'}
Write-Host 'PASS: A23C readiness fixture completed.'
