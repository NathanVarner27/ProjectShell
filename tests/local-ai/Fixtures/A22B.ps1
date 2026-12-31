
$ErrorActionPreference='Stop'
$asts=@{}
foreach($prop in $payload.sources.PSObject.Properties){
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseInput([string]$prop.Value,[ref]$tokens,[ref]$errors)
    if(@($errors).Count){throw ('Parse failed: '+$prop.Name+' '+($errors|Out-String))}
    $asts[$prop.Name]=$ast
}
Write-Host 'PASS: all five actual source modules parse with Windows PowerShell 5.1.'
$ast=$asts['ProjectShell.OpenCode.ps1']
foreach($n in @('Get-PSReviewedFileSHA256','Get-PSPortableTarget','ConvertTo-PSPortableArchivePlan','Invoke-PSPortableZipCopy','Get-PSOpenCodeDependencyRouteCatalog','Get-PSAcquisitionRoutes','Show-PSAcquisitionDependency')){
    $f=@($ast.FindAll({param($x)$x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n},$true))
    if($f.Count -ne 1){throw ('Missing function '+$n)}
    . ([scriptblock]::Create($f[0].Extent.Text))
}
function New-Entry([string]$Name,[long]$Length=1,[long]$Attr=0){[pscustomobject]@{FullName=$Name;Length=$Length;ExternalAttributes=$Attr}}
function Refuse($action){$blocked=$false;try{&$action|Out-Null}catch{$blocked=$true};if(-not $blocked){throw 'Expected archive refusal.'}}
$valid=@((New-Entry 'tool/opencode.exe' 3),(New-Entry 'tool/README.txt' 5))
$p=ConvertTo-PSPortableArchivePlan $valid 'opencode.exe'
if($p.Wrapper -ne 'tool' -or $p.FileCount -ne 2 -or $p.ExpandedBytes -ne 8 -or $p.Entries[0].Relative -ne 'opencode.exe' -or $p.InstallAuthorized){throw 'Valid archive plan changed.'}
foreach($name in @('../evil.txt','/evil.txt','C:/evil.txt','tool/../x','tool/file:stream','tool/NUL.txt','tool/x.','tool/x ','tool/a//b','tool\bad.txt','tool/ProjectShell-Install-Receipt.json','outside/other.txt')){
    $bad=@($valid)+@((New-Entry $name))
    Refuse {ConvertTo-PSPortableArchivePlan $bad 'opencode.exe'}
}
Refuse {ConvertTo-PSPortableArchivePlan (@($valid)+@((New-Entry 'tool/OPENCODE.EXE'))) 'opencode.exe'}
Refuse {ConvertTo-PSPortableArchivePlan (@($valid)+@((New-Entry 'tool/README.txt/child'))) 'opencode.exe'}
Refuse {ConvertTo-PSPortableArchivePlan (@($valid)+@((New-Entry 'tool/link' 1 0xA0000000))) 'opencode.exe'}
Refuse {ConvertTo-PSPortableArchivePlan (@($valid)+@((New-Entry 'tool/big' (5GB)))) 'opencode.exe'}
Refuse {ConvertTo-PSPortableArchivePlan @((New-Entry 'tool/README.txt')) 'opencode.exe'}
Refuse {ConvertTo-PSPortableArchivePlan @((New-Entry 'nested/deep/opencode.exe')) 'opencode.exe'}
$gh=ConvertTo-PSPortableArchivePlan @((New-Entry 'gh-v1/bin/gh.exe')) 'bin\gh.exe'
if($gh.Entries[0].Relative -ne 'bin\gh.exe'){throw 'Nested launcher layout mismatch.'}
Write-Host 'PASS: wrapper, layout, byte budget, traversal, ADS, device names, duplicate, special entry and collision refusal.'
# Actual tiny byte verification, isolated in a freshly named review-only folder.
# No installed program is run, and only files created here are deleted.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$script:FixtureParent=[IO.Path]::GetFullPath([string]$payload.fixture_root).TrimEnd('\')
$stage=Join-Path $script:FixtureParent ('A22B-Synthetic-Zip-'+[guid]::NewGuid().ToString('N'))
$script:FixtureStage=$stage
function Get-FileHash {throw 'Fixture forbids Get-FileHash; .NET hash required.'}
function Assert-PSOpenCodeManagedStoragePath([string]$Path){
    $full=[IO.Path]::GetFullPath($Path)
    if($full -ine $script:FixtureStage -and -not $full.StartsWith($script:FixtureStage+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe fixture path.'}
}
$mem=New-Object IO.MemoryStream
$zip=$null
try{
    $zip=[IO.Compression.ZipArchive]::new($mem,[IO.Compression.ZipArchiveMode]::Create,$true)
    foreach($name in @('fixture/opencode.exe','fixture/README.txt')){
       $entry=$zip.CreateEntry($name)
       $w=$entry.Open();try{$bytes=[Text.Encoding]::UTF8.GetBytes('synthetic content: '+$name);$w.Write($bytes,0,$bytes.Length)}finally{$w.Dispose()}
    }
    $zip.Dispose();$zip=$null;$mem.Position=0
    $zip=[IO.Compression.ZipArchive]::new($mem,[IO.Compression.ZipArchiveMode]::Read,$true)
    $plan=ConvertTo-PSPortableArchivePlan @($zip.Entries) 'opencode.exe'
    $records=Invoke-PSPortableZipCopy $zip $plan $stage
    if($records.Count -ne 2 -or -not(Test-Path -LiteralPath (Join-Path $stage 'opencode.exe') -PathType Leaf)){throw 'Actual synthetic ZIP copy mismatch.'}
    foreach($r in $records){
        $sha=[Security.Cryptography.SHA256]::Create()
        try{$independent=[BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes((Join-Path $stage $r.Path)))).Replace('-','')}finally{$sha.Dispose()}
        if($independent -ine $r.SHA256 -or (Get-PSReviewedFileSHA256 (Join-Path $stage $r.Path)) -ine $r.SHA256){throw 'Independent actual hash readback failed.'}
    }
    $known=Join-Path $stage 'Known-SHA256.txt'
    [IO.File]::WriteAllBytes($known,[Text.Encoding]::ASCII.GetBytes('abc'))
    if((Get-PSReviewedFileSHA256 $known) -cne 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'){throw 'Known SHA-256 vector mismatch.'}
    Write-Host 'PASS: built-in .NET streaming hash matches independent readback and known SHA-256 test vector; Get-FileHash explicitly blocked.'
    Refuse {Invoke-PSPortableZipCopy $zip $plan $stage}
    Write-Host 'PASS: actual in-memory ZIP extracted to disposable review folder, exact bytes verified, existing stage refused.'
}finally{
    if($zip){$zip.Dispose()};$mem.Dispose()
    if(Test-Path -LiteralPath $stage -PathType Container){Assert-PSOpenCodeManagedStoragePath $stage;[IO.Directory]::Delete($stage,$true)}
}
if(Test-Path -LiteralPath $stage){throw 'Synthetic fixture cleanup incomplete.'}
# Actual acquisition menu item 5 reaches the portable installer for the chosen tool.
$script:Selected=$null
function Get-PSAcquisitionObservation($Route,$Discovery){[pscustomobject]@{State='NOT_DETECTED';Path=''}}
function Read-Host([string]$Prompt){return '5'}
function Show-PSPortableInstall($Route,$Discovery){$script:Selected=$Route.Id}
$route=Get-PSAcquisitionRoutes|Where-Object Id -eq 'opencode'
Show-PSAcquisitionDependency $route ([pscustomobject]@{DevToolsRoot='D:\Fixture'})
if($script:Selected -cne 'opencode'){throw 'Actual menu install route not called.'}
Write-Host 'PASS: existing dependency menu opens exact selected portable installation path; no live installer invoked.'
Write-Host 'PASS: A22B portable review completed.'
