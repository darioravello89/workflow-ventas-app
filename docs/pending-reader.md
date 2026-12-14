# Lectura automática de pendientes · 0.4.5

La extensión emparejada con el perfil Ventas recorre la bandeja activa de
WhatsApp Web y abre las conversaciones por lotes. La persona no tiene que abrir
cada chat. La cola local conserva el avance, prioriza los no leídos que detecta
y vuelve al principio periódicamente para buscar novedades mientras continúa
con los chats anteriores. Revisa otra vez cuando cambia el último mensaje.

Requiere la Mac encendida, Chrome con WhatsApp Ventas abierto y la sesión
vinculada. La app muestra el estado del lector y permite pausarlo en Conectar
canales. Se pausa durante 30 segundos tras una interacción,
si hay una búsqueda activa o si el chat abierto contiene un borrador. Una sola
pestaña emparejada puede tener el lector. No abre otras sesiones ni perfiles.

Abrir un chat puede marcar sus mensajes como leídos. El recorrido no escribe en el compositor ni envía mensajes. En 0.5.0 el módulo separado de envío actúa únicamente tras pulsar Enviar en la app y pausa la navegación mientras ejecuta la orden.

Para nombres guardados, abre la información del contacto y acepta solamente un
teléfono internacional inequívoco, confirmado contra el encabezado antes de
importar. Los grupos, títulos ambiguos y teléfonos no verificables quedan sin
procesar, con reintento espaciado. No accede a cookies, claves, APIs internas de
WhatsApp ni contenido ejecutable de los chats.

Alcance: bandeja activa accesible por desplazamiento en WhatsApp Web; no incluye
chats archivados, grupos ni historial que el teléfono no haya sincronizado. La
cola guarda hasta 2000 entradas y revisa hasta 100 mensajes de texto renderizados
por conversación. Los mensajes sin texto identificables se muestran pendientes
de revisar; no se infiere el contenido de audios o archivos. Los selectores DOM
pueden requerir mantenimiento si cambia WhatsApp.

El motor clasifica automáticamente los casos con evidencia explícita y puede
actualizar su clasificación con una nueva revisión del chat. Conserva decisiones
manuales y etiquetas externas. No infiere bloqueo por un tilde ni compra por un
mensaje: Cliente exige cierre confirmado en la ficha. En espera exige fecha
futura ya registrada. Los casos ambiguos conservan su estado.

Nombre y rubro se toman de datos explícitos en mensajes recibidos. Solo se
completan campos vacíos, conservando la identidad confirmada. Con esos mínimos,
un rubro existente en el catálogo y un teléfono verificado se intenta el alta
automática. Una coincidencia única ya existente se vincula; conflictos, fichas
de otro vendedor y duplicados no se fusionan. Sin datos suficientes, el contacto
permanece en la app y la respuesta sugerida pide únicamente lo que falta.

Las etiquetas se guardan en la BD con el historial existente y un evento
idempotente; la app confirma el registro únicamente después de releerlo. Cada
sincronización procesa un lote limitado de altas/vínculos y estados, continuando
con otras fichas si alguna falla. Una falla no se presenta como guardado exitoso.

Después de actualizar una extensión local, recargar su tarjeta una vez y
actualizar la pestaña de WhatsApp. Luego el recorrido es automático. La app y
su código se conservan en el repositorio; la cola, las conversaciones y las
credenciales permanecen fuera de Git.

## Actualizacion del chat seleccionado

La app incorpora entradas nuevas cada 5 segundos, independientemente de la
sincronizacion de BD y aprobaciones. La BD se revisa cada 30 segundos. El lector
prioriza revisar el telefono seleccionado cada 10 segundos, respetando pausas
y disponibilidad de Chrome. Si hace falta buscarlo, usa solamente el buscador
lateral y comprueba su telefono antes de importar; conserva busquedas del usuario.

La ficha muestra los ultimos mensajes y la hora de su propia lectura, separada
de la lectura global. Un borrador se identifica como texto editable no enviado.
Si ya hubo una respuesta saliente, muestra espera de respuesta y no propone otro
seguimiento inmediato. Las ediciones se conservan al llegar mensajes nuevos:
el usuario puede conservar su texto con contexto actualizado o pedir otra
sugerencia. Toda aprobacion anterior sigue invalidada tras cambiar el contexto.

Un error Extension context invalidated indica que la pagina conserva scripts
de una instancia anterior de la extension. Recargar la extension y actualizar
la pestana renueva el contexto. Los errores historicos de Chrome pueden seguir
listados; se deben distinguir de nuevos errores durante la validacion.
