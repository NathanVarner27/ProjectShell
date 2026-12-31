from pathlib import Path
import tempfile, subprocess, json, sys
base=Path(__file__).resolve().parent
ps=(base/"App"/"ProjectShell.OpenCode.ps1").read_text(encoding="utf-8-sig")
body=ps.split("function Get-PSAI41BridgeSource {",1)[1].split("return @'\n",1)[1].split("\n'@",1)[0]
compile(body,"<actual bridge fixture>","exec")
with tempfile.TemporaryDirectory(prefix="ps-a41-fixture-") as path:
    root=Path(path);pkg=root/"ndlog";pkg.mkdir()
    meta=root/"nathans_ndlog-0.1.2.dist-info";meta.mkdir()
    (meta/"METADATA").write_text("Metadata-Version: 2.1\nName: nathans-ndlog\nVersion: 0.1.2\n")
    log=root/"events.jsonl"; opened=root/"imported"
    module=pkg/"__init__.py"
    module.write_text(f"""import json
from pathlib import Path
Path({str(opened)!r}).write_text('imported')
class NDlogClient:
    def __init__(self,*args,**kwargs):
        assert args==('projectshell',) and kwargs['open_app_mirror'] is False
        self.is_recording=True
    def log(self,message,**kwargs):
        with open({str(log)!r},'a',encoding='utf-8') as f: f.write(json.dumps({{'message':message,**kwargs}})+'\\n')
        return True
    def close(self): pass
""")
    def call(**req):
        payload={"schema":1,"package_root":str(root),**req}
        output=subprocess.run([sys.executable,"-I","-S","-B","-c",body],input=json.dumps(payload),text=True,capture_output=True,check=True,timeout=10)
        return json.loads(output.stdout)
    probe=call(action="probe")
    assert probe["state"]=="VERIFIED" and not opened.exists()
    print("PASS: actual bridge verifies package without importing or launching")
    sha=probe["package_sha256"]
    valid={"action":"emit","package_sha256":sha,"event":"direct_completed","count":8}
    assert call(**valid,mode="Basic")["state"]=="ACCEPTED"
    assert call(**valid,mode="Verbose")["state"]=="ACCEPTED"
    lines=[json.loads(line) for line in log.read_text().splitlines()]
    assert lines[0]["details"]=={} and lines[1]["details"]=={"count":8}
    assert lines[0]["code"]=="TASK_COMPLETED"
    print("PASS: actual adapter emits fixed event and only an approved numeric count")
    assert call(**{**valid,"event":"raw prompt goes here"},mode="Verbose")["state"]=="EVENT_REFUSED"
    assert call(**{**valid,"count":"8"},mode="Verbose")["state"]=="EVENT_REFUSED"
    assert call(**valid,mode="Off")["state"]=="EVENT_REFUSED"
    assert len(log.read_text().splitlines())==2
    module.write_text(module.read_text()+"\n# changed after review\n")
    assert call(**valid,mode="Basic")["state"]=="PACKAGE_CHANGED"
    assert len(log.read_text().splitlines())==2
    print("PASS: unreviewed events, Off, nonnumeric count and changed package refused; no live NDLog used")
