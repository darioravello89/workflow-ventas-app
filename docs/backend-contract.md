# Contrato de integración futuro (NO implementado)

Esta fue la propuesta inicial de capacidades. El puente aditivo de lectura/aprobación se implementó posteriormente en el PR de backend 750 y su estado vigente está en [Conexión 0.3](connection-v3.md). Las capacidades de envío verificado y registro automático de este documento siguen siendo futuras. No modifica XPortal ni su base de datos por sí mismo.

Antes de definir rutas debe verificarse el backend con el equipo autorizado y la cuenta vendedor. No reutilizar el Área CTO por similitud de nombres.

## Capacidades requeridas

1. Autenticación de vendedor con permisos mínimos, identidad de cuenta y empresa, expiración y cierre; credenciales en Llavero, sin copiar la sesión de Chrome. Origen HTTPS fijo, sin redirección de tokens.
2. Lectura de prospectos por ID estable, teléfono verificado, asignación, catálogo de estados editables, actividades, próxima tarea y no contactar. El mapeo se basa en recursos reales, nunca tablas supuestas.
3. Lectura incremental de conversación con IDs de mensajes, revisión/cursor y fecha de sincronización; canal y cuenta de origen explícitos. Los audios precisan acceso autorizado y política explícita de transcripción.
4. Preflight de envío: ID de prospecto, cuenta, teléfono y cursor de conversación esperados. Rechazar destinatario distinto, cuenta distinta, permiso insuficiente, no contactar o cursor desactualizado.
5. Intención con clave de idempotencia persistente, revisión y hash del texto/enlaces/adjuntos, aceptada una sola vez. Una clave reutilizada con contenido diferente debe dar conflicto. El efecto solo se ejecuta tras esa comprobación. Una aprobación no permite futuras intenciones.
6. Consulta de resultado por clave, ID del proveedor y estados diferenciados. Ante timeout, consultar; sin prueba de ausencia no repetir. Entregado/leído solo con comprobante del canal. No failover entre canales.
7. Registro de actividad por clave única de operación, comentario breve y estado comercial esperado sin avanzar por defecto; siguiente tarea con fecha Córdoba y control de versión. Escrituras separadas deben tener recibos consultables y lectura posterior para reintentar solo la parte faltante.

## Condición de activación

Documentar rutas, cuerpos, permisos, redacciones y errores comprobados; implementar el adaptador `VerifiedTransport` y comprobar autorización, identidad, conflicto, doble clic, reinicio, timeout, resultado incierto y fallo parcial en un entorno de prueba autorizado. No activar envíos a prospectos reales por haber pasado pruebas con un doble. Mientras no exista este contrato verificado, el modo asistido permanece como única vía en la interfaz.
