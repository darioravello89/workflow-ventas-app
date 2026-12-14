# Workflow Ventas para macOS

La version 0.4.5 incorpora [lectura automatica de conversaciones pendientes](docs/pending-reader.md), clasificacion y altas con datos minimos explicitos. Los envios requieren aprobacion.

Aplicación nativa de XSoft para revisar conversaciones, editar propuestas, aprobar una revisión exacta y registrar su resultado. **Versión 0.4.5: recorrido automático de WhatsApp Ventas, conexión de prospectos con vendedor, altas con datos explícitos y estados comerciales. La contraseña de BD debe configurarse en la app; la aprobación móvil sigue pendiente del backend. El envío continúa asistido.** Las fichas de demostración se muestran solo al habilitarlas en Configuración. No usa la sesión de ChatGPT/Codex como backend.

## Instalar en esta Mac

Requiere macOS 14 o posterior y las herramientas de desarrollo de Xcode (Swift 5.9+). Compilada y probada en Apple Silicon con macOS 26.5.2 / Swift 6.3.3.

```sh
./scripts/install.sh
```

Construye, firma localmente, copia a `~/Applications/Workflow Ventas.app` y abre la app. Una instalación anterior se mueve a una copia con fecha. Para abrir después, usá Finder → tu carpeta de usuario → Aplicaciones → Workflow Ventas. El menú de la barra superior muestra el isotipo oficial de XSoft y permite reabrir la ventana o salir. El instalador activa el inicio automático al iniciar sesión en macOS; cerrar la ventana mantiene la app abierta. Si falla, macOS la vuelve a abrir. Salir respeta el cierre hasta volver a abrirla o iniciar sesión. Se puede desactivar el próximo inicio automático en Configuración.

Para generar solamente el bundle:

```sh
./scripts/build-app.sh
open 'dist/Workflow Ventas.app'
```

El bundle contiene el ejecutable y no requiere Codex abierto. La firma es ad hoc para esta Mac; distribuir a otras Macs requiere Developer ID, hardened runtime y notarización con una cuenta Apple autorizada. No se desactivan protecciones de macOS. `dist/` y `.build/` no se versionan.

## Conectar los canales y aprobar desde el celular

Para conectar directamente los prospectos: **Conectar canales → Base de datos · vendedor → Conectar con la BD**. Los permisos, alcance de lectura y estados están en [conexión directa 0.4](docs/database-v4.md). La contraseña se completa únicamente en la app; si el Llavero está bloqueado, se usa solo durante esa sesión. La clasificación queda en esta Mac y se registra como tag e historial de XPortal al vincular una ficha, confirmar la conexión y habilitar los permisos de etiquetas. Los estados nuevos no reemplazan los IDs de etapa actuales.

La interfaz sigue el prototipo solicitado: cabecera azul, estado de la última lectura, bandeja lateral y panel de detalle claro. Usá **Conectar canales** para iniciar una sesión propia de XPortal y configurar el vínculo de Chrome. La app actualiza las fuentes y decisiones cada 30 segundos. No hace falta copiar conversaciones cuando el adaptador está activo.

**Todavía no está activado de punta a punta en producción:** el puente se entregó en el [PR de backend 750](https://github.com/darioravello89/xgestionbackend/pull/750), en borrador y sin desplegar. WhatsApp Web requiere instalar y emparejar la extensión; el lector recorre la bandeja activa por lotes. Ver [alcance actual](docs/pending-reader.md) y [estado, límites y activación](docs/connection-v3.md).

**Pedir aprobación en el celular** publica la revisión exacta y recupera Aprobar/Pedir cambios desde la bandeja existente de XPortal Mobile. No concede permisos CTO a vendedor. Aprobar prepara un envío asistido; no envía por sí solo. Los adjuntos se bloquean para revisión móvil mientras falte el visor seguro.

## Primer recorrido

1. En Configuración, activá **Mostrar ficha de demostración** y elegí **Lucía · ejemplo**. Leé la conversación y la necesidad en el panel central.
2. Editá el borrador del panel derecho; revisá su fuente y los adjuntos si agregaste alguno.
3. Elegí **Revisar simulación**, comprobá el contenido completo y aprobá esa revisión.
4. Escribí una nota del ensayo, confirmá el resultado ficticio y registrá el envío simulado. Simulá después el registro externo. Todo queda identificado como simulación en Historial.
5. Cerrá con Salir y reabrí: se conservan fichas, borradores, revisiones y resultados.

Para un contacto real, usá **Nuevo prospecto** con ID estable del origen, teléfono internacional ya verificado (solo dígitos, sin adivinar prefijos), canal, necesidad e historial relevante. La lectura y clasificación son automáticas. El alta en la BD requiere nombre y rubro explícitos, teléfono verificado y ausencia de conflictos. La carga manual es opcional. En **Editar contexto** podés guardar producto, necesidad, objeciones, compromisos y una fecha acordada antes de la cual no se debe contactar; esto exige regenerar y revisar la propuesta. Una ficha ya importada se vuelve a abrir por su ID; no se fusionan contactos por nombre.

En WhatsApp, **Abrir original** usa exclusivamente el perfil de Chrome cuyo nombre visible es `Ventas`. Se lee solo el mapa de nombres de perfiles de Chrome, nunca cookies, contraseñas ni la sesión del navegador. Si falta el perfil o es ambiguo, se bloquea. La cuenta de WhatsApp debe verificarse visualmente: el nombre del perfil no demuestra qué número está conectado.

En la revisión real, abrí el canal original, comprobá el último historial y repetí la cuenta y el teléfono. **Confirmar y preparar envío manual** guarda una sola revisión aprobada. Después copiá el texto, pegalo y agregá los archivos en el canal. El envío lo hacés vos. **Confirmar que lo envié manualmente** exige una referencia y tu confirmación de que el envío coincide exactamente. No se marca entrega o lectura. Si cambiaste el mensaje fuera de la app, no confirmes que se envió esta revisión exacta.

Si no podés determinar el resultado, marcá **No puedo confirmar el resultado**. No hay reintento automático. Conciliá en el canal: confirmá el envío existente o, solo si comprobaste su ausencia, registrá evidencia con **Conciliar: verifiqué que NO hubo envío**. Esto descarta la aprobación y exige una propuesta nueva.

## Pantalla simple y lectura cómoda

La pantalla principal muestra solo la necesidad, el último mensaje, el próximo paso y la respuesta sugerida. La letra principal es de 17 puntos. La conversación completa, ficha, material, objetivo y opciones se abren en acordeones cerrados por defecto. Historial y Configuración también ocultan los detalles secundarios.

**Cambiar enfoque** permite indicar la orientación y editar el texto; conserva una solicitud local y exige revisar y aprobar la nueva versión. **Pedir una skill** registra lo que necesitás en esta Mac, sin instalar ni ejecutar habilidades. Las solicitudes se consultan en Historial.

Se revisó la bandeja existente de XPortal Mobile para iPhone y Android. Ya admite Aprobar/Pedir cambios con revisión vigente; está restringida al área CTO y falta el puente autorizado para Ventas. El acordeón de aprobación remota informa esta limitación: no afirma que se publicó una solicitud en el teléfono. Ver [revisión de aprobación remota e inputs](docs/remote-approval-review.md).

## Qué funciona y qué falta

| Función | Estado real |
| --- | --- |
| Ventana de tres paneles, búsqueda y vistas | Implementada |
| Fichas e historial de conversaciones | WhatsApp Web verificado en esta Mac; fichas propias de BD disponibles al configurar vendedor |
| Generación de propuestas | Reglas locales y edición; no IA generativa |
| Indicaciones al regenerar | Guía visible para edición humana; no promesa de interpretación por IA |
| Revisión de texto, enlaces y adjuntos | Implementada; archivos privados con SHA-256 |
| WhatsApp Web | Extensión vinculada y primera conversación real verificada. Solo chat individual abierto; envío manual |
| XPortal interno y bot web de Ventas | Adaptador de lectura preparado en PR 750; aún no desplegado. Envío asistido |
| Sincronización / decisiones móviles | Cliente implementado; PR backend 750 pendiente de validación completa y despliegue |
| Registro de gestiones en XPortal | Clasificaciones: historial y notas por BD tras vincular la ficha. Registro del envío: conciliación manual |
| Estado comercial | Diez clasificaciones con badges y filtros; motivos manuales. Etapa numérica de XPortal preservada |
| Seguimientos | Programación local en hora de Córdoba. Bloqueado/Obsoleto cancelan el local y limpian la fecha en BD al confirmar la clasificación |
| Icono XSoft e inicio con la Mac | Implementados; inicio al iniciar sesión, recupera fallos y respeta Salir |
| Notificaciones y barra de menú | Implementadas; permiso configurable, sin datos personales en el aviso |
| Audios | Pegar transcripción y marcar dudas; transcripción automática pendiente |
| Catálogo comercial | Fuente oficial de heladerías comprobada; agregar recursos verificados manualmente |
| IA externa | No configurada ni requerida; no se transmiten conversaciones a un proveedor |

Los seguimientos futuros pueden producir notificaciones locales si lo habilitás en Integraciones. No producen envíos. Los vencidos aparecen en la bandeja de Seguimientos. No contactar bloquea propuestas enviables y cancela la tarea comercial local. La misma conversación reprocesada no mueve fechas.

## Datos, seguridad y recuperación

Datos privados en `~/Library/Application Support/Workflow Ventas/`: `workspace.json`, archivos adjuntos y bloqueo de instancia. Permisos de carpeta 0700 y archivos 0600, escritura atómica y lectura posterior. Se rechaza una segunda instancia que use la misma carpeta. Si el archivo está corrupto, la app informa el error y no lo sustituye por una demo. Respaldá esta carpeta con la app cerrada. No hay cifrado adicional del historial: depende de la cuenta de macOS y FileVault.

El registro de auditoría conserva identidad interna, revisión y resultado; la revisión aprobada conserva texto, cuenta, destinatario y hashes. No se emiten conversaciones ni credenciales por consola. El repositorio público contiene únicamente código, documentación y datos ficticios. La conexión de XPortal usa una sesión propia y guarda sus tokens en el Llavero; la contraseña no se persiste. Chrome conserva su autenticación, sin extracción de cookies. No hay proveedor de IA externo habilitado.

La cola conserva intención antes de un posible efecto. Un reinicio durante `sending` o `approved` recupera `uncertain`; jamás reenvía. La aprobación manual pendiente sigue pendiente tras reiniciar. No hay cambio automático de canal. Si falla el registro después de un envío confirmado, se retoma solo el registro.

## Desarrollo y pruebas

```sh
swift test
swift build -c release
```

- `Sources/WorkflowCore`: modelos, reglas comerciales, generación local, revisiones, cola, auditoría y persistencia.
- `Sources/WorkflowVentas`: SwiftUI/AppKit, barra de menú, notificaciones y adaptadores asistidos.
- `Tests/WorkflowCoreTests`: escenarios de aprobación, identidad, concurrencia, reinicios, fallos, adjuntos y persistencia; transportes ficticios, sin enviar a contactos reales.
- [Arquitectura y referencia](docs/architecture.md)
- [Integraciones verificadas y límites](docs/integrations.md)
- [Contrato inicial y ampliaciones futuras](docs/backend-contract.md)
- [Validación](docs/validation.md)

## Referencia y licencia

Se inspeccionó `darioravello89/workflow-app` en `dda8e98f8c9e571a8a80258ad898a7dc2ffe8315`: README, documentación de reglas/migración, cliente de aprobaciones y separación Core/Desktop. No se encontró un archivo de licencia. Esta app es una implementación independiente: no copia código, iconos ni componentes de esa referencia. Reutiliza conceptos de revisión/hash, evidencias y conciliación. Los endpoints CTO y permisos de `workflow.review` no se utilizan para Ventas. La licencia de distribución del código nuevo queda a definir por su titular.
