> Actualización 0.5.3: el soporte SSH descrito históricamente abajo fue retirado de la app. La conexión actual es directa con TLS verificado. No recrear claves ni túneles de estas instrucciones anteriores. Ver [conexión sin SSH](direct-database-no-ssh.md).

# Conexión directa y estados comerciales · 0.4.1

## Configuración en esta Mac

Conectar canales → Base de datos · vendedor. Servidor y puerto se completan en la app. Usuario fijo `vendedor`, base fija `xsoft`. La contraseña se introduce en un campo seguro. Tras verificar la conexión se intenta guardar en el Llavero sin abrir diálogos de autenticación. Si está bloqueado o niega acceso, la conexión funciona solo en memoria y habrá que ingresar la contraseña al volver a abrir la app. No se cambia ni se restablece el Llavero. El login del portal sigue siendo independiente: sus tokens no permiten recuperar su contraseña.

La cuenta de MySQL/MariaDB debe admitir el origen de esta Mac o de su túnel. El script [create-sales-user.sql](../scripts/sql/create-sales-user.sql) es una plantilla para un usuario nuevo con permisos por columna; no se ejecuta desde la app ni debe reejecutarse sobre un usuario existente. El host autorizado para el backend puede ser diferente del origen de la Mac. No se abre el firewall ni se cambian cuentas automáticamente.

Se usa el cliente MariaDB ya instalado en `/opt/homebrew/bin` o `/usr/local/bin`, con TLS y verificación del servidor. La CA puede seleccionarse desde la app. Sin TLS, con otro usuario o con tablas sin InnoDB, la prueba se rechaza. Los parámetros y el uso de un archivo privado de opciones siguen la [documentación de MariaDB](https://mariadb.com/docs/server/clients-and-utilities/mariadb-client/mariadb-command-line-client).

El proceso recibe SQL por un archivo temporal dentro de una carpeta 700, con archivos 600. El archivo de contraseña no se pasa como texto en argumentos, entorno, logs o Git; se elimina al terminar. Cada proceso tiene tiempo de conexión de 8 segundos y límite local de 20 segundos. Los errores visibles son genéricos y no incluyen SQL, credenciales ni respuestas completas del servidor.

## Alcance real

- Consulta hasta 100 fichas recientes asignadas al ID 405, confirmado como `vendedor` el 14/12/2026. Con 100 resultados se indica lectura parcial. El filtro por vendedor se aplica en el cliente SQL; los GRANT de columnas no aíslan filas en el servidor.
- El ingreso desde WhatsApp Web conserva su extensión y su límite a la conversación individual abierta. La cuenta SQL de prospectos no recibe acceso a conversaciones internas de XPortal o chat web.
- Las fichas traídas de la BD no se consideran teléfonos verificados, no reemplazan mensajes ni generan una respuesta sugerida sin historial. No se fusionan automáticamente por nombre o por coincidencias de una página parcial.
- Para registrar el contacto de WhatsApp: Ficha y contexto comercial → Registrar prospecto en la BD. Se completa nombre y se selecciona un rubro real. El teléfono debe estar verificado. Datos incompletos no generan un alta.
- El alta consulta coincidencias normalizando solo separadores del teléfono. No cambia prefijos. Una única ficha activa propia se reutiliza conservando sus datos; contactos ambiguos, inactivos o de otro vendedor se detienen. Las altas nuevas quedan asignadas a vendedor.
- Un bloqueo con nombre por teléfono serializa registros concurrentes de este conector. No impone unicidad a otros programas que no usen el mismo bloqueo. La lectura posterior detecta coincidencias múltiples y deja el caso pendiente; no modifica índices ni elimina registros.

## Estados de Ventas

No respondió, Consulta, Interesado, Muy caro, Pendiente, Cliente, En espera, Dudoso, Bloqueado y Obsoleto. Se eligen desde Ficha y contexto comercial → Clasificar, con motivo y evidencia. Hay badges y filtros en Ver → Estados de Ventas. Por responder se calcula por el último mensaje entrante observado; no equivale a No respondió ni garantiza cobertura de todos los chats.

La clasificación es manual en esta versión. El badge usa texto blanco de 16 puntos en un fondo de color distinto por estado. Los saludos usan un nombre válido cuando existe; con un teléfono o nombre ausente se usa Hola!. Los borradores editables anteriores se corrigen y los snapshots aprobados con saludo telefónico quedan bloqueados sin reescribir su historial. No se infieren bloqueo, compra, rechazo o interés por silencios, tildes o frases aisladas. Un solo tilde significa entrega sin confirmar y no prueba bloqueo.

Bloqueado y Obsoleto activan no contactar, cancelan el seguimiento local y desactualizan los borradores. Una sincronización posterior no los reactiva. Para reactivar se requiere corregir la clasificación y levantar No contactar explícitamente. En espera exige programar primero una fecha futura respetando la espera acordada.

Al tener una ficha vinculada y conexión configurada, la clasificación se registra automáticamente como etiqueta del prospecto, en el historial existente y en notas de XPortal. Se reemplaza únicamente la relación con el estado anterior de este workflow; las demás etiquetas permanecen. Las definiciones se crean en la empresa 1, ámbito vendedor 405. Bloqueado y Obsoleto también limpian el próximo seguimiento en esa ficha. Un UUID durable identifica la actividad; las repeticiones se concilian antes de agregar otra. Solo se muestra confirmación tras leer el resultado persistido. Se conserva la etapa numérica actual de XPortal; estos nombres no se hacen pasar por IDs existentes ni crean catálogos nuevos. Las etiquetas requieren los permisos adicionales de [enable-sales-tags.sql](../scripts/sql/enable-sales-tags.sql), ejecutados por root para el mismo host del usuario ya creado, sin cambiar su contraseña. La conexión de fichas puede funcionar sin esos permisos y muestra las etiquetas como pendientes. DELETE está limitado a la tabla de relaciones de etiquetas: no se permite borrar prospectos, historial ni definiciones de etiquetas. La supresión de contacto se aplica en Workflow Ventas y queda documentada en XPortal; otras herramientas deben respetar esa evidencia.

## Pendiente

El formulario público de alta autogestionada, la detección exhaustiva de pendientes, la clasificación semántica automática y la lectura de todos los canales no se activan al conectar esta BD. El puente de aprobaciones móviles sigue requiriendo desplegar el backend. No se habilitó envío automático ni se registraron prospectos de prueba en producción.

## Validación

`scripts/test-direct-database.py` genera certificados y una instancia MariaDB exclusivamente en loopback, con datadir descartable y puerto alto. Verifica identidad del datadir antes de cualquier escritura. Crea tablas mínimas y aplica la misma plantilla de permisos con una contraseña ficticia. Ejecuta la suite Swift completa y elimina la instancia al terminar.

Incluye pruebas reales de TLS, permisos por columna, altas repetidas/concurrentes, rechazo de coincidencias ambiguas y ajenas, identidad cambiada, registro idempotente del estado, cancelación de fecha y denegación de claves fiscales y DELETE. Los tests unitarios cubren recuperación de estados, no contactar, fechas acordadas, persistencia fallida y compatibilidad con datos anteriores.
