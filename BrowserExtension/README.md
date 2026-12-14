# Conector de WhatsApp Ventas 0.5.0

Extension MV3 local, con nativeMessaging, storage y acceso exclusivo a WhatsApp Web. No lee cookies, no usa APIs internas. Solo envia el texto aprobado al pulsar Enviar en la app. La cola navega la bandeja activa para leer conversaciones y verificar contactos.

## Activacion

1. Instalar Workflow Ventas con scripts/install.sh.
2. En Chrome Ventas, cargar descomprimida la carpeta ~/Applications/Workflow Ventas.app/Contents/Resources/BrowserExtension desde chrome://extensions.
3. Generar el codigo en Conectar canales y emparejar desde Configurar de la extension. El codigo vence a los cinco minutos.
4. Dejar WhatsApp Ventas abierto. Volver a la app: el lector recorre los chats cuando WhatsApp no esta en uso. No hace falta abrir cada conversacion.
5. Tras actualizar, recargar la extension una vez y actualizar la pestana de WhatsApp.

El recorrido se pausa ante interaccion reciente, busqueda o borradores. El foco sin actividad no lo bloquea. Puede marcar mensajes como leidos al abrirlos. Conserva una cola local y reintenta errores con espera creciente. Una sola pestana emparejada puede recorrer la bandeja. La app tiene un interruptor para pausarlo.

## Alcance y verificacion

Ver [documentacion completa](../docs/pending-reader.md). No incluye grupos, archivados ni mensajes no sincronizados. Audios y archivos identificables quedan pendientes de revision; no se supone su contenido.

La captura individual y la persistencia de etiquetas e historial se verificaron en uso real antes de esta version. El nuevo recorrido por lotes tiene pruebas de cola, navegacion, pausa, identidad y permisos; su validacion real requiere recargar esta version en el perfil comercial. No presentar los fixtures como un recorrido productivo ejecutado.

Los mensajes y la cola permanecen en Chrome y en el soporte privado de la app, fuera de Git. Los selectores DOM pueden requerir actualizacion cuando cambie WhatsApp.

## Enviar desde la app

El modulo send-approved.js solo actua ante una orden vigente de un solo uso, reclamada por el host nativo despues de guardar la aprobacion exacta. Comprueba telefono, mensajes y compositor vacio, hace un unico intento y exige evidencia visible de un mensaje saliente nuevo antes de informar enviado. Un timeout posterior al intento es incierto y no reintenta. El recorrido se pausa durante esta operacion. No envia adjuntos. Una version anterior de la extension no puede reclamar las ordenes nuevas.
