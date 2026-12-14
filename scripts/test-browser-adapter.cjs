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
async function captureFixture({title='+54 9 11 5555-0000',contact=true,jid=null,directions=['in','out'],verifiedPhone=null,clearIdentity=false}={}) {
 const sent=[];
 const nodes=directions.map((direction,i)=>({
  getAttribute:()=>jid?`${direction==='in'?'false':'true'}_${jid}@c.us_${i}`:`OPAQUE${i}`,
  querySelector:selector=>selector==='[data-pre-plain-text]'?{getAttribute:()=> direction==='phone-in'?'[10:12, 14/12/2026] +54 9 11 5555-0000: ':'[10:12, 14/12/2026]'}:selector.includes('tail-in')?direction==='in'?{}:null:selector.includes('tail-out')?direction==='out'?{}:null:selector.includes('msg-meta')&&direction==='status-out'?{getAttribute:()=> ' Leído '}:null,
  querySelectorAll:()=>[{textContent:`message ${i}`}]
 }));
 const header={querySelector:selector=>selector.includes('chat-title')?{textContent:title}:contact?{}:null};
 const main={querySelector:selector=>selector==='header'?header:null,querySelectorAll:()=>nodes};
 const context={document:{querySelector:selector=>selector==='#main header'?header:main,body:{}},MutationObserver:class{observe(){}},setInterval:()=>{},setTimeout:()=>{},clearTimeout:()=>{},chrome:{runtime:{sendMessage:async m=>{sent.push(m)}}}};
 vm.runInNewContext(fs.readFileSync('BrowserExtension/capture.js','utf8'),context);
 await Promise.resolve();
 if(verifiedPhone){context.XSoftSalesReader.rememberPhone(title,verifiedPhone);await context.XSoftSalesReader.captureNow();}
 if(clearIdentity){context.XSoftSalesReader.clearIdentity();await context.XSoftSalesReader.captureNow();}
 return sent;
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
test('named contacts require a verified phone and navigation clears that proof',async()=>{
 assert.equal((await captureFixture({title:'Ana'})).length,0);
 const sent=await captureFixture({title:'Ana',verifiedPhone:'5491155550000',clearIdentity:true});
 assert.equal(sent.length,1);assert.equal(sent[0].snapshot.phone,'5491155550000');
 assert.equal((await captureFixture({title:'Ana',contact:false,verifiedPhone:'5491155550000'})).length,0);
});
