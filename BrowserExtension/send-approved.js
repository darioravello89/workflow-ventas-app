// Runs only in the extension's isolated world after a command claimed by the native host.
// This module never searches chats, sends attachments, or retries a send.
(() => {
 'use strict';
 globalThis.XSoftApprovedSender={
  async send(command, snapshot, readSnapshot) {
   let attempted=false;
   const result=(state,evidence,messageID)=>({id:command.id,state,attempted,evidence,...(messageID?{messageID}: {})});
   try {
    if(!command.id || command.phone!==snapshot.phone || !command.text || command.text.length>4000 || command.expiresAt*1000<Date.now())return result('failed','La aprobación o el destinatario no están vigentes.');
    const same=()=>{const current=readSnapshot();return current && current.phone===snapshot.phone && JSON.stringify(current.messages)===JSON.stringify(snapshot.messages)};
    if(!same())return result('failed','Cambió la conversación antes de preparar el envío.');
    const main=document.querySelector('#main');
    const composer=main?.querySelector('[contenteditable="true"][role="textbox"]');
    if(!composer || composer.innerText.trim())return result('failed','WhatsApp ya tiene un borrador o no permite escribir. No se reemplazó su contenido.');
    composer.focus();
    if(!document.execCommand('insertText',false,command.text))return result('failed','No se pudo preparar el texto aprobado.');
    composer.dispatchEvent(new InputEvent('input',{bubbles:true,inputType:'insertText',data:command.text}));
    await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
    const button=main.querySelector('button[aria-label="Enviar"], [role="button"][aria-label="Enviar"], button[aria-label="Send"], [role="button"][aria-label="Send"]');
    if(!same() || composer.innerText!==command.text || !button || button.disabled || button.getAttribute('aria-disabled')==='true')return result('failed','No se pudo verificar texto, destinatario y botón de envío. El borrador quedó en WhatsApp.');
    // No await between this final verification and the single click.
    attempted=true;button.click();
    const knownIDs=new Set(snapshot.messages.map(m=>m.id));
    const end=Date.now()+15000;
    while(Date.now()<end) {
     await new Promise(resolve=>setTimeout(resolve,250));
     const current=readSnapshot();
     if(!current || current.phone!==snapshot.phone)return result('uncertain','Se cambió de chat después del intento. Revisá el canal original.');
     const message=current.messages.find(m=>!m.incoming && !knownIDs.has(m.id) && m.text===command.text);
     if(message) {
      const row=[...document.querySelectorAll('#main [data-id]')].find(e=>e.getAttribute('data-id')===message.id);
      const status=row?.querySelector('[data-icon="wds-ic-sent"], [data-icon="wds-ic-delivered"], [data-icon="wds-ic-read"], [data-icon="msg-check"], [data-icon="msg-dblcheck"]');
      if(status)return result('sent','Mensaje saliente con confirmación visible en WhatsApp.',message.id);
     }
    }
    return result('uncertain','WhatsApp no confirmó el resultado dentro del plazo. No reintentar sin revisar.');
   }catch{return result(attempted?'uncertain':'failed',attempted?'Resultado desconocido después del intento.':'No se inició el envío.');}
  }
 };
})();
