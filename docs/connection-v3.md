# Conexión automática y aprobación móvil (0.3)

La app ya contiene el cliente de sincronización, la cola de publicaciones móviles y un host de Chrome. La activación completa depende del backend y del vínculo del navegador; la ausencia de una conexión se muestra sin reemplazarla por datos de demostración.

## XPortal y chat web

El [PR de backend 750](https://github.com/darioravello89/xgestionbackend/pull/750) agrega el puente autenticado de Ventas. Está en borrador, no fusionado ni desplegado. Lee las fuentes comerciales existentes con IDs de conversación/mensaje y teléfono de origen. Nunca inventa tablas de prospectos ni altera el estado comercial.

La Mac inicia sesión por la API móvil existente y guarda access/refresh tokens en su Llavero, no la contraseña. Actualiza conversaciones cada 30 segundos con paginación acotada y conserva seguimientos, no contactar y ediciones locales. Una fuente cambiada desactualiza la propuesta. La cuenta y el teléfono deben coincidir; un conflicto no fusiona fichas.

El endpoint nuevo devolvió 404 en producción durante la comprobación de esta entrega. No se probó una cuenta real ni se publicaron propuestas sintéticas a la bandeja productiva.

## Aprobación desde iPhone/Android

La acción **Pedir aprobación en el celular** guarda primero la revisión local y publica el snapshot mediante el puente. Se reutilizan Pendientes/Historial/Aprobar/Pedir cambios de XPortal Mobile. El propietario ya autorizado por esa bandeja sigue siendo el revisor; vendedor no recibe permisos de CTO ni su token de servicio.

La Mac consulta el mismo borrador/revisión antes de repetir un POST incierto. Para aceptar una decisión comprueba hash local, hash remoto, origen, revisión vigente, versión de conversación y fecha de respuesta. Editar o recibir un mensaje nuevo invalida la decisión anterior. Pedir cambios guarda el comentario y no aprueba. Una aprobación móvil confirmada crea una única operación asistida, no un envío automático ni una entrega/leído inventados. Se bloquean adjuntos móviles hasta tener un visor seguro; la revisión de estos materiales sigue disponible en la Mac.

La reutilización móvil no necesita una app nueva ni cambios en Flutter para mostrar el mensaje y tomar la decisión existente. Las pruebas con un teléfono real y push siguen pendientes hasta desplegar el backend e ingresar con el revisor autorizado.

## WhatsApp Web

El conector independiente de Codex usa extensión y native messaging; ver [instrucciones y cobertura](../BrowserExtension/README.md). No lee todos los chats cerrados: toma la conversación individual abierta con identidad comprobable. Esta limitación no se presenta como cobertura total de Ventas. La instalación y el emparejamiento son pasos únicos requeridos en el perfil Ventas.

No se conectaron email, anuncios, llamadas ni formularios externos sin un contrato verificado. Las conversaciones del bot comercial web sí tienen adaptador en el puente preparado.

## Activación pendiente

1. Completar build/lint/MySQL del PR 750 en un checkout completo, revisar y desplegar por el procedimiento autorizado.
2. Respetar la ventana de mantenimiento del backend: su AGENTS.md prohíbe interrupciones entre 08:00 y 21:00 de Buenos Aires/Córdoba. No se efectuó ningún reinicio ni despliegue productivo.
3. Ingresar a XPortal en Conectar canales de la app. No enviar contraseñas en este chat.
4. Autorizar instalación de la extensión en Chrome Ventas y emparejarla; verificar captura real de texto sin enviar mensajes.
5. Publicar una revisión elegida expresamente por el usuario y comprobar la respuesta desde XPortal Mobile, y el bloqueo ante un mensaje nuevo.
