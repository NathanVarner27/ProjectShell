$ErrorActionPreference='Stop'
try{
    $root=$PSScriptRoot
    foreach($path in @(Get-ChildItem -LiteralPath (Join-Path $root 'App') -File -Filter '*.ps1')){
        $tokens=$null;$errors=$null
        $null=[Management.Automation.Language.Parser]::ParseFile($path.FullName,[ref]$tokens,[ref]$errors)
        if(@($errors).Count){throw ($path.Name+': '+($errors|ForEach-Object Message|Out-String))}
    }
    Write-Host 'PASS: all eight actual PowerShell modules parse.'
    . (Join-Path $root 'App\ProjectShell.AI.ps1')
    . (Join-Path $root 'App\ProjectShell.OpenCode.ps1')
    function Check([bool]$condition,[string]$label){if(-not $condition){throw $label};Write-Host ('PASS: '+$label)}
    $s=[pscustomobject]@{State='READY';FreeGiB=200;Reason='Fixture'}
    $h=[pscustomobject]@{CPU='Synthetic i5';RAMGB=15.84;FreeRAMGB=10.02;GPU='GTX 1650';GPUFreeGB=3.84;MeasuredGPUs=@([pscustomobject]@{Name='GTX 1650';Source='nvidia-smi';FreeGB=3.84;TotalGB=4})}
    $low=[pscustomobject]@{CPU='Synthetic i5';RAMGB=7.84;FreeRAMGB=1.4;GPU='GTX 1650';GPUFreeGB=3.84;MeasuredGPUs=$h.MeasuredGPUs}
    $tags=[pscustomobject]@{models=@(
      [pscustomobject]@{name='qwen3:4b';digest=('a'*64);size=2497293931},
      [pscustomobject]@{name='qwen3:0.6b';digest=('b'*64);size=522653767},
      [pscustomobject]@{name='qwen2.5-coder:7b';digest=('c'*64);size=4700000000},
      [pscustomobject]@{name='some-model:cloud';digest=('d'*64);size=1000;remote_model='x'},
      [pscustomobject]@{name='qwen3:1.7b';digest='wrong';size=1400000000}
    )}
    $inv=@(ConvertTo-PSAI29ModelInventory $tags)
    Check (@($inv|Where-Object LocalEvidence).Count -eq 3) 'local digests confirmed; cloud and invalid digest held'
    $plan=ConvertTo-PSAI29Plan $h $s $true $inv
    $four=@($plan.Rows|Where-Object Model -ceq 'qwen3:4b')[0]
    $seven=@($plan.Rows|Where-Object Model -ceq 'qwen2.5-coder:7b')[0]
    Check ($four.Decision -eq 'BENCHMARK_CANDIDATE' -and $seven.Decision -eq 'BENCHMARK_CANDIDATE' -and $seven.RAM -in @('CANDIDATE','TIGHT') -and $seven.GPU -eq 'OVER_BUDGET') '16 GiB fixture: CPU and GPU budgets remain separate; 4B and 7B benchmark candidates'
    Check (@($plan.Rows|Where-Object {$_.Model -eq 'qwen3:1.7b' -and $_.Decision -eq 'INSTALLED_IDENTITY_UNVERIFIED'}).Count -eq 1) 'invalid installed identity does not trigger download or benchmark'
    $lowPlan=ConvertTo-PSAI29Plan $low $s $true $inv
    $advice=Get-PSAI29UpgradeAdvice $lowPlan
    Check ($advice.CurrentCodingCandidates -eq 0 -and $advice.State -eq 'NO_CODING_CANDIDATE_IN_SCREEN' -and $advice.ReleaseRAMGiB -gt 0 -and $advice.IllustrativeInstalledRAMGiB -ge 8) 'low host RAM blocks even with free VRAM and yields provisional upgrade threshold'
    $blocked=ConvertTo-PSAI29Plan $h ([pscustomobject]@{State='BLOCKED_OR_UNKNOWN';FreeGiB=200}) $true $inv
    Check (@($blocked.Rows|Where-Object Decision -eq 'BENCHMARK_CANDIDATE').Count -eq 0) 'storage blocks benchmark regardless of memory'
    $missing=ConvertTo-PSAI29Plan $h $s $false @()
    Check (@($missing.Rows|Where-Object Decision -eq 'CONNECT_HANDLER').Count -gt 0) 'missing handler is a connection problem rather than a hardware failure'
    $small=ConvertTo-PSAI29Plan $h ([pscustomobject]@{State='READY';FreeGiB=0.25}) $true $inv
    Check (@($small.Rows|Where-Object Decision -eq 'DOWNLOAD_SPACE_UNVERIFIED_OR_LOW').Count -gt 0) 'insufficient download space is reported independently'
    $cases=@(Get-PSAI29BenchmarkCases)
    $caseResults=@(foreach($c in $cases){
        $answer=if($c.AnswerType -eq 'integer'){[int]$c.Expected}else{$c.Expected}
        $response=(@{answer=$answer}|ConvertTo-Json -Compress)
        ConvertTo-PSAI29CaseResult $c ([pscustomobject]@{response=$response;done=$true;done_reason='stop';eval_count=20;eval_duration=1000000000;load_duration=2000000000}) 3
    })
    Check (@($caseResults|Where-Object Pass).Count -eq 3) 'three deterministic Python microbenchmark cases score only exact requested answers'
    $bad=ConvertTo-PSAI29CaseResult $cases[0] ([pscustomobject]@{response='{"answer":10}';done=$true;done_reason='length';eval_count=512;eval_duration=1000000000}) 2
    Check (-not $bad.Pass -and $bad.State -ceq 'OUTPUT_LIMIT' -and $bad.AnswerCorrect) 'truncated answer cannot count as passing even if answer value matches'
    $wrong=ConvertTo-PSAI29CaseResult $cases[0] ([pscustomobject]@{response='{"answer":9}';done=$true;done_reason='stop'}) 2
    Check ($wrong.FormatCorrect -and -not $wrong.AnswerCorrect -and $wrong.State -ceq 'WRONG_ANSWER') 'valid JSON with incorrect value remains an incorrect answer'
    $malformed=ConvertTo-PSAI29CaseResult $cases[0] ([pscustomobject]@{response='{"answer":10,"answer":10}';done=$true;done_reason='stop'}) 2
    Check (-not $malformed.FormatCorrect -and $malformed.State -ceq 'INVALID_FORMAT') 'duplicate JSON fields refused'
    $extra=ConvertTo-PSAI29CaseResult $cases[0] ([pscustomobject]@{response='{"answer":10,"extra":1}';done=$true;done_reason='stop'}) 2
    Check (-not $extra.FormatCorrect) 'extra fields refused'
    $stringNumber=ConvertTo-PSAI29CaseResult $cases[0] ([pscustomobject]@{response='{"answer":"10"}';done=$true;done_reason='stop'}) 2
    Check (-not $stringNumber.FormatCorrect) 'integer answer is not accepted as a quoted string'
    $body=New-PSAI29BenchmarkBody $cases[0] 'qwen3:4b'
    Check ($body.options.num_predict -eq 512 -and $body.format.properties.answer.type -ceq 'integer' -and $null -eq $body.format.properties.answer.enum -and $null -eq $body.format.properties.answer.const -and $body.think -eq $false) '512 token cap and answer-shape-only JSON schema; no correct value embedded in schema'
    $reasonBody=New-PSAI29BenchmarkBody $cases[0] 'qwen3:4b' -Reasoning
    Check ($reasonBody.think -eq $true -and $reasonBody.options.num_predict -eq 1024 -and $reasonBody.options.num_ctx -eq 2048 -and $reasonBody.prompt -ceq $body.prompt) 'reasoning mode retains identical question/schema and context; independent 1024-token cap'
    $denied=$false
    try{$null=New-PSAI29BenchmarkBody $cases[0] 'qwen2.5-coder:1.5b' -Reasoning}catch{$denied=$true}
    Check $denied 'unreviewed reasoning mode refused'
    $reasonResults=@(foreach($c in $cases){
        $answer=if($c.AnswerType -eq 'integer'){[int]$c.Expected}else{$c.Expected}
        ConvertTo-PSAI29CaseResult $c ([pscustomobject]@{response=(@{answer=$answer}|ConvertTo-Json -Compress);thinking='fixture text not retained';done=$true;done_reason='stop';eval_count=50;eval_duration=1000000000;load_duration=2000000000}) 4
    })
    $reasonResult=New-PSAI29BenchmarkResult $four $reasonResults $h '' -Reasoning
    Check ($reasonResult.State -ceq 'MICROBENCH_PASS' -and $reasonResult.ThinkingCases -eq 3 -and $reasonResult.TotalWallSeconds -eq 12 -and ($reasonResult|ConvertTo-Json -Depth 8) -notmatch 'fixture text not retained') 'reasoning evidence only; final answers scored, raw reasoning not retained'
    Check (@(Get-PSAI29ReasoningRecommendations $plan @($reasonResult)).Count -eq 1 -and @(Get-PSAI29MeasuredRecommendations $plan @($reasonResult)).Count -eq 0) 'reasoning results ranked separately by end-to-end duration'
    $notObserved=New-PSAI29BenchmarkResult $four $caseResults $h '' -Reasoning
    Check ($notObserved.State -ceq 'MODE_UNVERIFIED' -and @(Get-PSAI29ReasoningRecommendations $plan @($notObserved)).Count -eq 0) 'unobserved thinking never counts as a verified reasoning-mode pass'
    $escaped=ConvertTo-PSAI29CaseResult $cases[1] ([pscustomobject]@{response='{"answer":"def double(n): return n * 2"}';done=$true;done_reason='stop';eval_count=20;eval_duration=1000000000}) 3
    Check ($escaped.Pass) 'single-line code string parsed and scored without execution'
    $fourResult=New-PSAI29BenchmarkResult $four $caseResults $h ''
    $sevenResult=New-PSAI29BenchmarkResult $seven $caseResults $h ''
    $sevenResult.MedianTokensPerSecond=10
    $rank=@(Get-PSAI29MeasuredRecommendations $plan @($fourResult,$sevenResult))
    Check ($rank.Count -eq 2 -and $rank[0].Model -ceq 'qwen3:4b' -and -not $rank[0].AutonomousCodingVerified) 'quality passes rank by measured generation speed, not claimed autonomous coding'
    $fourResult.Digest=('e'*64)
    Check (@(Get-PSAI29MeasuredRecommendations $plan @($fourResult)).Count -eq 0) 'changed model digest invalidates saved benchmark recommendation'
    $quotes=@([pscustomobject]@{Name='RAM';Cost=50;Compatible=$true;MeetsTarget=$true},[pscustomobject]@{Name='GPU';Cost=30;Compatible=$false;MeetsTarget=$true},[pscustomobject]@{Name='Other';Cost=200;Compatible=$true;MeetsTarget=$true})
    $budget=@(Get-PSAI29BudgetChoice $quotes 80)
    Check ($budget.Count -eq 1 -and $budget[0].Name -eq 'RAM') 'budget filter rejects incompatible and over-budget quotes'
    # Additive acquisition plan and readback fixtures. No server/start/download.
    function Refuses([scriptblock]$Block,[string]$Label){
        $refused=$false
        try{& $Block | Out-Null}catch{$refused=$true}
        Check $refused $Label
    }
    $clean=@($inv|Where-Object LocalEvidence)
    $obs=[pscustomobject]@{Connected=$true;Running=@();Storage=$s;Inventory=$clean;Hardware=$h;ServerIdentity='fixture-1';Store='D:\Fixture\Models';Executable='D:\Fixture\ollama.exe'}
    $new=Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'
    Check ($new.Model -ceq 'qwen2.5-coder:3b' -and $new.RequiredGiB -gt 4 -and $new.RequiredGiB -lt 5) 'new exact tag, independent download-space requirement'
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen3:4b'} 'installed tag update refused'
    Refuses {Get-PSAI29AdditivePlan $obs 'unreviewed:1b'} 'unreviewed tag refused'
    Refuses {Get-PSAI29AdditivePlan $obs 'QWEN3:4B'} 'case alias of installed tag refused'
    $obs.Inventory=$inv
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'unverified existing tag stops additive pull'
    $obs.Inventory=$clean;$obs.Connected=$false
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'unverified handler refused'
    $obs.Connected=$true;$obs.Running=@('qwen3:4b')
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'busy handler refused'
    $obs.Running=@();$obs.Storage=[pscustomobject]@{State='READY';FreeGiB=1}
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'low space refused'
    $obs.Storage=[pscustomobject]@{State='BLOCKED_OR_UNKNOWN';FreeGiB=200}
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'unhealthy or unknown storage refused'
    $obs.Storage=$s;$obs.Hardware=$low
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'host RAM floor refused'
    $obs.Hardware=$h
    $obs.Inventory=@()
    Refuses {Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b'} 'empty independent server store not attested'
    $obs|Add-Member -NotePropertyName OwnedHandler -NotePropertyValue $true
    Check ((Get-PSAI29AdditivePlan $obs 'qwen2.5-coder:3b').Model -ceq 'qwen2.5-coder:3b') 'empty explicitly started handler can acquire first model'
    $obs.OwnedHandler=$false;$obs.Inventory=$clean
    $extra=[pscustomobject]@{Model='qwen2.5-coder:3b';Digest=('e'*64);Bytes=1900000000;LocalEvidence=$true}
    $post=[pscustomobject]@{Inventory=@($clean)+@($extra);ServerIdentity='fixture-1';Store=$obs.Store;Executable=$obs.Executable}
    Assert-PSAI29AdditiveSame $obs $post 'qwen2.5-coder:3b'
    Check $true 'exact one-new-tag readback retains every previous identity'
    Refuses {Assert-PSAI29AdditiveSame $obs $post ''} 'concurrent inventory change before approval refused'
    $post.Inventory=@($clean|Select-Object -Skip 1)+@($extra)
    Refuses {Assert-PSAI29AdditiveSame $obs $post 'qwen2.5-coder:3b'} 'missing original tag refused'
    $post.Inventory=@($clean)+@($extra);$post.ServerIdentity='fixture-2'
    Refuses {Assert-PSAI29AdditiveSame $obs $post 'qwen2.5-coder:3b'} 'changed listener identity refused'
    $post.ServerIdentity='fixture-1'
    $replaced=[pscustomobject]@{Model=$clean[0].Model;Digest=('f'*64);Bytes=$clean[0].Bytes;LocalEvidence=$true}
    $post.Inventory=@($replaced)+@($clean|Select-Object -Skip 1)+@($extra)
    Refuses {Assert-PSAI29AdditiveSame $obs $post 'qwen2.5-coder:3b'} 'changed original model fingerprint refused'
    $manifest=Get-PSAI29AdditiveManifestPath 'C:\Fixture' 'qwen2.5-coder:3b'
    Check ($manifest -ieq 'C:\Fixture\manifests\registry.ollama.ai\library\qwen2.5-coder\3b') 'exact legacy manifest path is derived without filesystem writes'
    Refuses {Get-PSAI29AdditiveManifestPath 'C:\Fixture' '../model:3b'} 'manifest traversal refused'

    $allPaths=@(Get-PSAI29AdditiveManifestPaths 'C:\Fixture' 'qwen2.5-coder:3b')
    Check ($allPaths.Count -eq 3 -and $allPaths[0] -ieq 'C:\Fixture\manifests-v2\ollama.com\library\qwen2.5-coder\3b') 'v2 canonical and both legacy names checked'
    $fixture=Join-Path $PSScriptRoot ('R04-Manifest-Fixture-'+[guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($fixture)
    try{
        $blobs=Join-Path $fixture 'blobs';$null=[IO.Directory]::CreateDirectory($blobs)
        $utf=[Text.UTF8Encoding]::new($false)
        function Write-FixtureBlob([string]$Text,[string]$Kind){
            $temp=Join-Path $fixture ([guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllText($temp,$Text,$utf)
            $digest=(Get-PSReviewedFileSHA256 $temp).ToLowerInvariant()
            $length=(Get-Item -LiteralPath $temp).Length
            $blob=Join-Path $blobs ('sha256-'+$digest)
            [IO.File]::Move($temp,$blob)
            return [pscustomobject]@{mediaType=$Kind;digest=('sha256:'+$digest);size=$length}
        }
        $media='application/vnd.docker.distribution.manifest.v2+json'
        $config=Write-FixtureBlob '{"fixture":true}' 'application/vnd.docker.container.image.v1+json'
        $layer=Write-FixtureBlob 'synthetic model content' 'application/vnd.ollama.image.model'
        $child=[ordered]@{schemaVersion=2;mediaType=$media;config=$config;layers=@($layer)}
        $ref=Write-FixtureBlob ($child|ConvertTo-Json -Depth 8 -Compress) $media
        $model=[pscustomobject]@{Model='fixture:1b';Digest=$ref.digest.Substring(7);Bytes=($config.size+$layer.size);LocalEvidence=$true}
        $childPath=Join-Path $blobs ('sha256-'+$model.Digest)
        Assert-PSAI29SelectedModelManifest (Read-PSAI29SmallManifest $childPath $blobs) $model $blobs
        Check $true 'direct manifest exact digest and referenced blob sizes verified'
        $wrap=[ordered]@{schemaVersion=2;mediaType=$media;config=$config;layers=@($layer,$ref)}
        $wrapper=Join-Path $fixture 'anchor.json'
        [IO.File]::WriteAllText($wrapper,($wrap|ConvertTo-Json -Depth 8 -Compress),$utf)
        $record=Read-PSAI29SmallManifest $wrapper $blobs
        Check ($record.Hash -cne $model.Digest) 'actual wrapper byte digest differs from selected child digest'
        Assert-PSAI29SelectedModelManifest $record $model $blobs
        Check $true 'legacy downgrade anchor verifies exact child hash and API byte total'
        $parent=[ordered]@{schemaVersion=2;mediaType='application/vnd.ollama.manifest.list.v2+json';manifests=@([ordered]@{mediaType=$media;digest=$ref.digest;runner='ggml';format='gguf'})}
        $parentPath=Join-Path $fixture 'list.json'
        [IO.File]::WriteAllText($parentPath,($parent|ConvertTo-Json -Depth 8 -Compress),$utf)
        Assert-PSAI29SelectedModelManifest (Read-PSAI29SmallManifest $parentPath $blobs) $model $blobs
        Check $true 'v2 list selects verified content-addressed child'
        $model.Bytes++
        Refuses {Assert-PSAI29SelectedModelManifest $record $model $blobs} 'incorrect API byte total refused'
        $model.Bytes--
        $badChild=Join-Path $blobs ('sha256-'+$model.Digest)
        [IO.File]::AppendAllText($badChild,' ',$utf)
        Refuses {Assert-PSAI29SelectedModelManifest $record $model $blobs} 'wrapper with tampered child refused'
        Refuses {Assert-PSAI29SelectedModelManifest (Read-PSAI29SmallManifest $parentPath $blobs) $model $blobs} 'v2 list with tampered child refused'
    }finally{Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction Stop}

    $baseline=@(Get-PSAI30PatchTests (Get-PSAI30BaselinePatch))
    Check ($baseline.Count -eq 10 -and @($baseline|Where-Object Pass).Count -lt 10) 'actual disposable broken fixture fails independent behavior checks'
    $fixed=ConvertTo-PSAI30Patch '{"guard":"-le","gate":"-and","budget":"-le","scoreDescending":true,"nameDescending":false}'
    $fixedResults=@(Get-PSAI30PatchTests $fixed)
    Check ($fixedResults.Count -eq 10 -and @($fixedResults|Where-Object Pass).Count -eq 10) 'reviewed patch semantics pass all ten package-ranking regression tests'
    Refuses {ConvertTo-PSAI30Patch '{"guard":"-le","gate":"Invoke-Expression","budget":"-le","scoreDescending":true,"nameDescending":false}'} 'unreviewed generated operator refused; never evaluated'
    Refuses {ConvertTo-PSAI30Patch '{"guard":"-le","gate":"-and","budget":"-le","scoreDescending":"true","nameDescending":false}'} 'quoted Boolean refused'
    Refuses {ConvertTo-PSAI30Patch '{"guard":"-le","guard":"-lt","gate":"-and","budget":"-le","scoreDescending":true,"nameDescending":false}'} 'duplicate patch property refused'
    $taskBody=New-PSAI30PatchBody 'qwen3:1.7b' -Reasoning
    Check ($taskBody.think -eq $true -and $taskBody.options.num_ctx -eq 4096 -and $taskBody.options.num_predict -eq 2048 -and $taskBody.format.properties.guard.type -ceq 'string' -and $null -eq $taskBody.format.properties.guard.enum) 'coding exercise requests bounded local reasoning and shape-only response'
    $direct=New-PSAI30PatchBody 'qwen3:1.7b'
    $coder=New-PSAI30PatchBody 'qwen2.5-coder:1.5b'
    Check ($direct.think -is [bool] -and -not $direct.think -and $direct.options.num_ctx -eq 4096 -and $direct.options.num_predict -eq 512 -and $direct.prompt -ceq $taskBody.prompt -and -not $coder.ContainsKey('think')) 'direct Qwen3 disables thinking; coder uses native direct answer; same task and context with bounded cap'
    Refuses {New-PSAI30PatchBody 'qwen3:0.6b'} 'diagnostic model not eligible for coding exercise'
    Refuses {New-PSAI30PatchBody 'qwen2.5-coder:1.5b' -Reasoning} 'unsupported coder reasoning refused'
    $largeCoder=New-PSAI30PatchBody 'qwen2.5-coder:7b'
    Check ($largeCoder.prompt -ceq $direct.prompt -and $largeCoder.options.num_ctx -eq 4096 -and $largeCoder.options.num_predict -eq 512 -and -not $largeCoder.ContainsKey('think')) '7B uses identical direct coding exercise with no thinking override'
    Refuses {New-PSAI30PatchBody 'qwen2.5-coder:7b' -Reasoning} '7B extended reasoning not supported'
    Assert-PSAI30ExtendedContext ([pscustomobject]@{Hardware=$h}) $seven
    Check $true '7B expanded-context RAM gate accepts adequate free RAM despite GPU over-budget screen'
    Refuses {Assert-PSAI30ExtendedContext ([pscustomobject]@{Hardware=[pscustomobject]@{FreeRAMGB=6.5}}) $seven} '7B expanded-context RAM gate refuses inadequate headroom'

    $directRows=@(Get-PSAI30DirectCandidates $plan)
    Check ($directRows.Count -eq 2 -and $directRows[0].Model -ceq 'qwen3:4b' -and $directRows[1].Model -ceq 'qwen2.5-coder:7b') 'direct candidates require current verified eligible model; no reasoning receipt required'
    $testReply=[pscustomobject]@{done=$true;done_reason='stop';response='{"guard":"-le","gate":"-and","budget":"-le","scoreDescending":true,"nameDescending":false}';thinking=''}
    $testOutcome=Get-PSAI30PatchOutcome $testReply
    Check ($testOutcome.State -ceq 'BOUNDED_PATCH_PASS' -and $testOutcome.Tests.Count -eq 10 -and -not $testOutcome.ThinkingPresent) 'direct answer reaches same ten behavior checks'
    $testReply.thinking='synthetic trace'
    Check ((Get-PSAI30PatchOutcome $testReply).State -ceq 'MODE_UNVERIFIED') 'unexpected thinking cannot count as direct-mode pass'
    Check ((Get-PSAI30PatchOutcome $testReply -Reasoning).State -ceq 'BOUNDED_PATCH_PASS') 'reasoning-mode result remains separate'
    $testReply.done_reason='length'
    $truncated=Get-PSAI30PatchOutcome $testReply
    Check ($truncated.State -ceq 'OUTPUT_LIMIT' -and $truncated.Tests.Count -eq 0) 'truncated answer never receives a regression score'
    Assert-PSAI30ExtendedContext ([pscustomobject]@{Hardware=$h}) $four
    Check $true 'expanded-context RAM screen passes high-memory fixture'
    Refuses {Assert-PSAI30ExtendedContext ([pscustomobject]@{Hardware=$low}) $four} 'expanded-context low host RAM refused'
    $pv=Get-PSAI30FinalPreview ([pscustomobject]@{response=("x"+[char]27+"[31m"+('a'*2000));thinking='not retained'})
    Check ($pv.Truncated -and $pv.Length -gt 1024 -and $pv.Text.Length -eq 1024 -and $pv.Text -notmatch '[^\x20-\x7e]' -and $pv.Text -notmatch 'not retained') 'bounded printable final-answer diagnostic never includes reasoning or control characters'
    function Confirm-PSAI48LaunchPrerequisites {param($Project,[switch]$RequireOpenCode,[switch]$RequireLocal,[switch]$RequireNode,[string]$Model) return (Get-PSAI29Observation).Discovery}
    # Exercise batch orchestration with its exact selection, approval and
    # callback. Do not invoke an actual local handler from the fixture.
    function Get-PSAI29Observation { return [pscustomobject]@{Connected=$true;Running=@();Storage=$s;Inventory=$inv;Hardware=$h;Discovery=[pscustomobject]@{OpenCode='';Ollama='D:\Fixture\ollama.exe';Models='D:\Fixture\Models';ModelsDirectoryExists=$true}} }
    function Assert-PSAI29BenchmarkGate {param($Observation,$Row) if($Row.Model -cnotin @('qwen3:4b','qwen2.5-coder:7b')){throw 'Unexpected batch fixture model'}}
    function Show-PSAI30DisposableCodingBenchmark {param($Project,$BatchRow,$BatchDiscovery) if($BatchRow.Model -cnotin @('qwen3:4b','qwen2.5-coder:7b') -or $BatchDiscovery.Models -cne 'D:\Fixture\Models'){throw 'Batch target mismatch'};$script:batchRunCalls++}
    function Read-Host {param([string]$Prompt) return $script:batchApproval}
    $script:batchRunCalls=0;$script:batchApproval=''
    Show-PSAI30DirectBatch ([pscustomobject]@{Name='Fixture'})
    Check ($script:batchRunCalls -eq 0) 'batch cancellation requests no inference'
    $script:batchApproval='COMPARE CODING'
    Show-PSAI30DirectBatch ([pscustomobject]@{Name='Fixture'})
    Check ($script:batchRunCalls -eq 2) 'batch calls both approved eligible models exactly once with reviewed store'
    Check ((Get-PSAI31SyntheticModel) -ceq 'qwen3:0.6b' -and (Get-PSAI31SyntheticModel -CodingReview) -ceq 'qwen2.5-coder:7b') 'A31 uses the explicit 7B route without changing existing smoke tests'
    $fixtureText=New-PSAI31CodingFixture 'PS_AB1234'
    Check ($fixtureText -cmatch 'PS_AB1234' -and $fixtureText -cmatch 'score\(\[-3, 2, 3\]\)' -and (Get-PSAI31ExpectedAnswer 'PS_AB1234') -ceq 'PS_AB1234:10') 'A31 synthetic coding file and independent answer'
    Refuses {New-PSAI31CodingFixture 'bad'} 'invalid synthetic marker refused'
    Refuses {New-PSOpenCodeInteractiveStartInfo $null -CodingReview} '7B coding route requires synthetic isolation'
    # The reviewed native path must reject 7B when synthetic status mode is absent.
    $nativeAst=(Get-Command Show-PSOpenCodeNativeControlsReview).ScriptBlock.Ast.Extent.Text
    Check ($nativeAst -match 'if\(\$CodingReview -and -not \$StatusReview\)' -and $nativeAst -match 'TEST NATIVE 7B' -and $nativeAst -match 'Assert-PSAI31CodeAssistGate') 'native 7B route requires synthetic scope, exact confirmation and live 7B gate'
    $mainText=[IO.File]::ReadAllText((Join-Path $root 'App\ProjectShell.ps1'))
    Check ($mainText -match "'17' \{ Show-PSOpenCodeNativeControlsReview .* -StatusReview -CodingReview \}") 'new real session option 17 forwards exact native review switches'
    $handoffRow=[pscustomobject]@{Role='Handoff';Relative='AI-Handoff.md';First=1;Last=2;Excerpt='Current task: repair parser.'}
    $sourceRow=[pscustomobject]@{Role='Project source';Relative='gameaudio\cli.py';First=1;Last=2;Excerpt='def main(): pass'}
    $context=Get-PSAI33ContextText @($handoffRow,$sourceRow)
    Check ($context -match 'Current task: repair parser' -and $context -match 'gameaudio' -and $context -match 'def main') 'handoff context keeps explicit role and source excerpt'
    Refuses {Get-PSAI33ContextText @($handoffRow,$handoffRow)} 'duplicate handoff role refused'
    $second=[pscustomobject]@{Role='Project source';Relative='pyproject.toml';First=1;Last=1;Excerpt='[project]'}
    $two=Get-PSAI33ContextText @($handoffRow,$sourceRow,$second)
    Check ($two -match 'pyproject.toml' -and $two -match 'gameaudio') 'two distinct source files can be reviewed together'
    Refuses {Get-PSAI33ContextText @($sourceRow,$sourceRow)} 'same source file refused'
    $nativeSource=Get-PSNativeTuiModuleSource
    Check ($nativeSource.Contains('[ Attach files ]') -and $nativeSource.Contains('ps-attach') -and $nativeSource.Contains('api.client.tui.appendPrompt') -and -not $nativeSource.Contains('submitPrompt(') -and $nativeSource.Contains('context-appended')) 'native Attach files uses local draft-only composer append without automatic submission'
    Check ($nativeAst -match 'contextHash' -and $nativeAst -match 'native-context-append.json') 'host passes exact staged context hash and checks attachment receipt'
    $sourceRow.Excerpt='a'*5000
    Refuses {Get-PSAI33ContextText @($handoffRow,$sourceRow)} 'combined handoff context limit enforced'
    Check ($mainText -match "'18' \{ Show-PSAI33HandoffReview " -and $mainText -match "'19' \{ Show-PSAI33LinkComponent ") 'session routes expose handoff and optional reference link'
    # Route the real menu using synthetic callbacks. No live API or execution.
    function Get-PSAI29Observation { return [pscustomobject]@{Connected=$false;Running=@();Storage=$s;Inventory=@();Hardware=$h;Discovery=[pscustomobject]@{OpenCode='';Ollama='';Models='';ModelsDirectoryExists=$false};ConnectionNote='Fixture'} }
    function Read-PSAI29BenchmarkReceipts { return @() }
    function Show-PSAI29AdditiveModelPull {$script:additiveCalls++}
    function Show-PSAcquisitionModels($Discovery) {$script:strictCalls++}
    function Show-PSAI29RunBenchmark {param($Project,[switch]$Reasoning) if($Reasoning){$script:reasonCalls++}}
    function Show-PSAI30DirectBatch {param($Project) $script:batchCalls++}
    function Show-PSAI30DisposableCodingBenchmark {param($Project,[switch]$Reasoning) if($Reasoning){$script:codingReasonCalls++}else{$script:codingCalls++}}
    $script:additiveCalls=0;$script:strictCalls=0;$script:reasonCalls=0;$script:codingCalls=0;$script:codingReasonCalls=0;$script:batchCalls=0
    $script:queue=New-Object Collections.Queue
    foreach($choice in @('5','10','11','12','13','14','0')){$script:queue.Enqueue($choice)}
    function Read-Host {param([string]$Prompt) if(-not $script:queue.Count){throw 'Unexpected fixture prompt'};return $script:queue.Dequeue()}
    Show-PSAI29SetupCenter ([pscustomobject]@{Name='Fixture';Path='D:\Fixture'})
    Check ($script:additiveCalls -eq 1 -and $script:strictCalls -eq 1 -and $script:reasonCalls -eq 1 -and $script:codingCalls -eq 1 -and $script:codingReasonCalls -eq 1 -and $script:batchCalls -eq 1) 'actual setup options 5, 10, 11, 12, 13 and 14 reach reviewed routes'
    $script:queue=New-Object Collections.Queue
    foreach($choice in @('5','6','8','17','0')){$script:queue.Enqueue($choice)}
    $script:centerCalls=0;$script:assistCalls=0
    function Show-PSOpenCodeSyntheticInference {param($Project,[switch]$FixtureRead,[switch]$Automatic,[switch]$CodingReview) if($FixtureRead -and $Automatic -and $CodingReview){$script:assistCalls++}}
    function Read-Host {param([string]$Prompt) if(-not $script:queue.Count){throw 'Unexpected fixture prompt'};return $script:queue.Dequeue()}
    function Show-PSAI29SetupCenter {param($Project) $script:centerCalls++}
    Show-ProjectShellOpenCodeMenu ([pscustomobject]@{Name='Fixture';Path='D:\Fixture'})
    Check ($script:centerCalls -eq 3 -and $script:assistCalls -eq 1) 'actual OpenCode setup and new option 17 reach exact reviewed routes'
    # A35 exact patch and actual fresh-copy exercise, with storage-only fixture
    # mocks (no real disk query, project launch, model or external command).
    . (Join-Path $root 'App\ProjectShell.Development.ps1')
    $proposal='[{"old":"alpha","new":"beta"},{"old":"license = {file = \"LICENSE.txt\"}","new":"license = \"MIT\"\nlicense-files = [\"LICENSE.txt\"]"}]'
    $single=@(ConvertTo-PSAI35Proposal '[{"old":"alpha","new":"beta"}]')
    Check ($single.Count -eq 1 -and $single[0].Old -ceq 'alpha' -and $single[0].New -ceq 'beta') 'A35 R02 single JSON edit parsed without array wrapper'
    $edits=@(ConvertTo-PSAI35Proposal $proposal)
    Check ($edits.Count -eq 2 -and $edits[1].New.Contains("license-files")) 'A35 accepts exact two-edit proposal'
    $originalText="alpha`r`nlicense = {file = `"LICENSE.txt`"}`r`n"
    $edited=Get-PSAI35EditedText $originalText $edits
    Check ($edited.Text -ceq "beta`r`nlicense = `"MIT`"`r`nlicense-files = [`"LICENSE.txt`"]`r`n") 'A35 preserves CRLF and applies two independent anchors'
    Refuses {Get-PSAI35EditedText ("alpha`r`n"+$originalText) $edits} 'A35 ambiguous anchor refused'
    Refuses {Get-PSAI35EditedText "gamma" $edits} 'A35 missing old anchor refused'
    Refuses {Get-PSAI35EditedText 'alpha' @([pscustomobject]@{Old='alpha';New='x'},[pscustomobject]@{Old='pha';New='y'})} 'A35 overlapping original anchors refused'
    Refuses {ConvertTo-PSAI35Proposal '[{"old":"a","new":"a"}]'} 'A35 no-op refused'
    Refuses {ConvertTo-PSAI35Proposal '[{"old":"a","new":"b","execute":"shell"}]'} 'A35 unknown proposal field refused'
    Check ($mainText -match "'20' \{ if\(.*Show-PSAI35PatchReview ") 'A35 real session option 20 opens reviewed proposal workflow'
    & {
        function Assert-PSOpenCodeManagedStoragePath {param([string]$Path) if(-not $Path.StartsWith($script:a35Fixture,[StringComparison]::OrdinalIgnoreCase)){throw 'Test fixture escaped'} }
        function Assert-PSDevelopmentReadStorage {param([string[]]$Roots)}
        function Get-Volume {param($DriveLetter,$ErrorAction) [pscustomobject]@{HealthStatus='Healthy';OperationalStatus='OK';SizeRemaining=1GB}}
        $script:a35Fixture=Join-Path $root ('Patch-Fixture-'+[guid]::NewGuid().ToString('N'))
        $src=Join-Path $script:a35Fixture 'Source'
        $dest=Join-Path $script:a35Fixture 'Review'
        $null=[IO.Directory]::CreateDirectory($src)
        try{
            $f=Join-Path $src 'pyproject.toml'
            $utf=[Text.UTF8Encoding]::new($true)
            [IO.File]::WriteAllText($f,$originalText,$utf)
            [IO.File]::WriteAllText((Join-Path $src 'README.md'),'sample',[Text.UTF8Encoding]::new($false))
            $plan=New-PSAI35PatchPlan $src 'pyproject.toml' $edits
            $scope=Get-PSAI35Scope $src @('pyproject.toml','README.md')
            Check ($scope.Rows.Count -eq 2) 'A35 scope keeps explicit supporting file'
            Refuses {New-PSAI35Candidate $plan $scope $dest 'CANCEL'} 'A35 cancelled copy refused'
            Check (-not(Test-Path -LiteralPath $dest)) 'A35 cancellation wrote no review'
            $review=New-PSAI35Candidate $plan $scope $dest 'STAGE REVIEW COPY'
            Assert-PSAI35Candidate $review
            $staged=Join-Path $review.Workspace 'pyproject.toml'
            $out=[IO.File]::ReadAllBytes($staged)
            Check ($out[0] -eq 239 -and $out[1] -eq 187 -and $out[2] -eq 191 -and [IO.File]::ReadAllText($staged) -ceq $edited.Text -and [IO.File]::ReadAllText($f) -ceq $originalText) 'A35 actual copy preserves UTF-8 BOM, newlines and original bytes'
            Refuses {New-PSAI35Candidate $plan $scope $dest 'STAGE REVIEW COPY'} 'A35 existing destination refused'
            [IO.File]::AppendAllText($f,'changed',[Text.UTF8Encoding]::new($false))
            Refuses {Assert-PSAI35Candidate $review} 'A35 stale original invalidates candidate'
            Refuses {New-PSAI35Candidate $plan $scope (Join-Path $script:a35Fixture 'Second') 'STAGE REVIEW COPY'} 'A35 stale source cannot create another copy'
        }finally{Remove-Item -LiteralPath $script:a35Fixture -Recurse -Force -ErrorAction Stop}
    }

    & {
        function Assert-PSOpenCodeManagedStoragePath {param([string]$Path) if(-not $Path.StartsWith($script:a36Fixture,[StringComparison]::OrdinalIgnoreCase)){throw 'Fixture escaped'} }
        function Assert-PSDevelopmentReadStorage {param([string[]]$Roots)}
        $script:a36Fixture=Join-Path $root ('Promotion-Fixture-'+[guid]::NewGuid().ToString('N'))
        $src=Join-Path $script:a36Fixture 'Source'
        $review=Join-Path $script:a36Fixture 'Review'
        $work=Join-Path $review 'Workspace'
        $null=[IO.Directory]::CreateDirectory($src)
        $null=[IO.Directory]::CreateDirectory($work)
        try{
            $file=Join-Path $src 'pyproject.toml'
            $candidate=Join-Path $work 'pyproject.toml'
            $utf=[Text.UTF8Encoding]::new($false)
            [IO.File]::WriteAllText($file,'version="old"',$utf)
            [IO.File]::WriteAllText($candidate,'version="new"',$utf)
            $hash1=Get-PSReviewedFileSHA256 $file
            $hash2=Get-PSReviewedFileSHA256 $candidate
            $m=Join-Path $review 'patch-review.json'
            $t=Join-Path $review 'test-evidence.json'
            $manifest=[ordered]@{Schema='ProjectShell-AI-Patch-Review-v1';OriginalRoot=$src;Target='pyproject.toml';Files=@([ordered]@{Relative='pyproject.toml';OriginalSHA256=$hash1;CandidateSHA256=$hash2});State='STAGED_NOT_TESTED';OriginalsUnchanged=$true;Promoted=$false}
            [IO.File]::WriteAllText($m,($manifest|ConvertTo-Json -Depth 5),$utf)
            $e=[ordered]@{Schema='ProjectShell-AI-Patch-Test-v1';Runs=@([ordered]@{Area='Build';State='PASS';ExitCode=0;ExecutableSHA256=('a'*64)});Promoted=$false}
            [IO.File]::WriteAllText($t,($e|ConvertTo-Json -Depth 5),$utf)
            $legacy=New-PSAI36PromotionPlan $src $review
            Check $legacy.Legacy 'A36 legacy receipt identified separately'
            Refuses {Invoke-PSAI36Promotion $legacy 'PROMOTE TESTED FILE' ''} 'A36 legacy evidence needs its own approval'
            $e['PatchReviewSHA256']='0'*64
            [IO.File]::WriteAllText($t,($e|ConvertTo-Json -Depth 5),$utf)
            Refuses {New-PSAI36PromotionPlan $src $review} 'A36 mismatched manifest binding refused'
            $e['PatchReviewSHA256']=Get-PSReviewedFileSHA256 $m
            [IO.File]::WriteAllText($t,($e|ConvertTo-Json -Depth 5),$utf)
            $p=New-PSAI36PromotionPlan $src $review
            Check (-not $p.Legacy -and $p.CandidateHash -ceq $hash2) 'A36 exact bound review recognized'
            Refuses {Invoke-PSAI36Promotion $p 'CANCEL' ''} 'A36 canceled promotion refused'
            Check ((Get-PSReviewedFileSHA256 $file) -ceq $hash1 -and -not(Test-Path -LiteralPath $p.Rollback)) 'A36 canceled promotion wrote no original or rollback'
            [IO.File]::AppendAllText($candidate,'changed',$utf)
            Refuses {Invoke-PSAI36Promotion $p 'PROMOTE TESTED FILE' ''} 'A36 changed candidate refused'
            [IO.File]::WriteAllText($candidate,'version="new"',$utf)
            [IO.File]::AppendAllText($file,'changed',$utf)
            Refuses {Invoke-PSAI36Promotion $p 'PROMOTE TESTED FILE' ''} 'A36 changed original refused'
            [IO.File]::WriteAllText($file,'version="old"',$utf)
            $result=Invoke-PSAI36Promotion $p 'PROMOTE TESTED FILE' ''
            Check ((Get-PSReviewedFileSHA256 $file) -ceq $hash2 -and (Get-PSReviewedFileSHA256 $result.Rollback) -ceq $hash1 -and (Test-Path -LiteralPath $result.Receipt)) 'A36 actual atomic one-file fixture replacement and rollback exact'
            Refuses {New-PSAI36PromotionPlan $src $review} 'A36 repeat promotion refused'
        }finally{Remove-Item -LiteralPath $script:a36Fixture -Recurse -Force -ErrorAction Stop}
    }
    Check ($mainText -match "'21' \{ if\(.*Show-PSAI36Promotion ") 'A36 real session option 21 opens approval workflow'

    # A37 permission matrix, independent of installed app and real notes.
    $a='profile-'+('a'*32);$b='profile-'+('b'*32);$c='workspace-'+('c'*32);$z='profile-'+('d'*32)
    $d=New-PSAI37Memory
    $note=[pscustomobject]@{Id=('1'*32);Owner=$a;Title='Fixture decision';Text='Synthetic reference only';Active=$true;Audience='Global';Readers=@();Excluded=@();Group=''}
    $d.Notes=@($note)
    Check ($d.Enabled -and (Get-PSAI37Mode $d $a) -ceq 'Global') 'A37 global default; no preexisting memory captured'
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 1) 'A37 global pool visible to registered global app'
    Check (@(Get-PSAI37Visible $d $z @($a,$b,$c)).Count -eq 0) 'A37 unregistered reader refused'
    Check (@(Get-PSAI37Visible $d $b @($b,$c)).Count -eq 0) 'A37 unregistered owner held'
    $note.Excluded=@($b)
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0 -and @(Get-PSAI37Visible $d $c @($a,$b,$c)).Count -eq 1) 'A37 per-note global exclusion'
    $note.Excluded=@();$d.Modes=@([pscustomobject]@{Key=$b;Mode='Off'})
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0) 'A37 reader opt-out'
    $d.Modes=@([pscustomobject]@{Key=$a;Mode='Off'})
    Check (@(Get-PSAI37Visible $d $a @($a,$b,$c)).Count -eq 0 -and @(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0) 'A37 owner off suppresses own and shared reads'
    $d.Modes=@([pscustomobject]@{Key=$a;Mode='Private'})
    Check (@(Get-PSAI37Visible $d $a @($a,$b,$c)).Count -eq 1 -and @(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0) 'A37 private owner only'
    $d.Modes=@([pscustomobject]@{Key=$a;Mode='Scoped'})
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0) 'A37 scoped owner cannot publish globally'
    $note.Audience='Projects';$note.Readers=@($b)
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 1 -and @(Get-PSAI37Visible $d $c @($a,$b,$c)).Count -eq 0) 'A37 directional app grant; no transitive access'
    $d.Modes+=@([pscustomobject]@{Key=$b;Mode='Scoped'})
    Check (@(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 1) 'A37 explicit grant works for scoped reader'
    $d.Groups=@([pscustomobject]@{Name='Fixture group';Members=@($a,$c)})
    $note.Audience='Group';$note.Group='Fixture group';$note.Readers=@()
    Check (@(Get-PSAI37Visible $d $c @($a,$b,$c)).Count -eq 1 -and @(Get-PSAI37Visible $d $b @($a,$b,$c)).Count -eq 0) 'A37 group membership only'
    $d.Groups[0].Members=@($c)
    Check (@(Get-PSAI37Visible $d $c @($a,$b,$c)).Count -eq 0) 'A37 group owner removed; share revoked'
    $d.Groups[0].Members=@($a,$c);$d.Enabled=$false
    Check (@(Get-PSAI37Visible $d $a @($a,$b,$c)).Count -eq 0 -and @(Get-PSAI37Visible $d $c @($a,$b,$c)).Count -eq 0 -and $d.Notes.Count -eq 1) 'A37 master off retains notes but suppresses all reads'
    $d.Enabled=$true;$note.Active=$false
    Check (@(Get-PSAI37Visible $d $a @($a,$b,$c)).Count -eq 0) 'A37 archived notes hidden'
    $note.Active=$true;$note.Text='password = fixture'
    Refuses {Assert-PSAI37Memory $d} 'A37 suspicious credential text refused'
    $note.Text='Synthetic reference only'
    $roundtrip=($d|ConvertTo-Json -Depth 10 -Compress)|ConvertFrom-Json
    Check (@(Get-PSAI37Visible $roundtrip $c @($a,$b,$c)).Count -eq 1) 'A37 JSON round trip preserves scope'
    $mr=[pscustomobject]@{Role='Approved memory';Root='D:\Fixture';Relative='memory.json';First=1;Last=1;Excerpt='Fixture memory only'}
    Check ((Get-PSAI33ContextText @($mr)) -match 'Approved memory' -and (Get-PSAI33ContextText @($mr)) -match 'Fixture memory only') 'A37 memory reaches existing reviewed handoff composer'
    Refuses {Get-PSAI33ContextText @($mr,$mr)} 'A37 duplicate memory row refused'
    Check ($mainText -match "'22' \{ Show-PSAI37MemoryMenu ") 'A37 session 22 reaches memory menu'

    & {
        $script:a37Fixture=Join-Path $root ('Memory-Fixture-'+[guid]::NewGuid().ToString('N'))
        function Assert-PSOpenCodeManagedStoragePath {param([string]$Path) if(-not $Path.StartsWith($script:a37Fixture,[StringComparison]::OrdinalIgnoreCase)){throw 'Fixture escaped'}}
        function Get-PSAI29Storage {param([string[]]$ManagedPaths) [pscustomobject]@{State='READY';FreeGiB=100}}
        $file=Join-Path $script:a37Fixture 'memory.json'
        try{
            $initial=Read-PSAI37Memory $file
            Check ($initial.Hash -ceq 'ABSENT' -and $initial.Data.Enabled -and -not(Test-Path -LiteralPath $file)) 'A37 default read makes no files'
            Refuses {Save-PSAI37Memory $file $initial.Data 'ABSENT' 'CANCEL'} 'A37 unapproved write refused'
            $initial.Data.Notes=@($note);$initial.Data.Groups=@($d.Groups)
            Save-PSAI37Memory $file $initial.Data 'ABSENT' 'SAVE MEMORY CHANGE'
            $old=Read-PSAI37Memory $file
            Check ($old.Data.Notes.Count -eq 1 -and $old.Hash -cne 'ABSENT') 'A37 actual first ledger persistence'
            $old.Data.Enabled=$false
            Refuses {Save-PSAI37Memory $file $old.Data 'ABSENT' 'SAVE MEMORY CHANGE'} 'A37 stale write refused'
            Save-PSAI37Memory $file $old.Data $old.Hash 'SAVE MEMORY CHANGE'
            $round=Read-PSAI37Memory $file
            Check (-not $round.Data.Enabled -and $round.Data.Notes.Count -eq 1 -and $round.Hash -cne $old.Hash) 'A37 actual atomic toggle preserves note'
        }finally{if(Test-Path -LiteralPath $script:a37Fixture){Remove-Item -LiteralPath $script:a37Fixture -Recurse -Force -ErrorAction Stop}}
    }
    & {
        $script:a37R02Prompts=New-Object 'System.Collections.Generic.List[string]'
        $script:a37R02Writes=0
        $script:a37R02Queue=New-Object 'System.Collections.Generic.Queue[string]'
        foreach($input in @('4','7','2','0','3','','5','','6','0','invalid','0')){$script:a37R02Queue.Enqueue($input)}
        function Read-Host {param([string]$Prompt) $script:a37R02Prompts.Add($Prompt);if($script:a37R02Queue.Count){return $script:a37R02Queue.Dequeue()};return '0'}
        function Get-PSAI37MemoryPath {return 'D:\Fixture\memory.json'}
        function Get-PSAI37Registry {return [pscustomobject]@{Projects=@([pscustomobject]@{Id=$a;Name='Fixture A'},[pscustomobject]@{Id=$b;Name='Fixture B'})}}
        function Read-PSAI37Memory {param([string]$Path) $f=New-PSAI37Memory;$f.Notes=@([pscustomobject]@{Id=('9'*32);Owner=$a;Title='Fixture note';Text='Fixture text';Active=$true;Audience='Global';Readers=@();Excluded=@();Group=''});return [pscustomobject]@{Data=$f;Hash='ABSENT'}}
        function Select-PSAI37MemoryContext {param($Project) return $null}
        function Save-PSAI37Memory {param($Path,$Data,$ExpectedHash,$Approval) $script:a37R02Writes++;throw 'Read-only path attempted a memory write'}
        $project=[pscustomobject]@{Id='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';Kind='Profile';Name='Fixture A';Path='D:\Fixture'}
        Show-PSAI37MemoryMenu $project
        Check ($script:a37R02Prompts -notcontains 'Type SAVE MEMORY CHANGE to approve (Enter cancels)' -and $script:a37R02Writes -eq 0 -and $script:a37R02Queue.Count -eq 0) 'A37 R02 actual menu: review, copy cancel, app cancel, note cancel, group cancel, archive cancel and invalid option never prompt or write'
    }
    $ctx=Get-PSAI33ContextText @($mr)
    $question='What is the marker?'
    $draft=Get-PSAI38Draft $ctx $question
    Check ($draft -ceq ($ctx+"`n`nQuestion: "+$question)) 'A38 exact context and question form a single reviewed draft'
    Check ((Get-PSAI38Draft $ctx '') -ceq $ctx) 'A38 blank question keeps context unchanged'
    Refuses {Get-PSAI38Draft $ctx ('a'*601)} 'A38 question byte cap enforced'
    Refuses {Get-PSAI38Draft $ctx "hello`nthere"} 'A38 multiline question refused'
    Refuses {Get-PSAI38Draft $ctx 'token = fixture'} 'A38 credential-like question refused'
    Refuses {Get-PSAI38Draft ($ctx+('a'*3599)) 'question'} 'A38 combined context/draft byte cap enforced'
    Check ($nativeSource -match 'opts.autoDraft === true' -and $nativeSource -match 'appendReviewed\(true\)' -and $nativeSource -match 'opts.includesQuestion === true' -and $nativeSource -notmatch 'submitPrompt\(') 'A38 native auto-prefill is draft only and explicit handoff gated'
    Check ($nativeSource.Contains('[ Memory ]') -and $nativeSource.Contains('ps-memory') -and $nativeSource.Contains('leave("memory")') -and $nativeSource.Contains('No memory selected for this handoff')) 'A39 native Memory footer and metadata-only status routes'
    Check ($nativeAst -match 'memoryStatus' -and $nativeAst -match 'memorySelected' -and $nativeAst -match 'Show-PSAI37MemoryMenu') 'A39 native host routes clean memory manager request'
    & {
        $project=[pscustomobject]@{Id='aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';Kind='Profile'}
        function Get-PSAI37Registry { [pscustomobject]@{Projects=@([pscustomobject]@{Id=$a;Name='A'},[pscustomobject]@{Id=$b;Name='B'})} }
        function Get-PSAI37MemoryPath { 'D:\Fixture\memory.json' }
        function Read-PSAI37Memory { param($Path) $f=New-PSAI37Memory;$f.Notes=@([pscustomobject]@{Id=('7'*32);Owner=$b;Title='Secret fixture title';Text='Synthetic fixture text';Active=$true;Audience='Global';Readers=@();Excluded=@();Group=''});[pscustomobject]@{Data=$f;Hash='ABSENT'} }
        $status=Get-PSAI39MemoryStatus $project
        Check ($status.enabled -and $status.mode -ceq 'Global' -and $status.available -eq 1 -and @($status.PSObject.Properties).Count -eq 3 -and ($status|ConvertTo-Json -Compress) -notmatch 'fixture' ) 'A39 status counts accessible notes without exporting titles or content'
    }
    $note.Text='token = fixture'
    Refuses {Assert-PSAI37Memory $d} 'A39 bare token in memory note refused'
    $note.Text='Synthetic reference only'
    $request=New-PSAI40DirectBody $ctx 'Return the marker only.' 64
    Check ($request.model -ceq 'qwen2.5-coder:7b' -and $request.prompt -ceq ($ctx+"`n`nQuestion: Return the marker only.") -and -not $request.stream -and $request.keep_alive -eq 0 -and $request.options.num_ctx -eq 4096 -and $request.options.num_predict -eq 64 -and $request.options.temperature -eq 0 -and -not $request.Contains('tools')) 'A40 exact local task body, bounded output, no tools'
    Refuses {New-PSAI40DirectBody $ctx '' 64} 'A40 refuses blank operator question'
    Refuses {New-PSAI40DirectBody $ctx 'question' 2048} 'A40 refuses unreviewed output budget'
    $reply=[pscustomobject]@{model='qwen2.5-coder:7b';response='synthetic answer';done=$true;done_reason='stop';eval_count=10}
    $outcome=Get-PSAI40Outcome $reply 64
    Check ($outcome.State -ceq 'COMPLETED' -and $outcome.Answer -ceq 'synthetic answer') 'A40 completed response is text, not executed'
    $reply.done_reason='length'
    Check ((Get-PSAI40Outcome $reply 64).State -ceq 'OUTPUT_LIMIT') 'A40 output limit not counted as completion'
    $reply.done_reason='stop';$reply.eval_count=65
    Check ((Get-PSAI40Outcome $reply 64).State -ceq 'INVALID_RESPONSE') 'A40 token overrun refused'
    $reply.eval_count=10;$reply.response=[string][char]27+'command'
    Check ((Get-PSAI40Outcome $reply 64).State -ceq 'INVALID_RESPONSE') 'A40 terminal escape refused'
    $reply.response='answer';$reply.model='different'
    Check ((Get-PSAI40Outcome $reply 64).State -ceq 'INVALID_RESPONSE') 'A40 changed model refused'
    Check ($mainText -match "'23' \{ Show-PSAI33HandoffReview .* -DirectLocal") 'A40 actual session 23 routes to same reviewed handoff'
    & {
        $script:a40Sent=0
        function Assert-PSAI33HandoffOriginals {param($Rows)}
        function Get-PSAI29Observation {[pscustomobject]@{Discovery=[pscustomobject]@{Ollama='D:\fixture.exe';Models='D:\Models'};Hardware=$null;Storage=$null;Connected=$true;Inventory=@()}}
        function Assert-PSAI31CodeAssistGate {param($Project,$Discovery)}
        function ConvertTo-PSAI29Plan {param($Hardware,$Storage,$Connected,$Inventory) [pscustomobject]@{Rows=@([pscustomobject]@{Model='qwen2.5-coder:7b';Digest=('a'*64);Decision='BENCHMARK_CANDIDATE'})}}
        function Invoke-ProjectShellAILocalRequest {param($Path,$Body,$TimeoutSeconds) $script:a40Sent++;throw 'Unexpected inference'}
        $script:a40Queue=New-Object 'System.Collections.Generic.Queue[string]'
        $script:a40Queue.Enqueue('1');$script:a40Queue.Enqueue('CANCEL')
        function Read-Host {param([string]$Prompt) if($script:a40Queue.Count){return $script:a40Queue.Dequeue()};return ''}
        Show-PSAI40DirectReview ([pscustomobject]@{Name='Fixture'}) @($mr) $ctx 'Return marker.'
        Check ($script:a40Sent -eq 0 -and $script:a40Queue.Count -eq 0) 'A40 actual direct route rejects unapproved inference'
    }
    $bridge=Get-PSAI41BridgeSource
    Check ($bridge.Contains('NDlogClient("projectshell"') -and $bridge.Contains('open_app_mirror=False') -and $bridge.Contains('"count":count') -and $bridge.Contains('PACKAGE_CHANGED')) 'A41 verified fixed local provider bridge, no automatic mirror, numeric detail only'
    Check ($mainText -match "'24' \{ Show-PSAI41TrackingMenu") 'A41 real session 24 opens activity tracking'
    & {
        $script:a41Calls=0;$script:a41Last=$null;$script:a41Mode='Off'
        function Read-PSAI41Config { [pscustomobject]@{Data=[pscustomobject]@{Mode=$script:a41Mode;Python='C:\Python\python.exe';PythonSHA256=('A'*64);PackageRoot='C:\Fixture';PackageSHA256=('B'*64)};Hash='ABSENT'} }
        function Invoke-PSAI41Bridge {param($Python,$PythonHash,$PackageRoot,$Request) $script:a41Calls++;$script:a41Last=$Request;[pscustomobject]@{state='ACCEPTED'} }
        Write-PSAI41Tracking 'tracking_test' 3
        Check ($script:a41Calls -eq 0) 'A41 Off starts no provider'
        $script:a41Mode='Basic'
        Write-PSAI41Tracking 'direct_completed' 5
        Check ($script:a41Calls -eq 1 -and $script:a41Last.count -eq 0 -and $script:a41Last.event -ceq 'direct_completed') 'A41 Basic fixed event, no counts'
        $script:a41Mode='Verbose'
        Write-PSAI41Tracking 'direct_completed' 5
        Check ($script:a41Calls -eq 2 -and $script:a41Last.count -eq 5 -and $script:a41Last.Keys.Count -eq 6) 'A41 Verbose bounded numeric metadata only'
        Write-PSAI41Tracking 'unreviewed' 0
        Check ($script:a41Calls -eq 2) 'A41 unreviewed events never reach provider'
    }
    Write-Host 'PASS: A41 cumulative Windows synthetic fixtures. No live benchmark, installation, service, cloud request or project edits.'
}catch{Write-Error ('STOP: '+$_.Exception.Message);exit 1}
