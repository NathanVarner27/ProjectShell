$ErrorActionPreference='Stop'
$tokens=$null;$errors=$null
$src=[string]$payload.sources.'ProjectShell.OpenCode.ps1'
$ast=[Management.Automation.Language.Parser]::ParseInput($src,[ref]$tokens,[ref]$errors)
if(@($errors).Count){throw 'A50 actual source parse failed'}
function Check([bool]$ok,[string]$label){if(-not $ok){throw ('FAIL: '+$label)};Write-Host ('PASS: '+$label)}
foreach($name in @('Get-PSAI50HandlerBootstrap','New-PSAI50HandlerLauncher','Get-PSAI50StartedHandler')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq $name},$true))
    if($f.Count -ne 1){throw ('Missing actual function '+$name)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
$boot=Get-PSAI50HandlerBootstrap
$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseInput($boot,[ref]$t,[ref]$e)
Check (-not @($e).Count) 'Fixed hidden bootstrap parses'
$run=Join-Path ([string]$payload.fixture_root) 'A50-Handler'
$exe=Join-Path $run 'ollama.exe'
$null=New-Item -ItemType Directory -Path $run
$hash='A'*64
$childEnv=@{OLLAMA_NO_CLOUD='1';OLLAMA_NOPRUNE='1';OLLAMA_MODELS='D:\Models'}
$si=New-PSAI50HandlerLauncher $run $exe $hash $childEnv
Check ($si.CreateNoWindow -and -not $si.UseShellExecute -and $si.Arguments -match '^-NoLogo -NoProfile -NonInteractive -EncodedCommand ') 'Launcher lives outside OpenCode console'
$decoded=[Text.Encoding]::Unicode.GetString([Convert]::FromBase64String(($si.Arguments -split ' ')[-1]))
Check ($decoded -ceq $boot -and $boot.Contains("-RedirectStandardOutput (Join-Path `$run 'stdout.log')") -and $boot.Contains("-RedirectStandardError (Join-Path `$run 'stderr.log')")) 'Exact bootstrap logs both streams'
Check ($boot.Contains('$child.WaitForExit()') -and $boot.Contains('handler-exit.json') -and $boot.Contains('handler-start.json')) 'Persistent launcher manages streams and receipts'
Check ($si.EnvironmentVariables['PS_A50_EXE_SHA256'] -ceq $hash -and $si.EnvironmentVariables['OLLAMA_NO_CLOUD'] -ceq '1' -and $si.EnvironmentVariables['OLLAMA_NOPRUNE'] -ceq '1' -and $si.EnvironmentVariables.Count -eq 6) 'Only private reviewed child environment passed'
Check (-not (Get-PSAI50StartedHandler $run 123 $exe)) 'No receipt means no handler identity'
function Assert-ProjectShellAIPathChain {param($Path)}
$script:parent=123;$script:ownerPath=$exe;$script:started=[DateTime]::UtcNow
function Get-CimInstance {param($ClassName,$Filter,$ErrorAction) [pscustomobject]@{ParentProcessId=$script:parent;ExecutablePath=$script:ownerPath}}
function Get-Process {param($Id,$ErrorAction) [pscustomobject]@{Id=$Id;Path=$exe;StartTime=$script:started}}
$row=[ordered]@{Schema=1;LauncherPid=123;HandlerPid=456;StartUtcTicks=$script:started.Ticks}
$row|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $run 'handler-start.json') -Encoding UTF8
$p=Get-PSAI50StartedHandler $run 123 $exe
Check ($p.Id -eq 456) 'Exact child parent path and start time verified'
$script:parent=999;$rejected=$false
try{$null=Get-PSAI50StartedHandler $run 123 $exe}catch{$rejected=$true}
Check $rejected 'Unrelated listener process not trusted'
$script:parent=123;$rejected=$false
try{$null=Get-PSAI50StartedHandler $run 999 $exe}catch{$rejected=$true}
Check $rejected 'Wrong launcher receipt rejected'
$f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq 'Show-PSAI29ConnectHandler'},$true))
Check ($f.Count -eq 1 -and $f[0].Extent.Text.Contains('New-PSAI50HandlerLauncher') -and $f[0].Extent.Text.Contains('Get-PSAI50StartedHandler') -and $f[0].Extent.Text.Contains('Listener is not the just-started process')) 'Actual startup preserves verified listener ownership'
$f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq 'Show-PSOpenCodeNativeControlsReview'},$true))
Check ($f.Count -eq 1 -and $f[0].Extent.Text.Contains('Handler unavailable after interface exit')) 'Actual native route distinguishes handler loss from successful status'
Write-Host 'PASS: A50 isolated handler launch fixtures completed.'
