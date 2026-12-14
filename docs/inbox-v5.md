# Bandeja y envío · 0.5.0

## Diseño implementado

Cabecera blanca compacta con XSoft; lista lateral sin título redundante; Sin responder/Historial dentro de un único rectángulo. Icono de filtros, búsqueda, resultados paginados y cantidad por página solo en Configuración. Una sola columna principal con contexto reciente, borrador editable, Enviar y paneles plegables.

Sin responder es un estado derivado del último mensaje, independiente del estado comercial y de la lectura. Los filtros de etiquetas permiten cualquiera/todas y se intersectan con fechas, búsqueda y estado. El historial reúne todas las conversaciones observadas y no se confunde con el registro de operaciones de envío.

Las etiquetas se leen de las tablas existentes bajo el ámbito de vendedor. Si faltan permisos de etiquetas, la app conserva el resto de la lectura. No se solicita ampliar permisos ni modificar el schema.

## Enviar

La acción visible crea la revisión exacta y verifica que coincida con el borrador mostrado antes del clic. La lectura tiene que ser reciente y provenir de la extensión vinculada con el adaptador de envío actualizado. Se conserva la cuenta Ventas, teléfono, versión, hash y texto de la revisión. No se activa ninguna respuesta automática por etiquetas.

La intención durable precede al comando. El host comprueba nuevamente la revisión, permisos, contacto y fecha de no contactar al reclamarlo. Un snapshot de otro destinatario no consume la aprobación. La reclamación mediante movimiento de archivo es irreversible: no hay reentrega.

La extensión usa el compositor visible vacío del chat verificado y no reemplaza borradores previos. Verifica identidad, mensajes y texto inmediatamente antes de pulsar el botón de envío una sola vez. Confirma únicamente al observar un ID saliente nuevo con el texto exacto y un indicador visible de envío. Si falta confirmación, conserva resultado incierto y exige conciliación.

Las pruebas usan DOM y destinatarios ficticios. No se hizo un envío a prospectos reales durante la implementación. La validación real de Enviar requiere que el usuario recargue la extensión y pulse el botón con un mensaje elegido por él.

## Límites

Los borradores y el contexto mostrado siguen siendo locales, sin IA generativa ni transcripción automática. Las indicaciones por contacto se conservan localmente como guía humana, también al regenerar. Campañas, persistencia de indicaciones en BD y la experiencia equivalente en el celular tienen trabajo pendiente. No se desplegó backend ni app móvil como parte de este cambio.

## Corrección de contexto · 0.5.1

El último mensaje aislado se reemplazó por un resumen local del caso. Se reconocen minimarkets, respuestas explícitas de rubro y derivaciones de llamadas. La coordinación con un tercero no completa el nombre del contacto ni confirma un cierre o llamada realizada. Si el caso avanzado no admite una respuesta local clara, el borrador queda vacío para revisión, conservando las ediciones humanas.

El resumen tiene origen, huella del historial y evento estable. Un refresco sin cambios de estado conserva el mismo evento y no agrega otra nota. Las correcciones manuales no se pisan con nuevas lecturas. Las escrituras en Notas e historial son transaccionales, verifican ID/teléfono/vendedor y conservan datos ajenos. La comparación de notas evita sobreescribir cambios concurrentes y se rechaza un resumen con fecha anterior a otro existente. La confirmación exige releer el bloque y el historial. No se probó una escritura de resumen en producción sin la sesión de vendedor disponible; las pruebas usan MariaDB descartable.
