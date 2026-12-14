// Persistent local queue. Conversation text never leaves this Chrome profile and Mac.
(() => {
  'use strict';
  class PendingQueue {
    constructor(saved={}) { this.items=Array.isArray(saved.items)?saved.items.slice(-2000):[];this.cursor=Number(saved.cursor)||0; }
    discover(rows,now=Date.now()) {
      const counts=new Map();for(const row of rows)counts.set(row.key,(counts.get(row.key)||0)+1);
      for(const row of rows) {
        if(!row.key||row.key.length>200||counts.get(row.key)!==1||row.draft||row.group)continue;
        const signature=String(row.preview||'').slice(0,500)+'|'+String(row.time||'');
        let item=this.items.find(x=>x.key===row.key);
        if(!item) { item={key:row.key,signature,seenAt:now,readAt:0,retryAt:0,attempts:0};this.items.push(item); }
        else if(item.signature!==signature) {item.signature=signature;item.readAt=0;item.retryAt=0;item.attempts=0;}
        item.unread=!!row.unread;item.seenAt=now;
        if(Number.isFinite(row.scrollAt))item.scrollAt=row.scrollAt;
      }
      if(this.items.length>2000)this.items.sort((a,b)=>a.seenAt-b.seenAt).splice(0,this.items.length-2000);
    }
    next(visibleKeys,now=Date.now()) {
      return this.items.filter(x=>visibleKeys.includes(x.key)&&(!x.readAt||now-x.readAt>6*3600*1000)&&now>=x.retryAt)
        .sort((a,b)=>Number(b.unread)-Number(a.unread)||a.readAt-b.readAt||a.seenAt-b.seenAt)[0];
    }
    finish(key,signature,ok,now=Date.now()) {
      const item=this.items.find(x=>x.key===key);if(!item||item.signature!==signature)return;
      if(ok){item.readAt=now;item.retryAt=0;item.attempts=0;}
      else{item.attempts=(item.attempts||0)+1;item.retryAt=now+Math.min(6*3600*1000,30000*2**Math.min(item.attempts,9));}
    }
    get pending(){return this.items.filter(x=>!x.readAt).length;}
    json(){return{items:this.items,cursor:this.cursor};}
  }
  globalThis.XSoftPendingQueue=PendingQueue;
})();
