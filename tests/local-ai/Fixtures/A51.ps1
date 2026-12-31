$ErrorActionPreference='Stop'
$tokens=$null;$errors=$null
$src=[string]$payload.sources.'ProjectShell.OpenCode.ps1'
$ast=[Management.Automation.Language.Parser]::ParseInput($src,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw 'A51 source parse failed'}
function Check([bool]$ok,[string]$label){if(-not $ok){throw ('FAIL: '+$label)};Write-Host ('PASS: '+$label)}
foreach($name in @('Get-PSOpenCodeLocalModelCatalog','Get-PSAI51HandoffRows','Get-PSAI51HandoffContext','Select-PSAI51HandoffModel','Assert-PSAI51HandoffGate')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq $name},$true))
    if($f.Count -ne 1){throw ('Missing actual function '+$name)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
function Get-PSAI29MeasuredRecommendations {param($Plan,$Results) $Results}
$script:d=[pscustomobject]@{Ollama='D:\ollama.exe';OpenCode='D:\opencode.exe';Models='D:\Models'}
$script:o=[pscustomobject]@{Discovery=$script:d;Hardware=[pscustomobject]@{FreeRAMGB=5.2};Connected=$true;Running=@();Storage=[pscustomobject]@{State='READY'};Inventory=@()}
$script:plan=[pscustomobject]@{Hardware=$script:o.Hardware;Rows=@(
    [pscustomobject]@{Model='qwen3:0.6b';Installed=$true;Digest=('a'*64);EstimateGiB=1.49;Purpose='Diagnostic only';Decision='BENCHMARK_CANDIDATE'},
    [pscustomobject]@{Model='qwen2.5-coder:1.5b';Installed=$true;Digest=('b'*64);EstimateGiB=1.92;Purpose='Small coding candidate';Decision='BENCHMARK_CANDIDATE'},
    [pscustomobject]@{Model='qwen2.5-coder:7b';Installed=$true;Digest=('c'*64);EstimateGiB=5.36;Purpose='Larger coding candidate';Decision='BENCHMARK_CANDIDATE'},
    [pscustomobject]@{Model='unknown:cloud';Installed=$true;Digest=('d'*64);EstimateGiB=1.0;Purpose='Unreviewed';Decision='BENCHMARK_CANDIDATE'},
    [pscustomobject]@{Model='qwen3:4b';Installed=$false;Digest='';EstimateGiB=3.3;Purpose='Uninstalled';Decision='DOWNLOAD_CANDIDATE'}
)}
$script:saved=@([pscustomobject]@{Model='qwen2.5-coder:1.5b';Digest=('b'*64)})
function Get-PSAI29Observation {return $script:o}
function ConvertTo-PSAI29Plan {param($Hardware,$Storage,$Connected,$Inventory) return $script:plan}
function Read-PSAI29BenchmarkReceipts {param($Project) $script:saved}
function Assert-PSAI29BenchmarkGate {param($Observation,$Row)}
function Assert-PSAI30ExtendedContext {param($Observation,$Row)}
$rows=@(Get-PSAI51HandoffRows $script:plan $script:saved)
Check ($rows.Count -eq 3) 'Uninstalled and unreviewed cloud tags excluded'
Check (@($rows|Where-Object Decision -ceq 'ELIGIBLE').Count -eq 2) 'Small models screen in while 7B is over RAM budget'
Check ((@($rows|Where-Object Model -ceq 'qwen3:0.6b'))[0].Quality -ceq 'Diagnostic context only') 'Diagnostic model not labelled coding verified'
Check ((@($rows|Where-Object Model -ceq 'qwen2.5-coder:1.5b'))[0].CodingMicrobenchPassed) 'Exact microbenchmark result carried separately'
$script:o.Hardware.FreeRAMGB=8.0
$r=@(Get-PSAI51HandoffRows $script:plan $script:saved|Where-Object Model -ceq 'qwen2.5-coder:7b')
Check ($r[0].Decision -ceq '7B_BENCHMARK_REQUIRED') 'Existing 7B benchmark gate preserved'
$script:o.Hardware.FreeRAMGB=5.2
$script:responses=New-Object 'System.Collections.Generic.Queue[string]'
function Read-Host {param([string]$Prompt) if($script:responses.Count){return $script:responses.Dequeue()};return '0'}
$project=[pscustomobject]@{Name='Fixture'}
Check (-not(Select-PSAI51HandoffModel $project $script:d)) 'Selection cancellation never auto-falls back'
$script:responses.Enqueue('1')
$choice=Select-PSAI51HandoffModel $project $script:d
Check ($choice.Model -ceq 'qwen2.5-coder:1.5b') 'Verified direct coding candidate ranked first but explicitly selected'
Assert-PSAI51HandoffGate $project $script:d $choice
$script:plan.Rows[1].Digest='e'*64
$rejected=$false
try{Assert-PSAI51HandoffGate $project $script:d $choice}catch{$rejected=$true}
Check $rejected 'Changed model digest refused'
$script:plan.Rows[1].Digest='b'*64
$script:o.Hardware.FreeRAMGB=3.5
$rejected=$false
try{Assert-PSAI51HandoffGate $project $script:d $choice}catch{$rejected=$true}
Check $rejected 'Declining RAM refused before launch'
$f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq 'Show-PSOpenCodeNativeControlsReview'},$true))
Check ($f.Count -eq 1 -and $f[0].Extent.Text.Contains('Select-PSAI51HandoffModel') -and $f[0].Extent.Text.Contains('Assert-PSAI51HandoffGate')) 'Actual native route checks selected model repeatedly'
Check ($f[0].Extent.Text.Contains("config.permission.read='deny'") -and $f[0].Extent.Text.Contains("config.permission.glob='deny'")) 'Handoff preserves deny-only launch'
Write-Host 'PASS: A51 hardware-aware handoff model selection fixtures completed.'
