'use strict';
const HOST='com.xsoft.workflow_ventas';
let nativePort=null, waiters=[];
function native(message) {
  if(!nativePort) {
    nativePort=chrome.runtime.connectNative(HOST);
    nativePort.onMessage.addListener(result=>{const waiter=waiters.shift();if(waiter)waiter.resolve(result)});
    nativePort.onDisconnect.addListener(()=>{const pending=waiters;waiters=[];nativePort=null;pending.forEach(w=>w.reject(new Error('Native host disconnected')));void chrome.runtime.lastError;});
  }
  return new Promise((resolve,reject)=>{waiters.push({resolve,reject});nativePort.postMessage(message)});
}

async function instance(){const s=await chrome.storage.local.get('instanceId');if(s.instanceId)return s.instanceId;const id=crypto.randomUUID();await chrome.storage.local.set({instanceId:id});return id;}
chrome.action.onClicked.addListener(()=>chrome.runtime.openOptionsPage());
chrome.runtime.onMessage.addListener((message,sender,reply)=>{
  (async()=>{
    const ownPage=sender.url===chrome.runtime.getURL('options.html');
    const whatsapp=sender.frameId===0 && sender.tab && new URL(sender.url).origin==='https://web.whatsapp.com';
    if(message?.type==='pair' && ownPage && message.profile==='Ventas') {
      const result=await native({type:'pair',profile:'Ventas',code:message.code,instanceId:await instance()});
      if(result.ok)await chrome.storage.local.set({paired:true});return result;
    }
    if(['snapshot','send-result'].includes(message?.type) && whatsapp && sender.tab.active===true && (await chrome.storage.local.get('paired')).paired) {
      if(message.type==='snapshot' && (await chrome.windows.getLastFocused()).id!==sender.tab.windowId)return {ok:false,message:'Se observa solo la ventana comercial activa.'};
      return await native({type:message.type,instanceId:await instance(),snapshot:message.snapshot,result:message.result});
    }
    return {ok:false,message:'Origen o emparejamiento no autorizado.'};
  })().then(reply).catch(()=>reply({ok:false,message:'No se pudo conectar con Workflow Ventas. Verificá la app y el emparejamiento.'}));
  return true;
});
