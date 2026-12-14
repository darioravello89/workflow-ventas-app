document.getElementById('pair').addEventListener('click',async()=>{
  if(!document.getElementById('profile').checked){document.getElementById('result').textContent='Verificá primero que este perfil sea Ventas.';return;}
  const result=await chrome.runtime.sendMessage({type:'pair',profile:'Ventas',code:document.getElementById('code').value.trim()});
  document.getElementById('code').value='';document.getElementById('result').textContent=result.ok?'Perfil vinculado. Dejá WhatsApp Ventas abierto y volvé a la app: el lector recorrerá la bandeja automáticamente.':result.message;
});
