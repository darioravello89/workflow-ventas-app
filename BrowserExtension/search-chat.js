// Search navigation only. This module cannot access the message composer.
(() => {
  'use strict';
  const clean=s=>String(s||'').replace(/[\u200b-\u200f\ufeff\u202a-\u202e\u2066-\u2069]/g,'').trim();
  const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));
  function field(){return document.querySelector('#side [contenteditable="true"][role="textbox"][aria-label="Buscar un chat o iniciar uno nuevo"],#side [contenteditable="true"][role="textbox"][aria-label="Search or start a new chat"]');}
  function replace(input,text){
    input.focus();const range=document.createRange();range.selectNodeContents(input);
    const selection=window.getSelection();selection.removeAllRanges();selection.addRange(range);
    if(!document.execCommand(text?'insertText':'delete',false,text||null))return false;
    input.dispatchEvent(new InputEvent('input',{bubbles:true,inputType:text?'insertText':'deleteContentBackward',data:text||null}));
    return clean(input.textContent)===text;
  }
  async function locate(phone,canContinue){
    if(!/^[0-9]{8,15}$/.test(phone)||!canContinue())return null;
    const input=field();if(!input||clean(input.textContent))return null;
    if(!replace(input,phone))return null;
    let candidate=null;
    for(let n=0;n<24&&canContinue();n++){
      await sleep(250);
      const rows=[...document.querySelectorAll('#side [role="row"]')].filter(el=>el.querySelector('span[title]:not([data-testid="last-msg-status"])'));
      // Debounced results must settle and show one match; never pick the first of many.
      if(n>=3&&rows.length===1){candidate=rows[0];break;}
    }
    if(!candidate||!canContinue()){
      if(canContinue()&&field()===input&&clean(input.textContent)===phone)replace(input,'');
      return null;
    }
    return{element:candidate,release:()=>{if(canContinue()&&field()===input&&clean(input.textContent)===phone)replace(input,'');}};
  }
  function openRow(element){
    if(!element?.closest('#side')||element.getAttribute('role')!=='row')return false;
    const target=element.querySelector('[role="gridcell"]')||element;
    for(const type of ['pointerdown','mousedown','pointerup','mouseup']){
      const Constructor=type.startsWith('pointer')&&typeof PointerEvent==='function'?PointerEvent:MouseEvent;
      target.dispatchEvent(new Constructor(type,{bubbles:true,cancelable:true,button:0,buttons:type.endsWith('down')?1:0,pointerType:'mouse'}));
    }
    target.click();return true;
  }
  globalThis.XSoftChatSearch={locate,openRow};
})();
