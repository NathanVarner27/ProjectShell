$ErrorActionPreference='Stop'
foreach($prop in $payload.sources.PSObject.Properties){
    $tokens=$null;$errors=$null
    $null=[Management.Automation.Language.Parser]::ParseInput([string]$prop.Value,[ref]$tokens,[ref]$errors)
    if(@($errors).Count){throw ('Source parse failed '+$prop.Name+': '+($errors|Out-String))}
}
. ([scriptblock]::Create([string]$payload.sources.'ProjectShell.Projects.ps1'))
. ([scriptblock]::Create([string]$payload.sources.'ProjectShell.Development.ps1'))
Write-Host 'PASS: all eight candidate modules parse; actual registry and development functions loaded.'
function Refuse($action){$blocked=$false;try{&$action|Out-Null}catch{$blocked=$true};if(-not $blocked){throw 'Expected refusal'}}
$root=Join-Path ([string]$payload.fixture_root) ('A25-Fixture-'+[guid]::NewGuid().ToString('N'))
if(Test-Path -LiteralPath $root){throw 'Fixture directory collision.'}
try{
  $a=Join-Path $root 'old-a';$b=Join-Path $root 'old-b';$dest=Join-Path $root 'assembled';$data=Join-Path $root 'registry';$other=Join-Path $root 'other'
  foreach($p in @($a,$b,$dest,$data,$other)){$null=[IO.Directory]::CreateDirectory($p)}
  [IO.File]::WriteAllText((Join-Path $a 'main.py'),'print("fixture")')
  [IO.File]::WriteAllText((Join-Path $b 'main.py'),'print("alternate")')
  [IO.File]::WriteAllText((Join-Path $b 'README.md'),'fixture docs')
  [IO.File]::Copy((Join-Path $a 'main.py'),(Join-Path $dest 'main.py'))
  [IO.File]::Copy((Join-Path $b 'README.md'),(Join-Path $dest 'README.md'))
  $roots=@([pscustomobject]@{Id=1;Path=$a;Role='development'},[pscustomobject]@{Id=2;Path=$b;Role='unknown'})
  $files=@(foreach($name in @('main.py','README.md')){$f=Get-Item -LiteralPath (Join-Path $dest $name);[pscustomobject]@{Relative=$name;Bytes=$f.Length;SHA256=(Get-PSDevelopmentSHA256 $f.FullName)}})
  $manifest=[ordered]@{Schema='ProjectShell-Workspace-v1';OriginalRoots=$roots;OriginalsPreserved=$true;SourceComplete=$false;Files=$files;OtherHeld=0;Excluded=@{}}
  $mf=Join-Path $dest 'ProjectShell-Workspace-Manifest.json'
  [IO.File]::WriteAllText($mf,($manifest|ConvertTo-Json -Depth 8))
  $e=[pscustomobject]@{Inventory='PASS';SourceScope='PASS';Conflicts='PASS';EntryPoint='PASS';Dependencies='PASS';Build='PASS';Tests='PASS';Documentation='PASS'}
  $runs=@(foreach($area in @('EntryPoint','Dependencies','Build','Tests')){[pscustomobject]@{Area=$area;State='PASS';ExitCode=0;UserVerified=$true;SourceUnchanged=$true;ExecutableSHA256=('a'*64)}})
  # These are synthetic evidence records to exercise the gate, not actual build/test passes.
  $receipt=Save-PSDevelopmentReadinessReceipt $root (Get-PSDevelopmentSHA256 $mf) $e $runs
  $review=Get-PSDevelopmentPromotionEvidence $dest $receipt @($a,$b)
  if($review.Files -ne 2 -or $review.Conflicts.Count -ne 1 -or $review.Readiness -ne 100){throw 'Promotion evidence mismatch.'}
  if((Get-PSDevelopmentPromotionEvidence $dest $receipt @($a,$b)).Fingerprint -cne $review.Fingerprint){throw 'Unstable evidence fingerprint.'}
  Refuse {Get-PSDevelopmentPromotionEvidence $dest $receipt @($a,$other)}
  $e.Tests='UNKNOWN';$bad=Save-PSDevelopmentReadinessReceipt $root (Get-PSDevelopmentSHA256 $mf) $e $runs
  Refuse {Get-PSDevelopmentPromotionEvidence $dest $bad @($a,$b)}
  [IO.File]::WriteAllText((Join-Path $b 'extra.py'),'pass')
  Refuse {Get-PSDevelopmentPromotionEvidence $dest $receipt @($a,$b)}
  [IO.File]::Delete((Join-Path $b 'extra.py'))
  [IO.File]::WriteAllText((Join-Path $dest 'main.py'),'changed')
  Refuse {Get-PSDevelopmentPromotionEvidence $dest $receipt @($a,$b)}
  [IO.File]::Copy((Join-Path $a 'main.py'),(Join-Path $dest 'main.py'),$true)
  Write-Host 'PASS: exact source/readiness binding, conflict display, changed/missing source and incomplete review refusal.'
  $p1=[pscustomobject]@{Id=[guid]::NewGuid().ToString('D');Name='Fixture project';StartDirectory=$a}
  $p2=[pscustomobject]@{Id=[guid]::NewGuid().ToString('D');Name='Other project';StartDirectory=$other}
  $r=New-PSUnifiedRegistry @($p1,$p2) @()
  $key=ConvertTo-PSUnifiedKey 'profile' $p1.Id
  $null=Add-PSUnifiedProjectLocation $r $key $b 'development'
  $r=Save-PSUnifiedRegistry $data $r 0
  $p=Resolve-PSUnifiedProject $r $key;$oldIds=@($p.Locations.Id)
  $plan=New-PSDevelopmentPromotionDraft $r $key $dest @($a,$b)
  Refuse {New-PSDevelopmentPromotionDraft $r $key $dest @($a)}
  Refuse {New-PSDevelopmentPromotionDraft $r $key $a @($a,$b)}
  Refuse {New-PSDevelopmentPromotionDraft $r $key $other @($a,$b)}
  Refuse {Invoke-PSDevelopmentPromotion $data $plan $review $receipt 'E:' ''}
  $saved=Save-PSUnifiedRegistry $data $plan.Draft $plan.ExpectedRevision $plan.Fingerprint
  $after=Resolve-PSUnifiedProject $saved $key
  if($after.Locations.Count -ne 1 -or $after.Locations[0].Role -cne 'development' -or $after.Locations[0].Path -ine $dest -or $after.PrimaryLocationId -cne $after.Locations[0].Id){throw 'Canonical registry readback mismatch.'}
  foreach($id in $oldIds){if($id -cnotin $after.Locations[0].Aliases){throw 'Old location ID lost.'}}
  if((Resolve-PSUnifiedProject $saved (ConvertTo-PSUnifiedKey 'profile' $p2.Id)).Locations[0].Path -ine $other){throw 'Other project changed.'}
  if(@(Get-ChildItem -LiteralPath (Join-Path $data 'Projects') -Filter 'registry-revision-*.bak').Count -ne 1){throw 'Expected registry revision backup.'}
  Refuse {Save-PSUnifiedRegistry $data $plan.Draft $plan.ExpectedRevision $plan.Fingerprint}
  if(-not [IO.File]::Exists((Join-Path $a 'main.py')) -or -not [IO.File]::Exists((Join-Path $b 'main.py'))){throw 'Original file lost.'}
  Write-Host 'PASS: actual atomic fixture registry save retires two paths, preserves aliases and unrelated project, writes backup, refuses stale revision; original trees retained.'
  $script:Opened=$false
  function Show-PSDevelopmentPromotion {$script:Opened=$true}
  $script:Answers=New-Object 'System.Collections.Generic.Queue[string]'
  foreach($answer in @('8','0')){$script:Answers.Enqueue($answer)}
  function Read-Host([string]$Prompt){if(-not $script:Answers.Count){throw 'Unexpected prompt'};return $script:Answers.Dequeue()}
  Show-PSDevelopmentWorkspaceBuilder
  if(-not $script:Opened -or $script:Answers.Count){throw 'Actual option 8 routing failed.'}
  Write-Host 'PASS: actual Workspace Builder option 8 opens promotion workflow.'
}finally{if(Test-Path -LiteralPath $root -PathType Container){[IO.Directory]::Delete($root,$true)}}
Write-Host 'PASS: A25 fixture completed; no real project or registry modified.'
