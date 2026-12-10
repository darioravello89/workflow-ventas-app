# Integraciones: evidencia y límites

Inspección de solo lectura del 10/12/2026, hora de Córdoba. No se enviaron mensajes ni se escribieron datos de prueba en producción.

## WhatsApp Web

El inventario de Chrome mostró un perfil cuyo nombre visible es **Ventas**, con `https://web.whatsapp.com/` autenticado en WhatsApp Business. La interfaz mostró búsqueda de chats, información de contacto, historial, compositor, adjuntos e indicadores de lectura. Esto prueba el funcionamiento de la interfaz en el entorno de inspección; no demuestra una API disponible para una aplicación instalada ni identifica automáticamente el número de la cuenta.

El mecanismo entregado funciona fuera de Codex: descubre el directorio de perfil desde `profile.info_cache` del archivo `Local State` de Chrome y lanza su ejecutable oficial con `--profile-directory=<perfil>` y un URL HTTPS. Solo utiliza el nombre del perfil; nunca extrae cookies ni credenciales. No se fijan IDs de navegador, pestaña o directorio. Un perfil ambiguo o inexistente bloquea la apertura; nunca cae en Tomas dario/Cobros, Trabajo ni Xsoft.

La apertura del chat utiliza `https://web.whatsapp.com/send?phone=<numero-verificado>`. El texto se copia por separado tras la aprobación, para evitar incluirlo en el URL. No se probaron envíos reales ni deep links con prospectos reales. Si WhatsApp modifica este comportamiento, el operador debe detener el envío y verificar destinatario; abrir un URL no acredita sesión, identidad ni entrega.

Referencia pública del comportamiento click-to-chat: [Centro de ayuda WhatsApp](https://faq.whatsapp.com/5913398998672934). No se ha habilitado Cloud API ni una librería de automatización de WhatsApp Web.

Capacidades: lectura manual, preparación local, envío manual y resultado confirmado por el operador. Sin escucha de mensajes nuevos, verificación automática de sesión o comprobantes remotos.

## XPortal

En el perfil Ventas, la pestaña disponible estaba en `https://xsoft-sistemas.com/login?returnUrl=%2Fcomerciales%2Finicio`. Se comprobó el formulario de ingreso. No se pudo verificar una sesión autenticada **vendedor**, sus permisos actuales ni el WhatsApp interno. No se usó otra cuenta guardada para suplirla.

Como evidencia histórica, las guías comerciales locales documentan una inspección de vendedor del 17/11/2026: ficha por ID_Prospecto, teléfono, notas, estado y próximo seguimiento, y un formulario separado para registrar la gestión. Registraban las opciones editables Prospecto Nuevo, Llamada realizada, Demo programada, Demo realizada, Cierre programado, Propuesta rechazada y Sin Respuesta. Son nombres de interfaz históricos, no nombres de columnas SQL ni un catálogo revalidado hoy. La app no implementa escritura de estados con estos valores y mantiene el estado comercial sin revalidar en fichas reales.

Se abre únicamente `https://xsoft-sistemas.com/comerciales/prospectos`; el operador busca y verifica el ID estable y la cuenta vendedor. No se inventa un URL de conversación interno ni un endpoint de ventas. La app deja el registro pendiente hasta la confirmación manual de una actividad persistida; no afirma que un resumen local se guardó en XPortal.

Los endpoints `api/mobile/v1/workflow/questions`, autenticación/bootstrap y `workflow.review` del proyecto de referencia corresponden al Área CTO. No se invocan ni se interpretan como permisos para Ventas.

Para habilitar integración directa faltan: sesión vendedor accesible, inspección autorizada del WhatsApp interno, recursos y permisos reales, identificadores estables, lectura fresca y protocolo de envío/resultados/idempotencia. La propuesta de contrato en `backend-contract.md` es trabajo futuro separado del cliente.

## Material comercial

Se leyó la página pública oficial [XGastronomía para heladerías](https://xsoft-sistemas.com/productos/xgastronomia/heladerias) el 10/12/2026. El ejemplo solo menciona mostrador, stock y caja presentes en esa fuente; no incluye tarifas ni garantías de inclusión. El detalle de validación de pagos depende de configuración e integración, según la propia página.

No se importaron automáticamente PDFs, videos privados ni conversaciones del usuario al repositorio público. Se pueden adjuntar documentos privados y agregar enlaces verificados con su fecha desde la app. El operador es responsable de elegir el recurso autorizado y vigente del rubro y mantener precios y condiciones en el PDF correspondiente. Falta integrar un catálogo autorizado de tutoriales, demos y PDFs y una transcripción automática con marcación de incertidumbre.
