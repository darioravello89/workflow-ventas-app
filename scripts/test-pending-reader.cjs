const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const queueCode=fs.readFileSync('BrowserExtension/pending-queue.js','utf8');
function queue(saved){const c={};vm.runInNewContext(queueCode,c);return new c.XSoftPendingQueue(saved);}
test('persistent queue prioritizes unread, resumes, and requeues changed previews',()=>{
 const q=queue();q.discover([{key:'A',preview:'Info'},{key:'B',preview:'Nuevo',unread:true}],100);
 assert.equal(q.next(['A','B'],100).key,'B');q.finish('B','Nuevo|',true,100);
 const resumed=queue(JSON.parse(JSON.stringify(q.json())));assert.equal(resumed.next(['A','B'],200).key,'A');
 resumed.discover([{key:'B',preview:'Otro mensaje',unread:true}],300);assert.equal(resumed.next(['A','B'],300).key,'B');
});
test('drafts, groups, duplicate titles and stale completions never become completed work',()=>{
 const q=queue();q.discover([{key:'Draft',draft:true},{key:'Group',group:true},{key:'Same',preview:'A'},{key:'Same',preview:'B'},{key:'Safe',preview:'A'}],100);
 assert.equal(q.items.length,1);q.discover([{key:'Safe',preview:'B'}],200);q.finish('Safe','A|',true,250);
 assert.equal(q.next(['Safe'],300).key,'Safe');
});
test('failed reads have bounded backoff and never count as imported',()=>{
 const q=queue();q.discover([{key:'A',preview:'Info'}],100);q.finish('A','Info|',false,100);
 assert.equal(q.pending,1);assert.equal(q.next(['A'],101),undefined);assert.equal(q.next(['A'],70000).key,'A');
});
async function scannerFixture(options={}){
 let now=0,current='',clicks=[],imports=[],stored={},listeners={},scrolled=0;
 const keys=['+54 9 11 5555-0001','+54 9 11 5555-0002'];
 const rows=keys.map((key,i)=>({innerText:key+' Info',click(){clicks.push(key);current=key;},querySelector(sel){
  if(sel.startsWith('span[title]'))return{getAttribute:()=>key};
  if(sel.includes('last-msg-status'))return{getAttribute:()=> 'Info '+i};return null;
 },querySelectorAll(sel){return sel==='[aria-label]'&&i===1?[{getAttribute:()=> '1 mensaje no leído'}]:[];}}));
 const pane={scrollTop:0,clientHeight:500,scrollHeight:500,querySelectorAll:()=>rows};
 const document={hasFocus:()=>!!options.focused,addEventListener:(n,fn)=>listeners[n]=fn,
  querySelector(sel){if(sel==='#pane-side')return pane;if(sel.includes('contenteditable')&&sel.includes('#main'))return{textContent:options.draft?'Texto escrito':''};return null;}};
 const reader={title:()=>current,busy:()=>false,snapshot:()=>current?{phone:options.wrongPhone?'5491199999999':current.replace(/\D/g,''),messages:[{id:'m',text:'Info',incoming:true}]}:null,
  async captureNow(){imports.push(current);return{ok:!options.nativeFailure};},rememberPhone:()=>true};
 const context={document,globalThis:null,Date:class extends Date{constructor(...args){super(...(args.length?args:[now]));}static now(){return now;}},
  setInterval:()=>{},setTimeout:fn=>{now+=1500;if(options.interrupt&&clicks.length)listeners.keydown({isTrusted:true});fn();},
  chrome:{storage:{local:{get:async()=>stored,set:async v=>Object.assign(stored,v)}},runtime:{sendMessage:async m=>m.type==='reader-status'?{ok:true,enabled:!options.disabled,focusPhone:options.focusPhone}:{ok:true}}},XSoftSalesReader:reader};
 delete context.globalThis;vm.createContext(context);vm.runInContext(queueCode,context);vm.runInContext(fs.readFileSync('BrowserExtension/pending-chats.js','utf8'),context);
 for(let i=0;i<12;i++)await Promise.resolve();
 return{async tick(delta=60000){now+=delta;if(options.recentInput)listeners.keydown({isTrusted:true});await context.XSoftPendingScanner.tick();},clicks,imports,stored,status:()=>context.XSoftPendingScanner.status()};
}
test('background reader imports two chats without user opening either',async()=>{
 const f=await scannerFixture();await f.tick();await f.tick();assert.equal(f.imports.length,2);assert.notEqual(f.imports[0],f.imports[1]);
 assert.equal(f.stored.salesPendingQueue.items.filter(i=>i.readAt).length,2);
});
test('reader pauses for interaction, drafts and disabled pairing before navigation',async()=>{
 for(const options of [{recentInput:true},{draft:true},{disabled:true}]){const f=await scannerFixture(options);await f.tick();assert.equal(f.clicks.length,0);assert.equal(f.imports.length,0);}
});
test('an idle focused page does not prevent automatic processing',async()=>{const f=await scannerFixture({focused:true});await f.tick();assert.equal(f.imports.length,1);});
test('the selected conversation is refreshed again even after its queue item was completed',async()=>{
 const f=await scannerFixture({focusPhone:'5491155550001'});await f.tick();await f.tick(5000);await f.tick(5000);
 assert.equal(f.imports.length,3);assert.equal(f.imports[1],'+54 9 11 5555-0001');assert.equal(f.imports[2],'+54 9 11 5555-0001');
});
test('identity mismatch and user takeover prevent capture',async()=>{
 for(const options of [{wrongPhone:true},{interrupt:true}]){const f=await scannerFixture(options);await f.tick();assert.equal(f.imports.length,0);}
});
test('native failure leaves the conversation pending for later reconciliation',async()=>{
 const f=await scannerFixture({nativeFailure:true});await f.tick();assert.equal(f.stored.salesPendingQueue.items.filter(i=>i.readAt).length,0);
});
test('scanner never types into a composer, sends messages, reads cookies or calls internal APIs',()=>{
 const code=fs.readFileSync('BrowserExtension/pending-chats.js','utf8');for(const token of ['execCommand','dispatchEvent','document.cookie','fetch(','WebSocket','message-send','[data-icon="send"]'])assert(!code.includes(token),token);
});
async function workerFixture(){
 let callback,stored={paired:true,instanceId:'00000000-0000-4000-8000-000000000001'},native=[];
 const c={URL,crypto:{randomUUID:()=>stored.instanceId},chrome:{tabs:{get:async id=>({id,url:'https://web.whatsapp.com/'})},action:{onClicked:{addListener(){}}},storage:{local:{get:async()=>stored,set:async v=>Object.assign(stored,v)}},runtime:{getURL:p=>'chrome-extension://test/'+p,onMessage:{addListener:fn=>callback=fn},sendNativeMessage:async(h,m)=>{native.push(m);return{ok:true,enabled:true};}}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/worker.js','utf8'),c);
 return{send:(tab,type='reader-status')=>new Promise(resolve=>callback({type,snapshot:{}},{frameId:0,url:'https://web.whatsapp.com/',tab:{id:tab,active:false}},resolve)),native};
}
test('only one paired tab can obtain a reader lease, including simultaneous requests',async()=>{
 const f=await workerFixture();const result=await Promise.all([f.send(1),f.send(2)]);assert.equal(result.filter(r=>r.ok).length,1);
 assert.equal((await f.send(1,'snapshot')).ok,true);assert.equal((await f.send(2,'snapshot')).ok,false);
});
