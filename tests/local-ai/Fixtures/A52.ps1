$ErrorActionPreference='Stop'
$t=$null;$e=$null
$src=[string]$payload.sources.'ProjectShell.OpenCode.ps1'
$ast=[Management.Automation.Language.Parser]::ParseInput($src,[ref]$t,[ref]$e)
if(@($e).Count){throw 'A52 source parse failed'}
function Check([bool]$ok,[string]$label){if(-not $ok){throw ('FAIL: '+$label)};Write-Host ('PASS: '+$label)}
function Reject($block,[string]$label){$refused=$false;try{& $block|Out-Null}catch{$refused=$true};Check $refused $label}
foreach($name in @('Get-PSOpenCodeLocalModelCatalog','Get-PSAI33ContextText','Get-PSAI38Draft','ConvertTo-PSAI35Proposal','Get-PSAI35EditedText','New-PSAI52ProposalBody','ConvertTo-PSAI52BoundProposal')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq $name},$true))
    if($f.Count -ne 1){throw ('Missing actual function '+$name)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
$row=[pscustomobject]@{Role='Project source';Relative='fixture.py';Root='D:\Fixture';Hash=('A'*64);First=1;Last=2;Excerpt="def double(n):`n    return n + n + 1"}
$model='qwen2.5-coder:1.5b'
$b=New-PSAI52ProposalBody $row $model 'Remove the extra increment.' 512
Check ($b.model -ceq $model -and $b.format.type -ceq 'array' -and $b.format.items.additionalProperties -eq $false -and $b.options.num_ctx -eq 4096 -and $b.keep_alive -eq 0 -and -not $b.stream) 'Exact structured local body, bounded output and unload'
Check ($b.prompt.Contains($row.Excerpt) -and $b.prompt.Contains('Remove the extra increment.')) 'Selected source and task bundled together'
Reject {New-PSAI52ProposalBody $row 'unknown:cloud' 'test' 512} 'Unreviewed model refused'
$reply=[pscustomobject]@{model=$model;done=$true;done_reason='stop';eval_count=30;response='[{"old":"return n + n + 1","new":"return n * 2"}]'}
$p=ConvertTo-PSAI52BoundProposal $reply $row $model 512
Check ($p.Target -ceq $row.Relative -and $p.OriginalHash -ceq $row.Hash -and $p.Json -ceq $reply.response) 'Accepted proposal transfers exact target hash and JSON'
$reply.response='[{"old":"some outside string","new":"x"}]'
Reject {ConvertTo-PSAI52BoundProposal $reply $row $model 512} 'Anchor outside approved excerpt refused'
$reply.response='[{"old":"return n + n + 1","new":"return n * 2","command":"anything"}]'
Reject {ConvertTo-PSAI52BoundProposal $reply $row $model 512} 'Unexpected command field refused'
$reply.response='[{"old":"return n + n + 1","new":"return n * 2"}]';$reply.done_reason='length'
Reject {ConvertTo-PSAI52BoundProposal $reply $row $model 512} 'Truncated response refused'
$reply.done_reason='stop';$reply.model='qwen3:4b'
Reject {ConvertTo-PSAI52BoundProposal $reply $row $model 512} 'Changed response model refused'
$f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -ceq 'Show-PSAI35PatchReview'},$true))
Check ($f.Count -eq 1 -and $f[0].Extent.Text.Contains('Show-PSAI52GenerateProposal') -and $f[0].Extent.Text.Contains('Generated proposal original changed') -and $f[0].Extent.Text.Contains('STAGE REVIEW COPY') -and $f[0].Extent.Text.Contains('RUN '+[char]39)) 'Actual session 20 transfers proposal but retains copy/test approval'
Write-Host 'PASS: A52 structured local proposal transfer fixtures completed.'
