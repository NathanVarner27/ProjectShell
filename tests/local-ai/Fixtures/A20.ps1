
$ErrorActionPreference='Stop'
$t=$null;$e=$null
$a=[Management.Automation.Language.Parser]::ParseInput([string]$payload.sources.'ProjectShell.OpenCode.ps1',[ref]$t,[ref]$e)
if(@($e).Count){throw ($e|Out-String)}
foreach($n in @('Assert-PSOpenCodeManagedStoragePath','Get-PSOpenCodeStorageEventEvidence','Get-PSOpenCodeStorageAssessment','Get-PSOpenCodeProbePreflight','ConvertTo-PSOpenCodeReadSampleResult','Resolve-PSOpenCodeReadSamplePath','Invoke-PSOpenCodeBoundedReadSample','Show-PSOpenCodeStorageTools','Get-PSOpenCodeDestinationStatus','Get-PSOpenCodeStorageDestinationReview','Assert-PSOpenCodeEmergencyBackupEligibility','New-PSOpenCodeEmergencyBackupPlan','Write-PSOpenCodeEmergencyReceipt','Invoke-PSOpenCodeEmergencyCopyWorker','Show-PSOpenCodeEmergencyBackup','ConvertTo-PSOpenCodeStorageDashboard','Show-PSOpenCodeStorageDashboard','Get-PSOpenCodeStorageEventWindow','Group-PSOpenCodeStorageIncidentEvidence','Get-PSOpenCodeDependencyObservation','ConvertTo-PSOpenCodeDependencyReadiness','Show-PSOpenCodeIntelligentDiscovery','ConvertTo-PSOpenCodeOllamaStartupGate','New-PSOpenCodeOllamaChildEnvironment','Get-PSOpenCodeOllamaStartupEvidence','Show-PSOpenCodeGuidedOllamaStartup','Get-PSOpenCodeLocalModelCatalog','ConvertTo-PSOpenCodeModelScreen','Show-PSOpenCodeDetailedModelRecommendations','Get-PSOpenCodeDependencyRouteCatalog','ConvertTo-PSOpenCodeDependencyInstallPlan','Show-PSOpenCodeGuidedDependencyRoutes','ConvertTo-PSOpenCodeResourceReview','New-PSOpenCodeReadinessRow','ConvertTo-PSOpenCodeUnifiedReadiness','Get-PSOpenCodeProviderPreview')){
    $f=@($a.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n},$true))
    if($f.Count -ne 1){throw ('Missing helper '+$n)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}

function Get-Item { throw 'Fixture attempted real Get-Item.' }
function Get-ChildItem { throw 'Fixture attempted real Get-ChildItem.' }
function Get-Content { throw 'Fixture attempted real Get-Content.' }
function Get-Process { throw 'Fixture attempted real Get-Process.' }
function Get-CimInstance { throw 'Fixture attempted real CIM query.' }
function Start-Process { throw 'Fixture attempted real process launch.' }
function Stop-Process { throw 'Fixture attempted real process stop.' }
function Invoke-WebRequest { throw 'Fixture attempted network request.' }
function Invoke-RestMethod { throw 'Fixture attempted network request.' }
function Copy-Item { throw 'Fixture attempted real file copy.' }
function Set-Content { throw 'Fixture attempted real file write.' }
function New-Item { throw 'Fixture attempted real file creation.' }
function Remove-Item { throw 'Fixture attempted real file removal.' }

function Assert-ProjectShellAIPathChain($p){}
function Get-PSOpenCodeActiveProcesses {}
function Refuse($action){$blocked=$false;try{&$action}catch{$blocked=$true};if(-not $blocked){throw 'Expected refusal'}}
Refuse {Assert-PSOpenCodeManagedStoragePath 'C:\foo'}
Refuse {Assert-PSOpenCodeManagedStoragePath 'c:\foo\..\bar'}
Refuse {Assert-PSOpenCodeManagedStoragePath 'relative'}
Refuse {Assert-PSOpenCodeManagedStoragePath '\\server\share'}
$old=$env:LOCALAPPDATA
try{$env:LOCALAPPDATA='D:\actual-appdata';Refuse {Assert-PSOpenCodeManagedStoragePath 'D:\actual-appdata\x'}}finally{$env:LOCALAPPDATA=$old}
Assert-PSOpenCodeManagedStoragePath 'D:\fake\synthetic\AppData'
function Get-Partition {param($DriveLetter,$ErrorAction);[pscustomobject]@{Drive=$DriveLetter}}
function Get-Disk {[CmdletBinding()]param([Parameter(ValueFromPipeline=$true)]$InputObject);process{[pscustomobject]@{Number=1;HealthStatus='Healthy';OperationalStatus=@('Online');BusType='USB'}}}
function Get-WinEvent {param($FilterHashtable,$MaxEvents,$ErrorAction);if($FilterHashtable.ProviderName -eq 'disk'){$script:Events}elseif($FilterHashtable.ProviderName -eq 'UASPStor'){$script:USBEvents}}
$script:USBEvents=@();$script:Events=@()
$r=Get-PSOpenCodeProbePreflight 'D:\fake\opencode.exe' 'D:\fake\scratch'
if($r.State -ne 'READY' -or $r.Mapping[0].DiskNumber -ne 1 -or $r.Warnings.Count -ne 1){throw 'Mapping/warning fixture failed'}
$script:Events=@(
 [pscustomobject]@{Id=153;RecordId=10;TimeCreated=[datetime]::Now;Message='IO retried for Disk 1'},
 [pscustomobject]@{Id=153;RecordId=11;TimeCreated=[datetime]::Now;Message='IO retried for Disk 0'},
 [pscustomobject]@{Id=51;RecordId=12;TimeCreated=[datetime]::Now;Message='Unmapped device'}
)
$r=Get-PSOpenCodeStorageAssessment 'D:\fake\opencode.exe' 'D:\fake\scratch'
if($r.State -ne 'BLOCKED_STORAGE_EVENTS' -or $r.Events[0].Association -ne 'CURRENT_TARGET_NUMBER_MATCH' -or $r.Events[1].Association -ne 'OTHER_REPORTED_DISK_NUMBER' -or $r.Events[2].Association -ne 'UNMAPPED' -or $r.HistoricalIdentityVerified){throw 'Event evidence fixtures failed'}
Refuse {Get-PSOpenCodeProbePreflight 'D:\fake\opencode.exe' 'D:\fake\scratch'}
$script:Events=@($script:Events[1])
Refuse {Get-PSOpenCodeProbePreflight 'D:\fake\opencode.exe' 'D:\fake\scratch'}
$script:Events=@()
Refuse {Get-PSOpenCodeProbePreflight 'C:\fake\opencode.exe' 'D:\fake\scratch'}
Write-Host 'PASS: syntax, absolute non-C storage policy, AppData refusal, USB mapping, affected/other/unmapped event classification and conservative refusal'
$r=ConvertTo-PSOpenCodeReadSampleResult ([pscustomobject]@{Bytes=8388608;Seconds=8})
if($r.MiBPerSecond -ne 1 -or $r.Interpretation -notmatch '^SLOW_SAMPLE' -or $r.EngineExecuted -or $r.HealthVerified){throw 'Slow sample fixture failed'}
$r=ConvertTo-PSOpenCodeReadSampleResult ([pscustomobject]@{Bytes=8388608;Seconds=0.5})
if($r.MiBPerSecond -ne 16 -or $r.HealthVerified){throw 'Normal sample fixture failed'}
Refuse {ConvertTo-PSOpenCodeReadSampleResult ([pscustomobject]@{Bytes=100;Seconds=2})}
Refuse {ConvertTo-PSOpenCodeReadSampleResult ([pscustomobject]@{Bytes=8388608;Seconds=0})}
Write-Host 'PASS: bounded read-result validation and heuristic advisory fixtures; no executable read or worker started'

# Pure recommendation fixtures: never query a real drive or write a destination.
function Test-DestinationRow($letter,$disk,$bus,$free){
    [pscustomobject]@{Drive=$letter;DiskNumber=$disk;BusType=$bus;Health='Healthy';Online=$true;VolumeHealth='Healthy';VolumeOK=$true;DriveType='Fixed';FileSystem='NTFS';FreeBytes=$free}
}
$tests=@(
 @{Row=(Test-DestinationRow 'C' 0 'NVMe' 50GB);Expected='EXCLUDED_SYSTEM'},
 @{Row=(Test-DestinationRow 'R' 0 'NVMe' 50GB);Expected='EXCLUDED_SYSTEM'},
 @{Row=(Test-DestinationRow 'D' 1 'USB' 800GB);Expected='CURRENT_SOURCE_DISK'},
 @{Row=(Test-DestinationRow 'R' 3 'File Backed Virtual' 50GB);Expected='UNVERIFIED_BACKING'},
 @{Row=(Test-DestinationRow 'E' 2 'USB' 100GB);Expected='POTENTIAL_SEPARATE_DISK'},
 @{Row=(Test-DestinationRow 'F' 3 'USB' 100MB);Expected='LOW_SPACE'}
)
foreach($test in $tests){
    $r=Get-PSOpenCodeDestinationStatus $test.Row @(1) 0
    if($r.Recommendation -ne $test.Expected -or $r.Approved){throw ('Destination fixture failed: '+$test.Row.Drive)}
}
$row=Test-DestinationRow 'E' 2 'USB' 100GB;$row.Health='Unhealthy'
if((Get-PSOpenCodeDestinationStatus $row @(1) 0).Recommendation -ne 'UNAVAILABLE'){throw 'Unhealthy volume recommended.'}
$row=Test-DestinationRow 'E' 2 'USB' 100GB;$row.FileSystem='exFAT'
if((Get-PSOpenCodeDestinationStatus $row @(1) 0).Recommendation -ne 'FILESYSTEM_REVIEW'){throw 'Filesystem review missing.'}
Write-Host 'PASS: excluded C/system disk, source disk, virtual backing, low-space, unhealthy and filesystem review fixtures; potential candidates never approved'

$plan=[pscustomobject]@{TargetDrive='E';SystemDisk=0;SourceDisk=1;TargetDisk=2;Recommendation='POTENTIAL_SEPARATE_DISK';Approved=$false;Bytes=100;FreeBytes=1GB}
Assert-PSOpenCodeEmergencyBackupEligibility $plan @()
Assert-PSOpenCodeEmergencyBackupEligibility $plan @([pscustomobject]@{ReportedDiskNumber=1})
Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @([pscustomobject]@{ReportedDiskNumber=2})}
Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @([pscustomobject]@{ReportedDiskNumber=$null})}
$plan.TargetDrive='C';Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()};$plan.TargetDrive='E'
$plan.TargetDisk=1;Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()};$plan.TargetDisk=2
$plan.TargetDisk=0;Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()};$plan.TargetDisk=2
$plan.Bytes=17MB;Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()};$plan.Bytes=100
$plan.FreeBytes=100;Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()};$plan.FreeBytes=1GB
$plan.Recommendation='UNVERIFIED_BACKING';Refuse {Assert-PSOpenCodeEmergencyBackupEligibility $plan @()}
Write-Host 'PASS: emergency backup destination/size/event refusal fixtures; no copy or worker started'




# Dashboard uses only supplied synthetic observations; no live scan, read or write.
$a0=[pscustomobject]@{State='READY';Mapping=@([pscustomobject]@{Drive='D';DiskNumber=1});Events=@();Warnings=@('USB advisory')}
$candidate=[pscustomobject]@{Drive='E:';Recommendation='POTENTIAL_SEPARATE_DISK';Approved=$false}
$v0=[pscustomobject]@{StorageEvidenceState='READY';Destinations=@($candidate)}
$p0=[pscustomobject]@{QueryOK=$true;Count=0}
$r=ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0
if($r.Readiness -ne 'VALIDATION_PENDING' -or $r.CandidateCount -ne 1 -or $r.LaunchEnabled -or $r.HealthVerified -or $r.BackupVerified -or $r.CompatibilityVerified -or $r.ReadSamplePerformed -or $r.EngineExecuted){throw 'Dashboard readiness fixture failed'}
$a0.State='BLOCKED_STORAGE_EVENTS';$r=ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0
if($r.Readiness -ne 'BLOCKED_STORAGE_EVENTS' -or $r.LaunchEnabled){throw 'Event gate fixture failed'}
$a0.State='READY';$v0.StorageEvidenceState='BLOCKED_STORAGE_EVENTS'
if((ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0).Readiness -ne 'BLOCKED_STORAGE_EVENTS'){throw 'Changed event evidence fixture failed'}
$v0.StorageEvidenceState='READY'
if((ConvertTo-PSOpenCodeStorageDashboard $null $v0 $p0).Readiness -ne 'BLOCKED_UNVERIFIED'){throw 'Missing storage fixture failed'}
if((ConvertTo-PSOpenCodeStorageDashboard $a0 $null $p0).Readiness -ne 'BLOCKED_UNVERIFIED'){throw 'Missing destination fixture failed'}
$p0.Count=1
if((ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0).Readiness -ne 'BLOCKED_ACTIVE_PROCESS'){throw 'Active process fixture failed'}
$p0.Count=0;$p0.QueryOK=$false
if((ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0).Readiness -ne 'BLOCKED_UNVERIFIED'){throw 'Unavailable process fixture failed'}
$p0.QueryOK=$true;$v0.Destinations=@()
if((ConvertTo-PSOpenCodeStorageDashboard $a0 $v0 $p0).Readiness -ne 'BACKUP_DESTINATION_REQUIRED'){throw 'Missing backup candidate fixture failed'}
Write-Host 'PASS: dashboard state precedence, inconsistent/unavailable evidence, active process and backup candidate fixtures; no launch authorization'

$stamp=[datetime]'2026-12-28T10:15:03'
$script:USBEvents=@([pscustomobject]@{ProviderName='UASPStor';Id=129;RecordId=30;TimeCreated=$stamp;Message='Reset on Disk 1'})
$script:Events=@()
$r=Get-PSOpenCodeStorageAssessment 'D:\fake\opencode.exe' 'D:\fake\scratch'
if($r.State -ne 'BLOCKED_STORAGE_EVENTS' -or $r.Events[0].Provider -ne 'UASPStor' -or $r.Events[0].Association -ne 'UNMAPPED' -or $null -ne $r.Events[0].ReportedDiskNumber){throw 'USB reset gate fixture failed'}
Refuse {Get-PSOpenCodeProbePreflight 'D:\fake\opencode.exe' 'D:\fake\scratch'}
$script:Events=@([pscustomobject]@{ProviderName='disk';Id=153;RecordId=31;TimeCreated=$stamp;Message='IO retried for Disk 1'})
$r=Get-PSOpenCodeStorageAssessment 'D:\fake\opencode.exe' 'D:\fake\scratch'
$group=@(Group-PSOpenCodeStorageIncidentEvidence $r.Events)
if($group.Count -ne 1 -or $group[0].SampleCount -ne 2 -or $group[0].CauseVerified -or $group[0].Advisory -notmatch 'Reset and I/O retry'){throw 'Same-minute evidence grouping fixture failed'}
$script:USBEvents=@();$script:Events=@()
Write-Host 'PASS: USB reset refusal, unmapped recovery evidence, temporal grouping without causal attribution'

$op=[pscustomobject]@{State='FILE_DETECTED';Path='D:\fake\opencode.exe'}
$ol=[pscustomobject]@{State='FILE_DETECTED';Path='D:\fake\ollama.exe'}
$r=ConvertTo-PSOpenCodeDependencyReadiness $op $ol 'DIRECTORY_DETECTED' @() $true 'BLOCKED_STORAGE_EVENTS'
if($r.OllamaProcessState -ne 'NO_OLLAMA_PROCESS_DETECTED' -or $r.LocalAPI -ne 'SKIPPED_STORAGE_GATE' -or $r.InstalledModels -ne 'UNKNOWN' -or $r.LaunchEnabled -or $r.InstallAuthorized -or $r.EngineExecuted){throw 'Detected but stopped Ollama fixture failed'}
$r=ConvertTo-PSOpenCodeDependencyReadiness $op $ol 'DIRECTORY_DETECTED' @([pscustomobject]@{ExecutablePath='D:\fake\ollama.exe'}) $true 'READY'
if($r.OllamaProcessState -ne 'DEDICATED_OLLAMA_PROCESS_DETECTED' -or $r.LocalAPI -ne 'UNTESTED' -or $r.InstalledModels -ne 'UNKNOWN'){throw 'Dedicated process fixture failed'}
$r=ConvertTo-PSOpenCodeDependencyReadiness $op $ol 'DIRECTORY_DETECTED' @([pscustomobject]@{ExecutablePath='C:\other\ollama.exe'}) $true 'READY'
if($r.OllamaProcessState -ne 'OLLAMA_PROCESS_IDENTITY_UNVERIFIED'){throw 'Different process path fixture failed'}
$r=ConvertTo-PSOpenCodeDependencyReadiness $op $ol 'DIRECTORY_DETECTED' @() $false 'UNVERIFIED'
if($r.OllamaProcessState -ne 'UNVERIFIED' -or $r.LocalAPI -ne 'SKIPPED_STORAGE_GATE'){throw 'Unavailable process fixture failed'}
$r=Get-PSOpenCodeDependencyObservation 'Ollama' 'Required' 'C:\fake\ollama.exe' $true
if($r.State -ne 'PATH_UNVERIFIED' -or $r.Executed){throw 'C policy fixture failed'}
$r=Get-PSOpenCodeDependencyObservation 'Ollama' 'Required' '' $true
if($r.State -ne 'NOT_DETECTED'){throw 'Missing candidate fixture failed'}
Write-Host 'PASS: dependency states, dedicated process identity, unavailable evidence, model uncertainty and no managed C: fallback'

$e=[pscustomobject]@{PathVerified=$true;StorageState='READY';BackupConfirmed=$true;BackupCandidate=$true;ProcessQueryOK=$true;ActiveProcesses=@();PortQueryOK=$true;PortOccupied=$false;FreeRAMGB=2.52}
if((ConvertTo-PSOpenCodeOllamaStartupGate $e) -ne 'ELIGIBLE_FOR_EXPLICIT_START'){throw 'Startup gate eligible fixture failed'}
foreach($fixture in @(
 @{Field='PathVerified';Value=$false;Expected='BLOCKED_PATH'},
 @{Field='StorageState';Value='BLOCKED_STORAGE_EVENTS';Expected='BLOCKED_STORAGE'},
 @{Field='BackupConfirmed';Value=$false;Expected='BLOCKED_BACKUP'},
 @{Field='BackupCandidate';Value=$false;Expected='BLOCKED_BACKUP'},
 @{Field='ProcessQueryOK';Value=$false;Expected='BLOCKED_PROCESS'},
 @{Field='ActiveProcesses';Value=@([pscustomobject]@{Name='ollama.exe'});Expected='BLOCKED_PROCESS'},
 @{Field='PortQueryOK';Value=$false;Expected='BLOCKED_PORT'},
 @{Field='PortOccupied';Value=$true;Expected='BLOCKED_PORT'},
 @{Field='FreeRAMGB';Value=2.09;Expected='BLOCKED_RAM'},
 @{Field='FreeRAMGB';Value=$null;Expected='BLOCKED_RAM'}
)){
 $key=$fixture.Field;$old=$e.$key;$e.$key=$fixture.Value
 if((ConvertTo-PSOpenCodeOllamaStartupGate $e) -ne $fixture.Expected){throw ('Startup refusal fixture failed: '+$key)}
 $e.$key=$old
}
$parentHome=$env:USERPROFILE
$child=New-PSOpenCodeOllamaChildEnvironment 'D:\fake\runtime\run' 'D:\fake\models' 'D:\fake\ollama.exe'
if($child.OLLAMA_NO_CLOUD -ne '1' -or $child.OLLAMA_HOST -ne '127.0.0.1:11434' -or $child.OLLAMA_NUM_PARALLEL -ne '1' -or $child.OLLAMA_MAX_LOADED_MODELS -ne '1' -or $child.OLLAMA_MODELS -ne 'D:\fake\models' -or $child.USERPROFILE -ne 'D:\fake\runtime\run\Home' -or $env:USERPROFILE -cne $parentHome){throw 'Child environment fixture failed'}
if($child.ContainsKey('OLLAMA_API_KEY') -or $child.ContainsKey('HTTP_PROXY')){throw 'Inherited cloud/proxy configuration fixture failed'}
Write-Host 'PASS: startup refusal matrix and isolated local-only child environment fixtures; preview does not launch'

$h=[pscustomobject]@{RAMGB=7.84;FreeRAMGB=2.09;MeasuredGPUs=@([pscustomobject]@{Name='GTX 1650';TotalGB=4;FreeGB=3.84;Source='nvidia-smi'})}
$r=ConvertTo-PSOpenCodeModelScreen $h 'BLOCKED_STORAGE_EVENTS' $false @()
if($r.ActionGate -ne 'BLOCKED_STORAGE' -or $r.Models.Count -ne 6 -or $r.DownloadAuthorized -or $r.LaunchEnabled -or $r.BenchmarkPerformed -or $r.CloudFallback){throw 'Model screen storage gate fixture failed'}
if(@($r.Models|Where-Object {$_.Installed -ne 'UNKNOWN'}).Count){throw 'Unknown inventory fixture failed'}
$three=$r.Models|Where-Object {$_.Model -eq 'qwen2.5-coder:3b'}
$four=$r.Models|Where-Object {$_.Model -eq 'qwen3:4b'}
$seven=$r.Models|Where-Object {$_.Model -eq 'qwen2.5-coder:7b'}
if($three.GPUScreen -ne 'CANDIDATE' -or $four.GPUScreen -ne 'TIGHT' -or $seven.GPUScreen -ne 'OVER_BUDGET' -or $four.RAMScreen -ne 'OVER_BUDGET'){throw 'GTX 1650 screen fixture failed'}
if([math]::Abs($r.RAMBudgetGiB-0.84) -gt 0.000001 -or [math]::Abs($r.GPUBudgetGiB-3.34) -gt 0.000001){throw 'Fractional memory budget fixture failed'}
$low=[pscustomobject]@{RAMGB=7.84;FreeRAMGB=0.2;MeasuredGPUs=@([pscustomobject]@{Name='Fixture GPU';TotalGB=4;FreeGB=0.1;Source='nvidia-smi'})}
$clamped=ConvertTo-PSOpenCodeModelScreen $low 'READY'
if($clamped.RAMBudgetGiB -ne 0 -or $clamped.GPUBudgetGiB -ne 0 -or $clamped.ActionGate -ne 'BLOCKED_RAM' -or $clamped.LaunchEnabled){throw 'Memory budget zero-clamp fixture failed'}
$r=ConvertTo-PSOpenCodeModelScreen $h 'READY' $true @('qwen3:4b')
if($r.ActionGate -ne 'BLOCKED_RAM' -or ($r.Models|Where-Object {$_.Model -eq 'qwen3:4b'}).Installed -ne 'REPORTED_INSTALLED'){throw 'Low RAM/known inventory fixture failed'}
$h.FreeRAMGB=2.52;$r=ConvertTo-PSOpenCodeModelScreen $h 'READY' $false @()
if($r.ActionGate -ne 'VALIDATION_PENDING' -or $r.LaunchEnabled){throw 'No automatic launch fixture failed'}
$h.MeasuredGPUs=@();$r=ConvertTo-PSOpenCodeModelScreen $h 'READY'
if($null -ne $r.GPUBudgetGiB -or @($r.Models|Where-Object {$_.GPUScreen -ne 'UNKNOWN'}).Count){throw 'Unmeasured GPU fixture failed'}
$r=ConvertTo-PSOpenCodeModelScreen $null 'READY'
if($r.ActionGate -ne 'BLOCKED_RAM' -or @($r.Models|Where-Object {$_.RAMScreen -ne 'UNKNOWN'}).Count){throw 'Unavailable hardware fixture failed'}
Write-Host 'PASS: model-screen estimates, separate budgets, RAM/storage gates, inventory uncertainty and no launch/download authorization'

$catalog=@(Get-PSOpenCodeDependencyRouteCatalog)
if($catalog.Count -ne 6 -or @($catalog|Where-Object {$_.Required}).Count -ne 2){throw 'Route catalog fixture failed'}
$rt=$catalog|Where-Object {$_.Id -eq 'ollama'}
$obs=[pscustomobject]@{State='FILE_DETECTED';Path='D:\DevTools\Ollama\App\ollama.exe'}
$p=ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'BLOCKED_STORAGE_EVENTS' $true $true
if($p.Status -ne 'RETAIN_EXISTING' -or $p.WinGetId -ne 'Ollama.Ollama' -or $p.InstallAuthorized -or $p.Executed -or $p.ManagedDestinationVerified -or $p.BackupVerified -or $p.HashVerified){throw 'Retain-existing fixture failed'}
$obs.State='NOT_DETECTED';$obs.Path=''
$p=ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'BLOCKED_STORAGE_EVENTS' $false $false
if($p.Status -ne 'DEFER_STORAGE' -or $p.WinGet -ne 'MANAGER_NOT_DETECTED' -or $p.Chocolatey -ne 'MANAGER_NOT_DETECTED'){throw 'Missing tool/storage gate fixture failed'}
$obs.State='PATH_UNVERIFIED'
if((ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'READY' $true $true).Status -ne 'REVIEW_EXISTING_PATH'){throw 'Unverified path fixture failed'}
$obs.State='NOT_DETECTED'
$p=ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'READY' $true $true
if($p.Status -ne 'REVIEW_OFFICIAL_ARCHIVE' -or $p.InstallAuthorized){throw 'No automatic install fixture failed'}
$rt=$catalog|Where-Object {$_.Id -eq 'opencode'}
$p=ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'READY' $true $true
if($p.WinGetId -or $p.WinGet -ne 'UNVERIFIED_PACKAGE_REFERENCE'){throw 'Unverified OpenCode package route fixture failed'}
$rt=$catalog|Where-Object {$_.Id -eq 'git'}
if((ConvertTo-PSOpenCodeDependencyInstallPlan $rt $obs 'READY' $true $true).Status -ne 'OPTIONAL_REVIEW'){throw 'Optional dependency fixture failed'}
Write-Host 'PASS: retain existing, missing/unverified/optional dependency route states and dry-run authorization refusal'

# A20E synthetic policy tests: no real process scan, storage, network or launch.
$hw=[pscustomobject]@{RAMGB=7.84;FreeRAMGB=2.09;MeasuredGPUs=@([pscustomobject]@{Name='GTX 1650';Source='nvidia-smi';TotalGB=4;FreeGB=3.84});PageFileMB=9574;PageFileUsedMB=405}
$apps=@(
 [pscustomobject]@{Name='chrome';WorkingSetBytes=400MB},
 [pscustomobject]@{Name='chrome';WorkingSetBytes=700MB},
 [pscustomobject]@{Name='ChatGPT';WorkingSetBytes=800MB},
 [pscustomobject]@{Name='svchost';WorkingSetBytes=900MB},
 [pscustomobject]@{Name='code';WorkingSetBytes=$null}
)
$r=ConvertTo-PSOpenCodeResourceReview $hw 'BLOCKED_STORAGE_EVENTS' $apps $true
if($r.ActionGate -ne 'BLOCKED_STORAGE' -or $r.AdditionalRAMTargetGiB -ne 0.41 -or $r.ProposedContextTokens -ne 1024 -or $r.FreeGPUGiB -ne 3.84 -or $r.PageFileUsedMiB -ne 405){throw 'Constrained hardware/storage fixture failed'}
if($r.Applications.Count -ne 3 -or $r.Applications[0].Application -ne 'chrome' -or $r.Applications[0].WorkingSetMiB -ne 1100 -or $r.Applications[0].Processes -ne 2){throw 'Working-set group fixture failed'}
if(@($r.Applications|Where-Object {$_.Application -eq 'svchost'}).Count -or ($r.Applications|Where-Object {$_.Application -eq 'code'}).Measurement -ne 'INCOMPLETE' -or $r.ProcessesClosed -or $r.SettingsChanged -or $r.LaunchEnabled -or $r.DownloadAuthorized -or $r.CloudFallback -or $r.BenchmarkPerformed){throw 'Read-only/exclusion fixture failed'}
$r=ConvertTo-PSOpenCodeResourceReview $hw 'READY' $apps $true
if($r.ActionGate -ne 'BLOCKED_RAM'){throw 'RAM gate fixture failed'}
$hw.FreeRAMGB=2.52
$r=ConvertTo-PSOpenCodeResourceReview $hw 'READY' $apps $true
if($r.ActionGate -ne 'VALIDATION_PENDING' -or $r.AdditionalRAMTargetGiB -ne 0 -or $r.ProposedContextTokens -ne 2048 -or $r.LaunchEnabled){throw 'Adequate RAM never launches fixture failed'}
$engine=[pscustomobject]@{Name='ollama';WorkingSetBytes=500MB}
$r=ConvertTo-PSOpenCodeResourceReview $hw 'READY' (@($apps)+@($engine)) $true
if($r.ActionGate -ne 'REVIEW_ACTIVE_ENGINE' -or $r.ActiveEngineNames -notcontains 'ollama' -or @($r.Applications|Where-Object {$_.Application -eq 'ollama'}).Count){throw 'Active engine fixture failed'}
$r=ConvertTo-PSOpenCodeResourceReview $hw 'READY' $apps $false
if($r.ActionGate -ne 'BLOCKED_PROCESS_UNKNOWN' -or $r.Applications.Count){throw 'Unavailable process fixture failed'}
$r=ConvertTo-PSOpenCodeResourceReview $null 'READY' @() $true
if($r.ActionGate -ne 'BLOCKED_RAM' -or $null -ne $r.FreeRAMGiB -or $null -ne $r.AdditionalRAMTargetGiB){throw 'Unknown measurement fixture failed'}
$hw.FreeRAMGB=99;$hw.PageFileUsedMB=10000
$r=ConvertTo-PSOpenCodeResourceReview $hw 'READY' @() $true
if($r.RAMState -ne 'UNKNOWN' -or $null -ne $r.PageFileUsedMiB){throw 'Invalid observation fixture failed'}
Write-Host 'PASS: A20E resource pressure, working-set grouping, unknown readings, storage/engine gates and no automated resource changes'

# A20F readiness state precedence and fail-closed fixtures. No live queries.
$f=[pscustomobject]@{
 StorageState='READY';BackupConfirmed=$true;BackupCandidate=$true;OpenCodeState='FILE_DETECTED';OllamaState='FILE_DETECTED';ModelDirectoryState='DIRECTORY_DETECTED';PathVerified=$true;ProcessQueryOK=$true;ActiveProcesses=@();PortQueryOK=$true;PortOccupied=$false;FreeRAMGB=2.52
}
$r=ConvertTo-PSOpenCodeUnifiedReadiness $f
if($r.Status -ne 'VALIDATION_PENDING' -or $r.Rows.Count -ne 15 -or $r.ObservedCount -ne 8 -or $r.PendingCount -ne 7 -or $r.ReadyForAutonomousCoding -or $r.LaunchEnabled -or $r.InstallAuthorized -or $r.DownloadAuthorized -or $r.CloudFallback -or $r.EngineExecuted -or $r.ProjectChanged){throw 'A20F baseline/readiness lock fixture failed'}
if(($r.Rows|Where-Object {$_.Check -eq 'Independent backup'}).State -ne 'REPORTED' -or ($r.Rows|Where-Object {$_.Check -eq 'Installed model inventory'}).State -ne 'UNKNOWN' -or ($r.Rows|Where-Object {$_.Check -eq 'OpenCode compatibility'}).State -ne 'UNTESTED'){throw 'A20F evidence distinctions fixture failed'}
foreach($case in @(
 @{Name='StorageState';Value='BLOCKED_STORAGE_EVENTS';Status='BLOCKED_STORAGE'},
 @{Name='StorageState';Value='UNVERIFIED';Status='BLOCKED_STORAGE'},
 @{Name='BackupConfirmed';Value=$false;Status='BLOCKED_BACKUP'},
 @{Name='BackupCandidate';Value=$false;Status='BLOCKED_BACKUP'},
 @{Name='OpenCodeState';Value='NOT_DETECTED';Status='BLOCKED_PATHS'},
 @{Name='OllamaState';Value='PATH_UNVERIFIED';Status='BLOCKED_PATHS'},
 @{Name='ModelDirectoryState';Value='NOT_DETECTED';Status='BLOCKED_PATHS'},
 @{Name='PathVerified';Value=$false;Status='BLOCKED_PATHS'},
 @{Name='ProcessQueryOK';Value=$false;Status='BLOCKED_PROCESS'},
 @{Name='ActiveProcesses';Value=@([pscustomobject]@{Name='ollama.exe'});Status='BLOCKED_PROCESS'},
 @{Name='PortQueryOK';Value=$false;Status='BLOCKED_PORT'},
 @{Name='PortOccupied';Value=$null;Status='BLOCKED_PORT'},
 @{Name='PortOccupied';Value=$true;Status='BLOCKED_PORT'},
 @{Name='FreeRAMGB';Value=2.09;Status='BLOCKED_RAM'},
 @{Name='FreeRAMGB';Value=$null;Status='BLOCKED_RAM'},
 @{Name='FreeRAMGB';Value=[double]::PositiveInfinity;Status='BLOCKED_RAM'}
)){
 $key=$case.Name;$previous=$f.$key;$f.$key=$case.Value
 $r=ConvertTo-PSOpenCodeUnifiedReadiness $f
 if($r.Status -ne $case.Status -or $r.ReadyForAutonomousCoding -or $r.LaunchEnabled){throw ('A20F refusal fixture: '+$key)}
 $f.$key=$previous
}
$f.StorageState='BLOCKED_STORAGE_EVENTS';$f.BackupConfirmed=$false;$f.FreeRAMGB=2.09
$r=ConvertTo-PSOpenCodeUnifiedReadiness $f
if($r.Status -ne 'BLOCKED_STORAGE' -or ($r.Rows|Where-Object {$_.Check -eq 'Independent backup'}).State -ne 'PENDING' -or ($r.Rows|Where-Object {$_.Check -eq 'Available RAM'}).State -ne 'BLOCKED'){throw 'A20F preserves simultaneous blockers fixture failed'}
$r=ConvertTo-PSOpenCodeUnifiedReadiness $null
if($r.Status -ne 'BLOCKED_STORAGE' -or $r.ObservedCount -ne 0 -or $r.ReadyForAutonomousCoding){throw 'A20F missing observation fixture failed'}
Write-Host 'PASS: A20F unified checklist preserves simultaneous blockers; unknowns, reported backup and runtime tests remain distinct; launch locked.'

$p=Get-PSOpenCodeProviderPreview
if($p.contract -ne 'projectshell.provider-preview/v1' -or $p.host -ne 'projectshell' -or $p.active_provider -ne 'standalone' -or $p.status -ne 'PREVIEW_NOT_CONNECTED' -or $p.catalogue_required -or -not $p.no_automatic_install -or -not $p.no_cloud_fallback -or $p.resources.Count -ne 7 -or @($p.resources|Where-Object {$_.required_for_local_ai}).Count -ne 3){throw 'A20G provider contract fixture failed'}
if($p.ownership -notcontains 'shared' -or $p.ownership -notcontains 'private' -or $p.ownership -notcontains 'none' -or $p.supported_action -ne 'review-offer-only'){throw 'A20G scope fixture failed'}
Write-Host 'PASS: A20G optional provider preview; standalone remains active, no connection or execution.'
