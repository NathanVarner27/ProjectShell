import { readFileSync, writeFileSync, mkdtempSync, mkdirSync, rmSync, existsSync } from "node:fs";
import { createHash } from "node:crypto";
import { tmpdir } from "node:os";
import { join } from "node:path";
import assert from "node:assert/strict";
const ps = readFileSync(new URL("./App/ProjectShell.OpenCode.ps1", import.meta.url), "utf8");
const source = ps.split("function Get-PSNativeTuiModuleSource {")[1].split("function Show-PSOpenCodeNativeControlsReview")[0].split("return @'\n")[1].split("\n'@")[0];
// Substitute only UI rendering nodes with a shape equivalent for mock testing.
// The real picker callback, append, navigation, hash and receipt code are run.
const dialogStart = source.indexOf('api.ui.dialog.replace(() => <api.ui.DialogSelect');
const dialogEnd = source.indexOf('/>);', dialogStart) + 4;
assert(dialogStart >= 0 && dialogEnd > dialogStart);
const dialog = source.slice(dialogStart, dialogEnd);
assert(dialog.includes('if(option.value === "attach") void appendReviewed(); else api.ui.dialog.clear();'));
let transformed = source.slice(0,dialogStart) + 'api.ui.dialog.replace(() => ({onSelect:(option) => { if(option.value === "attach") void appendReviewed(); else api.ui.dialog.clear(); }}));' + source.slice(dialogEnd);
const memoryNode='api.ui.dialog.replace(() => <api.ui.DialogSelect title="Project memory" options={memoryOptions} onSelect={selectMemory} />);';
assert(transformed.includes(memoryNode));
transformed=transformed.replace(memoryNode,'api.ui.dialog.replace(() => ({options:memoryOptions,onSelect:selectMemory}));');
const footerStart = transformed.indexOf('return <box flexDirection=');
const footerEnd = transformed.indexOf('</box>;', footerStart) + 7;
assert(footerStart >= 0 && footerEnd > footerStart);
const footer = transformed.slice(footerStart, footerEnd);
assert(footer.includes('onMouseUp={()=>chooseFiles()}') && footer.includes('[ Attach files ]') && footer.includes('[ Memory ]') && footer.includes('onMouseUp={()=>showMemory()}'));
transformed = transformed.slice(0,footerStart) + 'return null;' + transformed.slice(footerEnd);
const {default:plugin} = await import("data:text/javascript;base64,"+Buffer.from(transformed).toString("base64"));
const text = '# Reviewed project context\n\n## Project source | pyproject.toml | lines 1-2\n\nlicense = {file = "LICENSE.txt"}\n\nsetuptools>=68';
const sha = createHash("sha256").update(text).digest("hex");
async function fixture({hash=sha,body=text,liveState,answer=true,none=false,cancel=false,auto=false,includesQuestion=false,memoryAction=null,memoryStatus={enabled:true,mode:"Global",available:3},memorySelected=true}={}) {
  const root=mkdtempSync(join(tmpdir(),"ps-a34-test-"));
  try {
    mkdirSync(join(root,"EmptyWorkspace"));
    writeFileSync(join(root,"EmptyWorkspace","context.md"),body);
    const req=join(root,"navigation-request.json"),act=join(root,"plugin-activation.json");
    let commands,picker,draft=[],toasts=[],memoryRows=[];
    const api={
      app:{version:"1.19.6"}, route:{current:liveState?{name:"session",params:{sessionID:"fake"}}:{name:"home"}},
      state:{session:{status:()=>({type:liveState})}},
      ui:{dialog:{clear(){},replace(render){picker=render()}},toast(x){toasts.push(x)}},
      keymap:{registerLayer(x){commands=x.commands},dispatchCommand(){}},
      client:{tui:{async appendPrompt(params){draft.push(params.text);return {data:answer}}}},
      slots:{register(){}}
    };
    await plugin.tui(api,{nonce:"a".repeat(32),activation:act,request:req,statusReview:true,autoDraft:auto,includesQuestion,memoryStatus,memorySelected,...(none?{}:{contextHash:hash,contextCount:1})});
    if (memoryAction) {
      commands.find(x=>x.name==="projectshell.memory").run();
      memoryRows=picker?.options??[];
      if(picker && memoryAction!=="inspect") picker.onSelect({value:memoryAction});
    } else if (!auto) {
      commands.find(x=>x.name==="projectshell.attach").run();
      if(picker) picker.onSelect({value:cancel?"cancel":"attach"});
    }
    await new Promise(resolve=>setTimeout(resolve,auto?1200:5));
    const receipt=existsSync(join(root,"native-context-append.json"));
    if(receipt) {
      const r=JSON.parse(readFileSync(join(root,"native-context-append.json"),"utf8"));
      assert.equal(r.action,"context-appended");
      commands.find(x=>x.name==="projectshell.attach").run();
      assert.equal(draft.length,1,"duplicate insert blocked");
    }
    if(memoryAction!=="manage") assert(!existsSync(req),"attachment or memory inspection never requests navigation");
    const navigation=existsSync(req)?JSON.parse(readFileSync(req,"utf8")).action:null;
    return {draft,receipt,picker:!!picker,toasts,navigation,memoryRows};
  } finally { rmSync(root,{recursive:true,force:true}); }
}
const good=await fixture();
assert.equal(good.draft.length,1);assert(good.draft[0].includes(text));assert(good.receipt);
assert.equal((await fixture({body:text+"tampered"})).draft.length,0);
assert.equal((await fixture({hash:"a".repeat(64)})).draft.length,0);
assert.equal((await fixture({liveState:"busy"})).draft.length,0);
assert.equal((await fixture({none:true})).draft.length,0);
assert.equal((await fixture({cancel:true})).draft.length,0);
assert.equal((await fixture({answer:false})).receipt,false);
assert.equal((await fixture({liveState:"idle"})).receipt,true);
console.log("PASS: actual generated JS handler (UI renderer mocked): exact context, duplicate prevention, missing/changed context, busy state, cancellation, SDK failure and idle response. No prompt submission.");

const taskText=text+"\n\nQuestion: What is the marker?";
const taskHash=createHash("sha256").update(taskText).digest("hex");
const auto=await fixture({auto:true,includesQuestion:true,body:taskText,hash:taskHash});
assert.equal(auto.draft.length,1);assert.equal(auto.draft[0],"\n\n"+taskText);assert(auto.receipt);
assert.equal((await fixture({auto:true,body:text+"changed"})).draft.length,0);
assert.equal((await fixture({auto:true,liveState:"busy"})).draft.length,0);
assert.equal((await fixture({auto:true,liveState:"idle"})).draft.length,0);
assert.equal((await fixture({auto:true,none:true})).draft.length,0);
assert.equal((await fixture({auto:true,answer:false})).receipt,false);
console.log("PASS: A38 automatic exact task draft, tamper/route/no-context refusal, no auto-submit, no duplicate insert.");

const memoryInspect=await fixture({memoryAction:"inspect"});
assert.equal(memoryInspect.draft.length,0);
assert(memoryInspect.memoryRows.some(x=>x.title.includes("Visible notes: 3")));
assert(memoryInspect.memoryRows.some(x=>x.title.includes("not yet inserted")));
assert.equal(memoryInspect.navigation,null);
assert.equal((await fixture({memoryAction:"manage"})).navigation,"memory");
assert.equal((await fixture({memoryAction:"manage",liveState:"busy"})).navigation,null);
assert.equal((await fixture({memoryAction:"insert"})).receipt,true);
const disabled=await fixture({memoryAction:"inspect",memoryStatus:{enabled:false,mode:"Off",available:0},memorySelected:false});
assert(disabled.memoryRows.some(x=>x.title.includes("Master: Off")));
assert(!disabled.memoryRows.some(x=>x.value==="insert"));
console.log("PASS: A39 Memory inspection, metadata-only snapshot, clean manager navigation, busy refusal, reviewed insert and Off state.");
