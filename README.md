# Workflow Ventas para macOS · 0.5.3

App nativa de XSoft para leer conversaciones de Ventas, editar propuestas y enviar el texto visible desde la Mac. La bandeja sigue el diseño elegido: cabecera compacta, lista lateral y una sola columna de respuesta, con detalles plegables.

## Instalar en esta Mac

Requiere macOS 14+, herramientas de Xcode y Swift 5.9+.

```sh
./scripts/install.sh
```

El instalador compila, firma localmente e instala en `~/Applications/Workflow Ventas.app`. Conserva una copia fechada de la app anterior. Los datos se mantienen fuera del bundle y de Git. El inicio automático se aplica al iniciar sesión en macOS; cerrar la ventana mantiene la app activa, y Salir respeta el cierre.

## Bandeja y filtros

- **Sin responder / Historial** es un único control rectangular. Sin responder muestra conversaciones cuyo último mensaje observado es entrante. Historial permite consultar todas las conversaciones observadas. Las fichas de BD sin mensajes no se presentan como conversaciones.
- El estado de respuesta se calcula desde los mensajes y permanece independiente de Consulta, Interesado y las demás etiquetas comerciales. Leer, refrescar, editar o aprobar no marca un chat como respondido; hace falta un mensaje saliente observado o un envío confirmado.
- El icono de filtros permite combinar una o varias etiquetas (cualquiera o todas), estados comerciales, estado de respuesta y fechas del último mensaje. Las fechas incluyen todo el día de Córdoba.
- La búsqueda y todos los filtros se aplican antes de ordenar y paginar. El orden usa la fecha del último mensaje y un ID estable como desempate.
- La bandeja tiene anterior/siguiente y el rango de resultados. La cantidad por página se configura únicamente en **Configuración → Conversaciones por página** (10, 20, 50 o 100) y se conserva al reiniciar.
- **Registro de envíos** es una vista separada del historial de conversaciones y conserva las operaciones y su conciliación.

Los contadores describen las conversaciones ya detectadas en esta Mac, no todo WhatsApp ni toda la BD. El importador de BD sigue limitado a las últimas 100 fichas propias por sincronización.

## Conexión directa sin SSH · 0.5.3

Se retiraron el ejecutor y el selector del túnel. Las credenciales antiguas con túnel no se restauran como una conexión válida. El cliente solo conecta con TLS y validación del certificado; no hay modo sin SSL ni fallback SSH.

La comprobación de 77.37.41.201:3306 del 14/12/2026 mostró que MariaDB aún no anuncia TLS. El servidor necesita configurarlo antes de que esta conexión directa pueda funcionar. El archivo [enable-direct-sales-user.sql](scripts/sql/enable-direct-sales-user.sql) permite renombrar vendedor@localhost a vendedor@%, conservando contraseña y permisos y exigiendo SSL; debe ejecutarlo un administrador en la BD después de habilitar TLS, comprobando que no exista ya otra cuenta vendedor@%.

La clave dedicada y configuración local de meli se retiraron y se cerró el túnel. Los directorios de otros usuarios requieren permisos de administrador. El script [remove-production-ssh.py](scripts/security/remove-production-ssh.py) audita sin modificar por defecto; para aplicar a todas las cuentas, un administrador debe ejecutarlo con --all-users --apply. No borra identidades compartidas con otros destinos: esos accesos deben revocarse en el servidor. Ver [alcance y pendientes](docs/direct-database-no-ssh.md).

## Paneles plegables · 0.5.2

La fila completa del encabezado, incluido su espacio vacío, es un único botón para desplegar y replegar. Se aplica a los paneles principales, los anidados y Configuración; los controles dentro del contenido no activan el plegado.

## Resumen del estado · 0.5.1

La pantalla muestra un resumen local del estado del caso a partir del historial observado, en lugar de una frase suelta del último mensaje. Reconoce rubros explícitos como «mini Market» y respuestas breves a una pregunta sobre el negocio. Una derivación a otra persona se presenta como coordinación pendiente, sin asignar al contacto el nombre de esa tercera persona ni dar por realizada una llamada.

El borrador prioriza la última gestión sobre la recolección de datos mínimos. En una conversación avanzada ambigua, pide revisar el contexto en vez de proponer un saludo genérico. Los borradores automáticos antiguos se actualizan; los textos editados por el usuario se conservan.

El resumen se actualiza automáticamente con reglas locales y puede corregirse. Una edición manual se conserva frente a mensajes nuevos y se señala cuando requiere revisión. La acción de actualizar usa reglas locales; el icono de IA indica que su configuración sigue pendiente. No se interpreta el contenido de audios ni se invoca un proveedor de IA.

Con ficha vinculada y BD conectada, el resumen se agrega a **Notas** e historial bajo vendedor, preservando notas previas, etiquetas, etapa numérica y fechas de seguimiento. Usa un evento de un solo uso, comparación de notas para detectar cambios concurrentes y lectura posterior. La UI distingue entre guardado local, pendiente y verificado en notas de XPortal. Sin ficha o conexión, se conserva localmente.

La cabecera y lista muestran el nombre conocido; si falta, el nombre del negocio o rubro. El teléfono se usa cuando ninguno está disponible. El ID numérico real del prospecto se muestra en la cabecera si está vinculado, sin confundirlo con el identificador interno del lector.

## Responder

1. Elegir una conversación. El área principal muestra el estado resumido del caso, el borrador editable y Enviar.
2. Revisar y editar el texto. Si llegó contexto nuevo, conservar el texto con contexto actualizado o preparar otra sugerencia antes de enviar.
3. Pulsar **Enviar** autoriza únicamente ese texto, cuenta, teléfono y revisión. La app pide una lectura reciente al perfil Ventas, verifica el destinatario, guarda la intención y entrega una orden de un solo uso a la extensión.
4. La extensión conserva cualquier borrador existente de WhatsApp y bloquea el intento si cambió el chat o la revisión. Solo confirma Enviado después de observar un mensaje saliente nuevo con el texto exacto y una confirmación visible de WhatsApp. Esto no afirma entrega ni lectura del destinatario.
5. Un resultado incierto queda pendiente de conciliación y no se reintenta automáticamente. No se envían demostraciones ni adjuntos con este adaptador. Texto de hasta 4000 caracteres.

Al actualizar, recargar la extensión local de Workflow Ventas en Chrome **Ventas** y actualizar la pestaña de WhatsApp. Una extensión anterior puede seguir leyendo, pero no puede reclamar órdenes de envío nuevas. No se envían mensajes en las pruebas de desarrollo: se usan transportes y DOM ficticios.

El envío manual alternativo y la conciliación de operaciones anteriores se mantienen en Registro de envíos. Ningún seguimiento o cambio de etiqueta inicia un envío por sí mismo.

## Datos y seguimiento

La conversación completa, la ficha y el seguimiento permanecen plegados. Las indicaciones se guardan por contacto en esta Mac, sobreviven a la regeneración y se muestran como guía para editar; todavía no se interpretan mediante IA ni se sincronizan a XPortal.

La conexión de BD es directa, con vendedor y TLS verificado, con contraseña ingresada en la app y almacenamiento en el Llavero cuando está disponible. El soporte de túnel SSH se retiró en 0.5.3. La app enlaza por teléfono inequívoco, releva mínimos explícitos, clasifica casos con evidencia y guarda la etiqueta comercial y su historial mediante un evento idempotente con lectura posterior. También lee las demás etiquetas autorizadas para filtrarlas. No reemplaza los IDs numéricos de etapa ni elimina etiquetas ajenas.

Ver [conexión de BD](docs/database-v4.md), [lector automático](docs/pending-reader.md) y [bandeja y envío](docs/inbox-v5.md).

## Alcance pendiente

- Los borradores usan reglas locales. La IA generativa, el resumen interpretativo y la transcripción automática de audios todavía no están integrados. El resumen local no se presenta como un análisis de IA.
- Campañas y sincronización de indicaciones con la BD todavía no están implementadas.
- La aprobación y experiencia móvil en XSoft/XPortal dependen del [PR backend 750](https://github.com/darioravello89/xgestionbackend/pull/750), aún pendiente de integración/despliegue y validación. Esta versión no habilita envíos automáticos por decisiones móviles.
- No se configuró un proveedor externo de IA ni se transmiten conversaciones a ese proveedor.

## Datos y recuperación

Datos privados en `~/Library/Application Support/Workflow Ventas/`, con directorio 0700, archivos 0600, escritura atómica y bloqueo de una sola instancia. No hay contraseñas ni conversaciones reales en este repositorio. La cuenta de macOS y FileVault protegen los datos locales; no se añade cifrado propio del historial. Respaldar con la app cerrada.

La extensión solo usa `nativeMessaging`, `storage` y acceso a `web.whatsapp.com`. No lee cookies, contraseñas ni APIs internas de WhatsApp. La orden de envío requiere emparejamiento, revisión vigente e intención persistida. Una orden reclamada nunca se vuelve a entregar. Un reinicio durante un envío lo recupera como incierto.

## Desarrollo y pruebas

```sh
swift test
python3 scripts/test-direct-database.py
node --test scripts/test-browser-adapter.cjs scripts/test-pending-reader.cjs scripts/test-chat-search.cjs scripts/test-approved-sender.cjs
./scripts/build-app.sh
```

La prueba de BD usa una instancia MariaDB descartable con datos ficticios; no toma credenciales de producción. Las pruebas de envío simulan DOM, cola, identidad, cambios de conversación, resultados inciertos y ausencia de reintentos.

## Referencia y licencia

Se inspeccionó `darioravello89/workflow-app` en `dda8e98f8c9e571a8a80258ad898a7dc2ffe8315`: README, documentación de reglas/migración, cliente de aprobaciones y separación Core/Desktop. No se encontró un archivo de licencia. Esta app es una implementación independiente: no copia código, iconos ni componentes de esa referencia. Reutiliza conceptos de revisión/hash, evidencias y conciliación. Los endpoints CTO y permisos de `workflow.review` no se utilizan para Ventas. La licencia de distribución del código nuevo queda a definir por su titular.
