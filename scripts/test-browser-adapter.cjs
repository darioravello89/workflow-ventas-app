const test=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const vm=require('node:vm');
const manifest=JSON.parse(fs.readFileSync('BrowserExtension/manifest.json','utf8'));
test('extension requests only WhatsApp reading, native messaging and local storage',()=>{
 assert.deepEqual(manifest.permissions,['nativeMessaging','storage']);assert.deepEqual(manifest.host_permissions,['https://web.whatsapp.com/*']);
 assert(!manifest.permissions.includes('cookies'));assert(!manifest.permissions.includes('debugger'));
});
test('content adapter cannot click, type, fetch cookies or execute remote content',()=>{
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
