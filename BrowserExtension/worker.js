'use strict';
const HOST='com.xsoft.workflow_ventas';
async function instance(){const s=await chrome.storage.local.get('instanceId');if(s.instanceId)return s.instanceId;const id=crypto.randomUUID();await chrome.storage.local.set({instanceId:id});return id;}
chrome.action.onClicked.addListener(()=>chrome.runtime.openOptionsPage());
chrome.runtime.onMessage.addListener((message,sender,reply)=>{
  (async()=>{
    const ownPage=sender.url===chrome.runtime.getURL('options.html');
    const whatsapp=sender.frameId===0 && sender.tab && new URL(sender.url).origin==='https://web.whatsapp.com';
    if(message?.type==='pair' && ownPage && message.profile==='Ventas') {
      const result=await chrome.runtime.sendNativeMessage(HOST,{type:'pair',profile:'Ventas',code:message.code,instanceId:await instance()});
      if(result.ok)await chrome.storage.local.set({paired:true});return result;
    }
    if(message?.type==='snapshot' && whatsapp && (await chrome.storage.local.get('paired')).paired) {
      return await chrome.runtime.sendNativeMessage(HOST,{type:'snapshot',instanceId:await instance(),snapshot:message.snapshot});
    }
    return {ok:false,message:'Origen o emparejamiento no autorizado.'};
  })().then(reply).catch(()=>reply({ok:false,message:'No se pudo conectar con Workflow Ventas. Verificá la app y el emparejamiento.'}));
  return true;
});
