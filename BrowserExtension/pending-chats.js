// Navigates only the paired WhatsApp inbox. Never types or clicks a send control.
(() => {
  'use strict';
  let queue,busy=false,lastInput=Date.now(),leaseUntil=0,enabled=false,status='Iniciando lectura',resumed=false,lastTopProbe=0;
  const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
  const clean=s=>String(s||'').replace(/[\u200e\u200f\u202a-\u202e\u2066-\u2069]/g,'').trim();
  for(const name of ['pointerdown','keydown','wheel','touchstart'])document.addEventListener(name,event=>{if(event.isTrusted)lastInput=Date.now();},{capture:true,passive:true});
  function pane(){return document.querySelector('#pane-side');}
  function titleOf(row){return clean(row.querySelector('span[title]:not([data-testid="last-msg-status"])')?.getAttribute('title'));}
  function rows() {
    return [...(pane()?.querySelectorAll('[role="row"]')||[])].map(element=>{
      const key=titleOf(element),labels=[...element.querySelectorAll('[aria-label]')].map(e=>e.getAttribute('aria-label')||'').join(' ');
      const titles=[...element.querySelectorAll('svg title')].map(e=>e.textContent||'').join(' ');
      const text=clean(element.innerText),preview=clean(element.querySelector('[data-testid="last-msg-status"]')?.getAttribute('title')||text);
      return{element,key,preview,time:'',unread:/mensajes? no le[ií]dos?|unread messages?/i.test(labels),draft:/\bBorrador\s*:|\bDraft\s*:/i.test(text),group:/default-group|group-filled/i.test(titles)||!!element.querySelector('[data-icon="default-group"]')};
    }).filter(row=>row.key);
  }
  function hasDraft(){return !!clean(document.querySelector('#main [contenteditable="true"][role="textbox"]')?.textContent);}
  function userBusy(){return Date.now()-lastInput<30000||document.hasFocus()||hasDraft()||globalThis.XSoftSalesReader?.busy();}
  function filtered(){const search=document.querySelector('#side [contenteditable="true"][role="textbox"],#side input');return !!clean(search?.textContent||search?.value);}
  async function permission(){
    const result=await chrome.runtime.sendMessage({type:'reader-status'});
    enabled=result?.ok===true&&result.enabled===true;leaseUntil=Date.now()+12000;return enabled;
  }
  async function report(value){
    status=value;await chrome.runtime.sendMessage({type:'reader-progress',progress:{state:value,pending:queue?.pending||0,observed:queue?.items.length||0,at:new Date().toISOString()}}).catch(()=>{});
  }
  async function save(){await chrome.storage.local.set({salesPendingQueue:queue.json()});}
  async function waitFor(test,ms=7000){const start=Date.now();while(Date.now()-start<ms){if(userBusy())return null;const value=test();if(value)return value;await sleep(250);}return null;}
  async function identify(key) {
    const reader=globalThis.XSoftSalesReader;
    if(reader.snapshot()?.phone)return true;
    if(reader.title()!==key||userBusy())return false;
    const header=document.querySelector('#main header');
    const info=header?.querySelector('button[aria-label^="Información de contacto"],button[aria-label^="Contact info"],[role="button"][aria-label^="Información de contacto"],[role="button"][aria-label^="Contact info"]');
    if(!info)return false;info.click();
    const panel=await waitFor(()=>document.querySelector('[data-testid="chat-info-drawer"]'));
    if(!panel)return false;
    const numbers=[...new Set((panel.innerText.match(/\+[0-9][0-9 ()-]{6,24}[0-9]/g)||[]).map(x=>x.replace(/[^0-9]/g,'')))].filter(x=>x.length>=8&&x.length<=15);
    const close=[...panel.querySelectorAll('button,[role="button"]')].filter(e=>/^(Cerrar|Close)$/i.test((e.getAttribute('aria-label')||e.textContent||'').trim()));
    if(userBusy())return false;
    if(close.length===1)close[0].click();else return false;
    await sleep(300);
    return numbers.length===1&&reader.rememberPhone(key,numbers[0]);
  }
  async function read(candidate,visible) {
    const matches=visible.filter(row=>row.key===candidate.key&&!row.draft&&!row.group);
    if(matches.length!==1||userBusy())return false;
    const signature=candidate.signature;
    const reader=globalThis.XSoftSalesReader;
    matches[0].element.click();
    if(!await waitFor(()=>reader.title()===candidate.key))return false;
    if(!await identify(candidate.key))return false;
    if(!await waitFor(()=>reader.snapshot()))return false;
    reader.scrollToLatest?.();
    // Wait for the message list to settle; never import a previous conversation.
    const before=JSON.stringify(reader.snapshot()?.messages);
    await sleep(1500);
    if(userBusy()||reader.title()!==candidate.key)return false;
    if(before!==JSON.stringify(reader.snapshot()?.messages)){await sleep(1500);if(userBusy()||reader.title()!==candidate.key)return false;}
    const snapshot=reader.snapshot(),expected=/^\+/.test(candidate.key)?candidate.key.replace(/[^0-9]/g,''):null;
    if(!snapshot||(expected&&snapshot.phone!==expected))return false;
    const result=await reader.captureNow();
    if(result?.ok===true)queue.finish(candidate.key,signature,true);
    return result?.ok===true;
  }
  async function discover(){
    const list=pane();if(!list)return;
    if(list.scrollTop>list.clientHeight&&Date.now()-lastTopProbe>60000&&!userBusy()){
      lastTopProbe=Date.now();const resumeAt=list.scrollTop;list.scrollTop=0;await sleep(500);
      for(let count=0;count<5&&!userBusy();count++){
        const top=rows();queue.discover(top);const next=queue.next(top.map(x=>x.key));if(!next)break;
        if(!await read(next,top))queue.finish(next.key,next.signature,false);
      }
      if(!userBusy()){list.scrollTop=resumeAt;queue.cursor=resumeAt;}
      await save();await report('Revisando novedades y retomando recorrido');return;
    }
    const visible=rows().filter(row=>!/^(Administraci[oó]n|Cobros|Cobranzas|Soporte XSoft|Xsoft Sistemas)(\s|\(|$)/i.test(row.key));queue.discover(visible);
    const candidate=queue.next(visible.map(x=>x.key));
    if(candidate) {
      await report('Revisando conversaciones');
      if(!await read(candidate,visible))queue.finish(candidate.key,candidate.signature,false);
      await save();return;
    }
    if(userBusy())return;
    if(!resumed&&queue.cursor>0){resumed=true;list.scrollTop=queue.cursor;await report('Retomando recorrido');return;}
    resumed=true;
    const bottom=list.scrollTop+list.clientHeight>=list.scrollHeight-8;
    if(!bottom){list.scrollTop+=Math.max(400,list.clientHeight*0.8);queue.cursor=list.scrollTop;await save();await report('Buscando pendientes');return;}
    // A new sweep discovers chats that moved to the top while older ones were read.
    list.scrollTop=0;queue.cursor=0;await save();await report('Bandeja recorrida; esperando novedades');
  }
  async function tick(){
    if(busy)return;busy=true;
    try {
      if(!queue)queue=new globalThis.XSoftPendingQueue((await chrome.storage.local.get('salesPendingQueue')).salesPendingQueue);
      if(Date.now()>leaseUntil)await permission();
      if(!enabled){await report('Lectura pausada');return;}
      if(userBusy()||filtered()){await report('Pausado mientras usás WhatsApp');return;}
      if(!pane()){await report('Esperando WhatsApp');return;}
      await discover();
    }catch{await report('Lectura pendiente de reintento').catch(()=>{});}finally{busy=false;}
  }
  globalThis.XSoftPendingScanner={tick,status:()=>({state:status,pending:queue?.pending||0})};
  setInterval(tick,5000);void tick();
})();
