# Lectura automática de pendientes · 0.4.4

La extensión emparejada con el perfil Ventas recorre la bandeja activa de
WhatsApp Web y abre las conversaciones por lotes. La persona no tiene que abrir
cada chat. La cola local conserva el avance, prioriza los no leídos que detecta
y vuelve al principio periódicamente para buscar novedades mientras continúa
con los chats anteriores. Revisa otra vez cuando cambia el último mensaje.

Requiere la Mac encendida, Chrome con WhatsApp Ventas abierto y la sesión
vinculada. La app muestra el estado del lector y permite pausarlo en Conectar
canales. Se pausa al usar WhatsApp, durante 30 segundos tras una interacción,
si hay una búsqueda activa o si el chat abierto contiene un borrador. Una sola
pestaña emparejada puede tener el lector. No abre otras sesiones ni perfiles.

Abrir un chat puede marcar sus mensajes como leídos. Nunca escribe en el
compositor ni envía mensajes. Las aprobaciones de envío son independientes.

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
