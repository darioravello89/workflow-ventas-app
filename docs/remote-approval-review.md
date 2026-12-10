# Revisión del mecanismo existente y los inputs de Ventas

Registro de la inspección inicial de código del 10/12/2026. **Actualización:** el cliente y el puente se implementaron después en 0.3; ver [estado vigente y activación](connection-v3.md). Las limitaciones de este documento describen el punto de partida. La existencia de código no prueba despliegue, permisos de vendedor ni una app móvil actualizada en un dispositivo real.

## Lo que ya estaba armado

Se inspeccionaron el módulo WORKFLOW de `xportal-app-mobile` (documentación y repositorio de datos), y las rutas, política y autorización de consultas WORKFLOW en `xgestionbackend`. No se copió código privado a este repositorio público.

La app móvil existente utiliza la sesión segura de XPortal. Tiene Pendientes, Historial, detalles, imágenes de revisión y acciones Aprobar/Pedir cambios. La respuesta incluye revisión y huella; una revisión reemplazada no puede aprobarse y los cambios requieren comentario. El backend vuelve a comprobar la identidad y el ámbito de autorización.

La publicación de consultas usa un canal interno de servicio. No es un endpoint de vendedor. La lectura/respuesta móvil está restringida explícitamente al revisor y ámbito CTO; los permisos no se obtienen por ocultar o mostrar un menú. Por eso no basta con que Workflow Ventas utilice las mismas rutas o guarde una solicitud local para considerarla aprobación remota.

## Reutilización propuesta

Reutilizar la bandeja, controles de revisión vigente, notificaciones genéricas y lectura posterior de la decisión de XPortal Mobile, mediante un puente autorizado de Ventas en el backend. Ese puente debe validar productor, prospecto y cuenta, destinatario, canal, texto, enlaces, adjuntos por hash, versión de conversación y revisor autorizado.

No incluir el token interno de servicio en la app macOS ni ampliar permisos de vendedor a CTO como solución de integración. El servidor debe publicar la revisión con un alcance de Ventas y devolver un recibo consultable. Al cambiar texto/enfoque/destinatario/material o recibir un mensaje, la decisión anterior debe quedar inservible. La respuesta remota debe conciliarse contra esa revisión y su contenido exacto antes de habilitar cualquier acción de envío. El sistema no debe convertir el comentario de Pedir cambios en una aprobación.

Solicitar una nueva skill es una solicitud de capacidad, no autorización para instalar software, ejecutar acciones ni enviar mensajes. Puede reutilizar una consulta de tipo decisión una vez que el puente de Ventas esté habilitado, manteniendo esa distinción.

## Estado de esta entrega

- Mac: propuesta editable, revisión, aprobación local, cambio de enfoque y solicitud de skill con registro persistente.
- Solicitudes de skill/enfoque: locales, sin publicación remota ni ejecución de una skill.
- Móvil: mecanismo existente inspeccionado; no modificado ni desplegado en esta entrega.
- Puente de Ventas, autenticación y pruebas desde iPhone/Android reales: pendientes. No hay push ni decisión remota simulados en la app.

## Inputs encontrados

| Origen | Evidencia | Estado en Workflow Ventas |
| --- | --- | --- |
| WhatsApp Web de Chrome Ventas | Sesión comercial y apertura por perfil comprobadas | Historial manual, sin escucha en vivo |
| WhatsApp interno de XPortal | Integración de WhatsApp presente en backend; acceso autenticado a eventos | Historial manual; falta verificar permisos y relación con vendedor |
| Chat de ventas de la web | Modelo de conversaciones y mensajes de ventas identificado en XPortal | No conectado; debe preservar ID de conversación, mensaje y teléfono comprobado |
| Formularios, anuncios, email y llamadas | No se ha verificado un contrato de entrada completo | No conectados; no se presume cobertura por existir un prospecto |

Esta lista no es un inventario exhaustivo de todas las cuentas de Ventas. Cada adaptador necesita un origen verificable, lectura incremental con cursor y deduplicación, relación estable con prospecto, marcas de tiempo y reglas de no contactar. No unir conversaciones solo por nombre ni duplicar un mismo mensaje recibido a través de dos integraciones.
