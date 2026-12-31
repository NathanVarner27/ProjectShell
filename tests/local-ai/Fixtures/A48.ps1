$ErrorActionPreference='Stop'
$tokens=$null;$errors=$null
$src=[string]$payload.sources.'ProjectShell.OpenCode.ps1'
$ast=[Management.Automation.Language.Parser]::ParseInput($src,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw ('Actual source parse failed: '+($errors|Out-String))}
foreach($name in @('Get-PSAI48PrerequisiteIssues','Get-PSAI48HandlerState','Confirm-PSAI48LaunchPrerequisites','Get-PSAI48VerifiedTuiChoices','New-PSOpenCodeOllamaChildEnvironment')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq $name},$true))
    if($f.Count -ne 1){throw ('Missing actual function '+$name)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
function Check([bool]$ok,[string]$label){if(-not $ok){throw ('FAIL: '+$label)};Write-Host ('PASS: '+$label)}
$script:d=[pscustomobject]@{DevToolsRoot='D:\Fixture';OpenCode='D:\Tools\opencode.exe';Ollama='D:\Tools\ollama.exe';Models='D:\Models';ModelsDirectoryExists=$true}
$script:listener=$false;$script:engine=$false;$script:ownerOK=$true;$script:apiOK=$true;$script:busy=$false;$script:installed=@('qwen2.5-coder:7b');$script:starts=0;$script:pulls=0;$script:links=0;$script:setup=0;$script:apiCalls=0;$script:approveStart=$false;$script:nodeOK=$true
$script:responses=New-Object 'System.Collections.Generic.Queue[string]'
function Read-Host {param([string]$Prompt) if($script:responses.Count){return $script:responses.Dequeue()};return ''}
function Get-ProjectShellOpenCodeDiscovery {return $script:d}
function Show-PSAI48DependencyInventory {param($Discovery,[switch]$RequireOpenCode,[switch]$RequireLocal,[switch]$RequireNode)}
function Resolve-PSAI29LocalPath {param($Path,$Kind) if(-not $Path){throw 'Missing fixture path'};return $Path}
function Assert-PSOpenCodeManagedStoragePath {param($Path) if(-not $Path -or $Path -match '^C:'){throw 'Refused fixture path'}}
function Assert-ProjectShellAIPathChain {param($Path) if(-not $Path){throw 'Missing fixture path'}}
function Find-ProjectShellAIApplication {param($Candidates,$Names) if($script:nodeOK){return ('D:\Tools\'+$Names[0])}}
function Test-Path {param($LiteralPath,$PathType) return $true}
function Get-NetTCPConnection {param($State,$ErrorAction) if($script:listener){[pscustomobject]@{LocalPort=11434;LocalAddress='127.0.0.1';OwningProcess=123}}}
function Get-CimInstance {param($ClassName,$ErrorAction) if($script:engine){[pscustomobject]@{Name='ollama.exe'}}}
function Assert-PSOpenCodeInteractiveListener {param($Discovery) if(-not $script:ownerOK){throw 'Wrong listener owner'}}
function Get-ProjectShellLocalOllamaState {$script:apiCalls++;[pscustomobject]@{Reachable=$script:apiOK;Installed=$script:installed;Running=$(if($script:busy){@('busy-model')}else{@()});Error='Fixture error'}}
function Show-PSAI29ConnectHandler {param($Discovery) $script:starts++;if($script:approveStart){$script:listener=$true}}
function Show-PSAI29AdditiveModelPull {$script:pulls++;$script:installed=@('qwen2.5-coder:7b')}
function Show-PSAI29LinkExisting {$script:links++;$script:d.OpenCode='D:\Linked\opencode.exe'}
function Show-PSAcquisitionMenu {param($Project) $script:setup++;$script:nodeOK=$true}
function Start-Process {throw 'No real process permitted'}
function Invoke-ProjectShellAILocalRequest {throw 'No actual API permitted'}
$p=[pscustomobject]@{Name='Fixture'}
Check ((Get-PSAI48HandlerState $script:d).State -ceq 'STOPPED') 'Absent listener detected without attempting API'
Check ($script:apiCalls -eq 0) 'Absent listener never contacted'
$script:d.OpenCode=''
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireOpenCode
Check (-not $r -and $script:starts -eq 0) 'Missing required OpenCode cancellation'
$script:responses.Enqueue('1')
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireOpenCode
Check ($r.OpenCode -ceq 'D:\Linked\opencode.exe' -and $script:links -eq 1 -and $script:starts -eq 0) 'Link and rediscover without handler startup in interface-only'
$script:nodeOK=$false
$script:responses.Enqueue('2')
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireOpenCode -RequireNode
Check ($r -and $script:setup -eq 1) 'Native controls require Node/npm; guided routes rediscover'
$script:d.OpenCode='';$script:nodeOK=$false
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal -Model 'qwen2.5-coder:7b'
Check (-not $r -and $script:starts -eq 1) 'Stopped handler offers approved startup; cancellation blocks launch'
$script:approveStart=$true
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal -Model 'qwen2.5-coder:7b'
Check ($r -and $script:starts -eq 2 -and $script:links -eq 1 -and $script:setup -eq 1) 'Direct local coding needs neither OpenCode nor Node; verified startup proceeds'
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal -Model 'qwen2.5-coder:7b'
Check ($r -and $script:starts -eq 2) 'Existing verified handler reused, no duplicate start'
$script:ownerOK=$false
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal
Check (-not $r -and $script:starts -eq 2) 'Wrong listener owner blocked without startup'
$script:ownerOK=$true;$script:apiOK=$false
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal
Check (-not $r -and $script:starts -eq 2) 'Unreachable existing listener blocked without retry'
$script:apiOK=$true;$script:busy=$true
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal
Check (-not $r -and $script:starts -eq 2) 'Busy model refused without stop/start'
$script:busy=$false;$script:installed=@('qwen3:0.6b')
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal -Model 'qwen2.5-coder:7b'
Check (-not $r -and $script:pulls -eq 0) 'Missing model decline blocks launch without pull'
$script:responses.Enqueue('y')
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal -Model 'qwen2.5-coder:7b'
Check ($r -and $script:pulls -eq 1) 'Reviewed acquisition callback and exact rediscovery'
$script:listener=$false;$script:engine=$true
$r=Confirm-PSAI48LaunchPrerequisites $p -RequireLocal
Check (-not $r -and $script:starts -eq 2) 'Engine without listener blocked, not duplicated'
function Get-ChildItem {param($LiteralPath,[switch]$Directory,$Filter,$ErrorAction) [pscustomobject]@{Name='wrong';FullName='D:\wrong'};[pscustomobject]@{Name='valid';FullName='D:\valid'}}
function Assert-PSNativeTuiDependencies {param($Root) if($Root -ne 'D:\valid'){throw 'Version mismatch'}}
$choices=@(Get-PSAI48VerifiedTuiChoices 'D:\Fixture')
Check ($choices.Count -eq 1 -and $choices[0].Name -ceq 'valid') 'Only already verified native dependency receipts listed'
$e=New-PSOpenCodeOllamaChildEnvironment 'D:\Fixture\Run' 'D:\Models' 'D:\ollama.exe'
Check ($e.OLLAMA_NOPRUNE -ceq '1' -and $e.OLLAMA_NO_CLOUD -ceq '1') 'Startup preserves shared model blobs and local-only environment'
foreach($name in @('Show-PSOpenCodeInteractiveLaunch','Show-PSOpenCodeInterfaceReview','Show-PSOpenCodeSyntheticInference','Show-PSOpenCodeNativeControlsReview','Show-PSAI29RunBenchmark','Show-PSAI30DirectBatch','Show-PSAI30DisposableCodingBenchmark','Show-PSAI40DirectReview')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq $name},$true))
    Check ($f.Count -eq 1 -and $f[0].Extent.Text -match 'Confirm-PSAI48LaunchPrerequisites') ('Actual route has preflight: '+$name)
}
Write-Host 'PASS: A48 launch preflight fixtures completed.'
