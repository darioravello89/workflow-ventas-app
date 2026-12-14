'use strict';
const HOST='com.xsoft.workflow_ventas';
async function instance(){const s=await chrome.storage.local.get('instanceId');if(s.instanceId)return s.instanceId;const id=crypto.randomUUID();await chrome.storage.local.set({instanceId:id});return id;}
let ownerChain=Promise.resolve();
async function claimReaderTab(sender) {
  const saved=await chrome.storage.local.get('salesReaderTab');
  if(saved.salesReaderTab===sender.tab.id)return true;
  if(saved.salesReaderTab!=null){try{const tab=await chrome.tabs.get(saved.salesReaderTab);if(tab.url?.startsWith('https://web.whatsapp.com/'))return false;}catch{}}
  await chrome.storage.local.set({salesReaderTab:sender.tab.id});return true;
}
function ownedReaderTab(sender){const next=ownerChain.then(()=>claimReaderTab(sender));ownerChain=next.catch(()=>{});return next;}
chrome.action.onClicked.addListener(()=>chrome.runtime.openOptionsPage());
chrome.runtime.onMessage.addListener((message,sender,reply)=>{
  (async()=>{
    const ownPage=sender.url===chrome.runtime.getURL('options.html');
    const whatsapp=sender.frameId===0 && sender.tab && new URL(sender.url).origin==='https://web.whatsapp.com';
    if(message?.type==='pair' && ownPage && message.profile==='Ventas') {
      const result=await chrome.runtime.sendNativeMessage(HOST,{type:'pair',profile:'Ventas',code:message.code,instanceId:await instance()});
      if(result.ok)await chrome.storage.local.set({paired:true,salesReaderTab:null});return result;
    }
    if(!whatsapp||!(await chrome.storage.local.get('paired')).paired)return{ok:false,message:'Origen o emparejamiento no autorizado.'};
    if(message.type==='reader-status'||message.type==='reader-progress'){
      if(!await ownedReaderTab(sender))return{ok:false,message:'Ya hay otra pestaña comercial observada.'};
      return await chrome.runtime.sendNativeMessage(HOST,{type:message.type,instanceId:await instance(),progress:message.progress});
    }
    if(message?.type==='send-result') {
      if(!await ownedReaderTab(sender))return{ok:false};
      return await chrome.runtime.sendNativeMessage(HOST,{type:'send-result',instanceId:await instance(),result:message.result});
    }
    if(message?.type==='snapshot') {
      if(!await ownedReaderTab(sender))return{ok:false};
      const control=await chrome.runtime.sendNativeMessage(HOST,{type:'reader-status',instanceId:await instance()});
      if(sender.tab.active!==true&&control.enabled!==true)return{ok:false};
      return await chrome.runtime.sendNativeMessage(HOST,{type:'snapshot',instanceId:await instance(),snapshot:message.snapshot,sendAdapter:message.sendAdapter===1?1:0});
    }
    return {ok:false,message:'Origen o emparejamiento no autorizado.'};
  })().then(reply).catch(()=>reply({ok:false,message:'No se pudo conectar con Workflow Ventas. Verificá la app y el emparejamiento.'}));
  return true;
});
