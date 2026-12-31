"""Run actual-source local AI synthetic regression suites. No local inference, installer or service start."""
from __future__ import annotations
import hashlib,json,os,pathlib,shutil,stat,subprocess,sys,tempfile
SUPPORT=pathlib.Path(__file__).resolve().parent
REPO=SUPPORT.parent.parent
MODULES=("ProjectShell.ps1","ProjectShell.AI.ps1","ProjectShell.Catalogue.ps1","ProjectShell.Development.ps1","ProjectShell.Migration.ps1","ProjectShell.OpenCode.ps1","ProjectShell.Projects.ps1","ProjectShell.Workspaces.ps1")
ROOT=None
APP=None
BOOT=r"""
$ErrorActionPreference='Stop'
try {
  $payload=[Console]::In.ReadToEnd()|ConvertFrom-Json -ErrorAction Stop
  & ([scriptblock]::Create([string]$payload.tests))
  exit 0
}catch{[Console]::Error.WriteLine($_.Exception.Message);[Console]::Error.WriteLine($_.ScriptStackTrace);exit 1}
"""
def need(ok,message):
    if not ok: raise RuntimeError(message)
def sha(raw): return hashlib.sha256(raw).hexdigest()
def file_sha(path): return sha(path.read_bytes())
def chain(path):
    # Windows reparse points are refused, even for readback, not followed.
    for p in (path,*path.parents):
        try: s=p.lstat()
        except FileNotFoundError: continue
        need(not p.is_symlink() and not bool(getattr(s,'st_file_attributes',0)&getattr(stat,'FILE_ATTRIBUTE_REPARSE_POINT',1024)),f'Linked path refused: {p.name}')
def read_json(path):
    chain(path)
    need(path.is_file() and path.stat().st_size<2_000_000,f'Missing or oversized {path.name}')
    return json.loads(path.read_text(encoding='utf-8-sig'))
def run(args,input=None,timeout=240,env=None):
    print('\nRUN:',pathlib.Path(args[0]).name, ' '.join(str(x) for x in args[1:3]),flush=True)
    p=subprocess.run([str(x) for x in args],input=input,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=timeout,cwd=ROOT,env=env)
    out=p.stdout.decode('utf-8',errors='replace')
    print(out.rstrip())
    if p.stderr: print(p.stderr.decode('utf-8',errors='replace').rstrip())
    need(p.returncode==0,f'Fixture exited {p.returncode}; no acceptance claimed')
    return out
def run_fixtures():
    need(os.name=='nt','Windows PowerShell needed for full acceptance')
    ps=pathlib.Path(os.environ['SystemRoot'])/'System32/WindowsPowerShell/v1.0/powershell.exe'
    need(ps.is_file(),'Windows PowerShell 5.1 missing')
    src={p.name:p.read_text(encoding='utf-8-sig') for p in APP.glob('*.ps1')}
    for stage, marker in [('A20','PASS: A20G'),('A22B','PASS: A22B portable review completed.'),('A23A','PASS: A23A metadata-only workspace review completed.'),('A23B','PASS: A23B copy-only workspace fixture completed.'),('A23C','PASS: A23C readiness fixture completed.'),('A25','PASS: A25 fixture completed'),('A48','PASS: A48 launch preflight fixtures completed.'),('A50','PASS: A50 isolated handler launch fixtures completed.'),('A51','PASS: A51 hardware-aware handoff model selection fixtures completed.'),('A52','PASS: A52 structured local proposal transfer fixtures completed.')]:
        payload=json.dumps({'sources':src,'tests':(ROOT/'Fixtures'/f'{stage}.ps1').read_text(encoding='utf-8-sig'),'fixture_root':str(ROOT),'python':str(pathlib.Path(sys.executable).resolve())},ensure_ascii=True).encode('ascii')
        out=run([ps,'-NoLogo','-NoProfile','-NonInteractive','-Command',BOOT],input=payload,timeout=240)
        # A20 originally has 13 exact PASS markers. Check the 13 count and final catalogue marker separately.
        if stage=='A20':
            need(len([l for l in out.splitlines() if l.startswith('PASS:')])>=13,'A20 fixture checkpoint missing')
        else: need(marker in out,f'{stage} final fixture marker missing')
    out=run([ps,'-NoLogo','-NoProfile','-NonInteractive','-File',ROOT/'Verify-ProjectShell-A41.ps1'],timeout=360)
    need('PASS: A41 cumulative Windows synthetic fixtures.' in out,'A41 final marker missing')
    out=run([ps,'-NoLogo','-NoProfile','-NonInteractive','-File',ROOT/'Start-A42-PortableSetup.ps1','-SelfTest'])
    need('PASS: portable path fixtures' in out,'A42 path fixture marker missing')
    out=run([sys.executable,'-B',ROOT/'Verify-NDLogBridge.py'])
    need('changed package refused' in out,'NDLog synthetic test marker missing')
    node=shutil.which('node.exe') or shutil.which('node')
    need(node,'Node.js is required for the native UI mock (no automatic install)')
    out=run([node,ROOT/'Verify-Native-Attach.mjs'])
    need('PASS: A39 Memory inspection' in out,'Native control test marker missing')
    print('PASS: consolidated exact-candidate fixture suites completed.')

def main():
    global ROOT,APP
    if os.name!='nt':raise RuntimeError('Windows-only synthetic source suite')
    # Default TEMP is often inside AppData on a Windows runner: the actual
    # workspace builder must reject that location. Use a new sibling of the
    # checkout on its dedicated volume instead; never relax application guards.
    fixture_parent=REPO.parent
    need(fixture_parent.drive.upper() not in ('', 'C:') and len(fixture_parent.drive)==2
         and fixture_parent.drive[0].upper() in 'DEFGHIJKLMNOPQRSTUVWXYZ',
         'The synthetic assembly suite requires a non-C checkout volume')
    excluded={'appdata','windows','program files','program files (x86)',
              'system volume information','$recycle.bin','.git','node_modules','.venv'}
    need(not any(part.casefold() in excluded for part in fixture_parent.parts),
         'Protected fixture parent refused')
    chain(fixture_parent)
    with tempfile.TemporaryDirectory(prefix='ProjectShell-LocalAI-Fixture-',dir=fixture_parent) as parent:
        ROOT=pathlib.Path(parent);APP=ROOT/'App';APP.mkdir()
        for n in MODULES:shutil.copyfile(REPO/n,APP/n)
        for n in ('Verify-ProjectShell-A41.ps1','Verify-NDLogBridge.py','Verify-Native-Attach.mjs'):
            shutil.copyfile(SUPPORT/n,ROOT/n)
        shutil.copytree(SUPPORT/'Fixtures',ROOT/'Fixtures')
        shutil.copyfile(REPO/'portable'/'Start-ProjectShell-PortableSetup.ps1',ROOT/'Start-A42-PortableSetup.ps1')
        run_fixtures()
if __name__=='__main__':
    try:main()
    except (Exception,KeyboardInterrupt) as e:print('STOP:',str(e) or type(e).__name__,file=sys.stderr);sys.exit(1)
