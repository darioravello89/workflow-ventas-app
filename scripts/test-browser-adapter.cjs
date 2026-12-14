const test=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const vm=require('node:vm');
const manifest=JSON.parse(fs.readFileSync('BrowserExtension/manifest.json','utf8'));
test('extension requests only WhatsApp reading, native messaging and local storage',()=>{
 assert.deepEqual(manifest.permissions,['nativeMessaging','storage']);assert.deepEqual(manifest.host_permissions,['https://web.whatsapp.com/*']);
 assert(!manifest.permissions.includes('cookies'));assert(!manifest.permissions.includes('debugger'));
});
test('capture module does not manipulate chat UI, read cookies or execute remote content',()=>{
 const code=fs.readFileSync('BrowserExtension/capture.js','utf8');
 for(const forbidden of ['.click(','.dispatchEvent(','.value =','document.cookie','fetch(','eval(','new Function'])assert(!code.includes(forbidden),forbidden);
});
test('capture aborts safely if WhatsApp identity cannot be verified',async()=>{
 let sent=0,callback;
 const context={document:{querySelector:()=>null,body:{}},MutationObserver:class{constructor(cb){callback=cb}observe(){}},setInterval:()=>{},setTimeout:()=>{},clearTimeout:()=>{},chrome:{runtime:{sendMessage:async()=>{sent++}}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/capture.js','utf8'),context);await Promise.resolve();assert.equal(sent,0);
});
test('worker refuses a message from another origin before native messaging',async()=>{
 let listener,sends=0;
 const context={URL,crypto:{randomUUID:()=> '00000000-0000-4000-8000-000000000001'},chrome:{action:{onClicked:{addListener:()=>{}}},storage:{local:{get:async()=>({paired:true})}},runtime:{getURL:p=>'chrome-extension://test/'+p,onMessage:{addListener:fn=>listener=fn},sendNativeMessage:async()=>{sends++;return{ok:true}}}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/worker.js','utf8'),context);
 const response=await new Promise(resolve=>listener({type:'snapshot',snapshot:{}},{frameId:0,tab:{},url:'https://example.com'},resolve));assert.equal(response.ok,false);assert.equal(sends,0);
});
async function captureFixture({title='+54 9 11 5555-0000',contact=true,jid=null,directions=['in','out']}={}) {
 const sent=[];
 const nodes=directions.map((direction,i)=>({
  getAttribute:()=>jid?`${direction==='in'?'false':'true'}_${jid}@c.us_${i}`:`OPAQUE${i}`,
  querySelector:selector=>selector==='[data-pre-plain-text]'?{getAttribute:()=> direction==='phone-in'?'[10:12, 14/12/2026] +54 9 11 5555-0000: ':'[10:12, 14/12/2026]'}:selector.includes('tail-in')?direction==='in'?{}:null:selector.includes('tail-out')?direction==='out'?{}:null:selector.includes('msg-meta')&&direction==='status-out'?{getAttribute:()=> ' Leído '}:null,
  querySelectorAll:()=>[{textContent:`message ${i}`}]
 }));
 const header={querySelector:selector=>selector.includes('chat-title')?{textContent:title}:contact?{}:null};
 const main={querySelector:selector=>selector==='header'?header:null,querySelectorAll:()=>nodes};
 const context={document:{querySelector:()=>main,body:{}},MutationObserver:class{observe(){}},setInterval:()=>{},setTimeout:()=>{},clearTimeout:()=>{},chrome:{runtime:{sendMessage:async m=>{sent.push(m)}}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/capture.js','utf8'),context);
 await Promise.resolve();return sent;
}
test('opaque IDs use verified visible international phone and explicit direction',async()=>{
 const sent=await captureFixture();assert.equal(sent.length,1);assert.equal(sent[0].snapshot.phone,'5491155550000');assert.deepEqual(Array.from(sent[0].snapshot.messages,m=>m.incoming),[true,false]);
});
test('opaque IDs with a contact name or group header are not assigned a guessed phone',async()=>{
 assert.equal((await captureFixture({title:'Lucia'})).length,0);
 assert.equal((await captureFixture({contact:false})).length,0);
});
test('conflicting identity and unknown message direction are excluded',async()=>{
 assert.equal((await captureFixture({jid:'5491199990000'})).length,0);
 assert.equal((await captureFixture({directions:['unknown']})).length,0);
});
test('consecutive messages use exact contact phone or visible outgoing status',async()=>{
 const sent=await captureFixture({directions:['in','phone-in','out','status-out','unknown']});
 assert.equal(sent.length,1);assert.deepEqual(Array.from(sent[0].snapshot.messages,m=>m.incoming),[true,true,false,false]);
});
function approvedSenderFixture(options={}) {
 let clicks=0,inserts=0,tick=0;
 const snapshot={phone:'5491155550000',messages:[{id:'in-1',text:'Info',incoming:true,date:'2026-12-14T12:00:00Z'}]};
 const command={id:'fixture-command',phone:options.wrongPhone?'5491155559999':snapshot.phone,text:'Hola Ana! Qué negocio tenés?',expiresAt:Date.now()/1000+60};
 const composer={innerText:options.existingDraft?'Borrador previo':'',focus(){},dispatchEvent(){}};
 const button={disabled:false,getAttribute:()=>null,click(){clicks++}};
 const main={querySelector:selector=>selector.startsWith('[contenteditable')?composer:options.noSendButton?null:button};
 const row={getAttribute:()=> 'out-1',querySelector:()=> options.noAcknowledgement?null:{}};
 const context={document:{querySelector:()=>main,querySelectorAll:()=>[row],execCommand:(action,unused,text)=>{inserts++;composer.innerText=text;return true}},InputEvent:class{},requestAnimationFrame:cb=>cb(),setTimeout:cb=>cb(),Date:class extends Date {static now(){return Date.now()+(options.noAcknowledgement?tick++*1000:0)}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/send-approved.js','utf8'),context);
 function read(){
  if(options.changedChat && composer.innerText)return{phone:'5491155559999',messages:[]};
  return clicks?{...snapshot,messages:[...snapshot.messages,{id:'out-1',text:command.text,incoming:false,date:'2026-12-14T12:01:00Z'}]}:snapshot;
 }
 return {run:()=>context.XSoftApprovedSender.send(command,snapshot,read),clicks:()=>clicks,inserts:()=>inserts,composer};
}
test('approved sender rejects another recipient and preserves existing drafts',async()=>{
 for(const options of [{wrongPhone:true},{existingDraft:true}]){
  const f=approvedSenderFixture(options),r=await f.run();assert.equal(r.state,'failed');assert.equal(r.attempted,false);assert.equal(f.clicks(),0);assert.equal(f.inserts(),0);
 }
});
test('approved sender verifies the chat again after preparing text',async()=>{
 const f=approvedSenderFixture({changedChat:true}),r=await f.run();assert.equal(r.state,'failed');assert.equal(r.attempted,false);assert.equal(f.clicks(),0);
});
test('approved sender clicks once and requires a new outgoing ID with a confirmation icon',async()=>{
 const f=approvedSenderFixture(),r=await f.run();assert.equal(r.state,'sent');assert.equal(r.messageID,'out-1');assert.equal(f.clicks(),1);
});
test('missing acknowledgement after a click is uncertain and never retried',async()=>{
 const f=approvedSenderFixture({noAcknowledgement:true}),r=await f.run();assert.equal(r.state,'uncertain');assert.equal(r.attempted,true);assert.equal(f.clicks(),1);
});
test('worker keeps one native connection and rejects inactive tabs',async()=>{
 let listener,nativeListener,connections=0;const payloads=[];
 const context={
  URL,crypto:{randomUUID:()=> '00000000-0000-4000-8000-000000000001'},
  chrome:{
   windows:{getLastFocused:async()=>({id:7})},action:{onClicked:{addListener(){}}},
   storage:{local:{get:async()=>({paired:true,instanceId:'00000000-0000-4000-8000-000000000001'})}},
   runtime:{
    getURL:p=>'chrome-extension://test/'+p,onMessage:{addListener:fn=>listener=fn},
    connectNative:()=>{
     connections++;
     return {onMessage:{addListener:fn=>nativeListener=fn},onDisconnect:{addListener(){}},postMessage:p=>{payloads.push(p);queueMicrotask(()=>nativeListener({ok:true}))}};
    }
   }
  }
 };
 vm.runInNewContext(fs.readFileSync('BrowserExtension/worker.js','utf8'),context);
 const call=active=>new Promise(resolve=>listener({type:'snapshot',snapshot:{}},{frameId:0,tab:{active,windowId:7},url:'https://web.whatsapp.com/'},resolve));
 assert.equal((await call(false)).ok,false);assert.equal(connections,0);
 await call(true);await call(true);assert.equal(connections,1);assert.equal(payloads.length,2);
});
