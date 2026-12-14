const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
function fixture(options={}){
 let selected=null,input={textContent:options.existing||'',focus(){},dispatchEvent(){}},events=[],clicked=0,queries=[];
 const target={dispatchEvent:e=>events.push(e.type),click:()=>clicked++};
 const row={getAttribute:()=> 'row',closest:()=> options.foreign?null:{},querySelector:s=>s==='[role="gridcell"]'?target:{}};
 const context={document:{querySelector:s=>{queries.push(s);return input;},querySelectorAll:()=>options.none?[]:options.many?[row,row]:[row],createRange:()=>({selectNodeContents:e=>selected=e}),execCommand:(kind,unused,text)=>{selected.textContent=text||'';return true;}},
  window:{getSelection:()=>({removeAllRanges(){},addRange(){}})},InputEvent:class{},MouseEvent:class{constructor(type){this.type=type;}},PointerEvent:class{constructor(type){this.type=type;}},setTimeout:fn=>{if(options.interrupt){input.textContent='Busqueda del usuario';options.stopped=true;}fn();}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/search-chat.js','utf8'),context);
 return{reader:context.XSoftChatSearch,input,row,events,clicks:()=>clicked,queries,canContinue:()=>!options.stopped};
}
test('phone search uses only the sidebar and restores its own empty query',async()=>{
 const f=fixture(),result=await f.reader.locate('5491155550001',f.canContinue);assert(result);assert.equal(f.input.textContent,'5491155550001');result.release();assert.equal(f.input.textContent,'');assert(f.queries.every(q=>q.startsWith('#side')));
});
test('existing queries, invalid phones and ambiguous results are not selected',async()=>{
 for(const options of [{existing:'Mi busqueda'},{many:true},{none:true}]){const f=fixture(options);assert.equal(await f.reader.locate('5491155550001',f.canContinue),null);assert.equal(f.clicks(),0);if(options.existing)assert.equal(f.input.textContent,options.existing);}
 const f=fixture();assert.equal(await f.reader.locate('not a phone',f.canContinue),null);
});
test('interruption preserves what the user started typing',async()=>{const f=fixture({interrupt:true});assert.equal(await f.reader.locate('5491155550001',f.canContinue),null);assert.equal(f.input.textContent,'Busqueda del usuario');});
test('row navigation handles pointer listeners and rejects any element outside the sidebar',()=>{
 const f=fixture();assert.equal(f.reader.openRow(f.row),true);assert.equal(f.clicks(),1);assert.deepEqual(f.events,['pointerdown','mousedown','pointerup','mouseup']);
 const foreign=fixture({foreign:true});assert.equal(foreign.reader.openRow(foreign.row),false);assert.equal(foreign.clicks(),0);
});
