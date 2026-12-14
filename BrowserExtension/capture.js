// Reads the selected chat. Inbox navigation is isolated in pending-chats.js.
(() => {
  'use strict';
  let timer;
  let remembered=null,capturing=false;
  document.addEventListener?.('pointerdown',event=>{if(event.isTrusted&&event.target?.closest?.('#side [role="row"]'))remembered=null;},true);
  document.addEventListener?.('keydown',event=>{if(event.isTrusted&&event.target?.closest?.('#side'))remembered=null;},true);
  function headerTitle(){const header=document.querySelector('#main header');const title=header?.querySelector('[data-testid="conversation-info-header-chat-title"]')?.textContent?.trim()||header?.querySelector('[title]')?.getAttribute('title')?.trim()||'';return title.replace(/[\u200e\u200f\u202a-\u202e\u2066-\u2069]/g,'').trim();}
  function dateFromLabel(label) {
    const m=/\[(\d{1,2}):(\d{2})(?::\d{2})?,\s*(\d{1,2})\/(\d{1,2})\/(\d{2,4})\]/.exec(label||'');
    if(!m)return null;
    const year=Number(m[5])<100?2000+Number(m[5]):Number(m[5]);
    const date=new Date(`${year}-${m[4].padStart(2,'0')}-${m[3].padStart(2,'0')}T${m[1].padStart(2,'0')}:${m[2]}:00-03:00`);
    return Number.isNaN(date.getTime())?null:date.toISOString();
  }
  function captureSnapshot() {
    const main=document.querySelector('#main');if(!main)return;
    const nodes=[...main.querySelectorAll('[data-id]')].filter(e=>e.querySelector('[data-pre-plain-text]'));
    const ids=nodes.map(e=>e.getAttribute('data-id')||'');
    if(ids.some(x=>x.includes('@g.us')))return;
    const phones=[...new Set(ids.map(x=>/(?:true|false)_(\d{8,15})@c\.us_/.exec(x)?.[1]).filter(Boolean))];
    // New WhatsApp versions expose only opaque message IDs. Accept a visible
    // international phone title only on an explicitly individual contact header.
    const header=main.querySelector('header');
    const title=header?.querySelector('[data-testid="conversation-info-header-chat-title"]')?.textContent?.trim()||'';
    const contact=header?.querySelector('button[aria-label="Información de contacto"], button[aria-label="Contact info"]');
    const titlePhone=contact && /^\+[0-9][0-9 ()-]{6,24}$/.test(title) ? title.replace(/[^0-9]/g,'') : null;
    if(phones.length>1 || (titlePhone && phones.length===1 && phones[0]!==titlePhone))return;
    const verified=contact&&remembered?.title===headerTitle()?remembered.phone:null;
    if(verified&&phones.length===1&&phones[0]!==verified)return;
    const phone=phones[0]||titlePhone||verified;
    if(!phone || !/^[0-9]{8,15}$/.test(phone))return;
    const messages=[];
    for(const el of nodes.slice(-100)) {
      const id=el.getAttribute('data-id');const label=el.querySelector('[data-pre-plain-text]')?.getAttribute('data-pre-plain-text');
      const date=dateFromLabel(label);if(!id||!date)continue;
      let incoming;
      if(/^(true|false)_/.test(id))incoming=id.startsWith('false_');
      else {
        const tailIn=!!el.querySelector('[data-testid="tail-in"], [data-icon="tail-in"]');
        const tailOut=!!el.querySelector('[data-testid="tail-out"], [data-icon="tail-out"], [data-icon="wds-ic-sent"], [data-icon="wds-ic-delivered"], [data-icon="wds-ic-read"], [data-icon="msg-check"], [data-icon="msg-dblcheck"]');
        const sender=/^\[[^\]]+\]\s*(.+):\s*$/.exec(label||'')?.[1]?.trim()||'';
        const fromContact=(/^\+[0-9 ()-]+$/.test(sender) && sender.replace(/[^0-9]/g,'')===phone)||(!!verified&&sender===headerTitle());
        const status=el.querySelector('[data-testid="msg-meta"] [aria-label]')?.getAttribute('aria-label')?.trim()||'';
        const outgoingStatus=/^(Leído|Entregado|Enviado|Read|Delivered|Sent)$/i.test(status);
        // Never treat an unknown direction as an incoming customer message.
        const explicitIn=tailIn||fromContact, explicitOut=tailOut||outgoingStatus;
        if(explicitIn===explicitOut)continue;
        incoming=explicitIn;
      }
      const text=[...el.querySelectorAll('.selectable-text')].map(e=>e.textContent||'').join('\n').slice(0,10000)||'[Mensaje sin texto: revisar audio o archivo en WhatsApp]';
      messages.push({id,text,incoming,date});
    }
    if(!messages.length)return;
    const name=title||main.querySelector('header [title]')?.getAttribute('title')||phone;
    return {phone,name,messages,observedAt:new Date().toISOString()};
  }
  async function publish(){
    if(capturing)return{ok:false};capturing=true;
    try {
      const snapshot=captureSnapshot();if(!snapshot)return{ok:false};
      const reply=await chrome.runtime.sendMessage({type:'snapshot',snapshot,sendAdapter:1});
      if(reply?.send && globalThis.XSoftApprovedSender) {
        const result=await globalThis.XSoftApprovedSender.send(reply.send,snapshot,captureSnapshot);
        await chrome.runtime.sendMessage({type:'send-result',result});
      }
      return reply;
    }catch{return{ok:false};}finally{capturing=false;}
  }
  function scrollToLatest(){const main=document.querySelector('#main');const nodes=main?.querySelectorAll('[data-id]');let node=nodes?.[nodes.length-1];for(let n=0;node&&node!==main&&n<12;node=node.parentElement,n++){if(node.scrollHeight>node.clientHeight+50&&/^(auto|scroll)$/.test(getComputedStyle(node).overflowY)){node.scrollTop=node.scrollHeight;return;}}}
  globalThis.XSoftSalesReader={snapshot:captureSnapshot,title:headerTitle,busy:()=>capturing,scrollToLatest,clearIdentity:()=>{remembered=null;},
    captureNow:publish,rememberPhone:(title,phone)=>{if(headerTitle()!==title||!/^\d{8,15}$/.test(phone))return false;remembered={title,phone};return true;}};
  new MutationObserver(()=>{clearTimeout(timer);timer=setTimeout(publish,1500);}).observe(document.body,{subtree:true,childList:true,characterData:true});
  setInterval(publish,3000);void publish();
})();
