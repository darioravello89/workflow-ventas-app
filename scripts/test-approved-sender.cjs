const test=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const vm=require('node:vm');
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
