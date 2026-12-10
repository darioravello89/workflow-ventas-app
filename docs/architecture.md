# Arquitectura y decisión de stack

Se eligió SwiftUI + AppKit, Swift Package Manager y Foundation/Security/UserNotifications, sin dependencias externas. La referencia está escrita en .NET/WPF y solo funciona en Windows; trasladar sus controles no aporta compatibilidad con macOS. El producto necesita integración con barra de menú, notificaciones, almacenamiento privado, Llavero y Chrome instalado: el stack nativo permite empaquetar una app pequeña y autónoma para esta Mac.

La inspección de la referencia (commit `dda8e98f8c9e571a8a80258ad898a7dc2ffe8315`, 10/12/2026) incluyó su README, `docs/rules.md`, `docs/migration.md`, `docs/mobile-status.md`, `WorkflowApprovalClient.cs` y los controles de la ventana de aprobaciones. No hay AGENTS.md ni licencia en ese checkout. Se conservan como criterios: revisión vigente, huella del alcance, comparación antes de aprobar, estado antiguo visible, intención durable y conciliación de resultado incierto. No se copia código fuente ni activos. No se trasladan las reglas del coordinador/Trello porque son ajenas a Ventas.

## Capas

- **WorkflowCore / Models**: identidad estable de origen con prefijo de canal, conversación versionada, borrador, revisión inmutable y operación.
- **DraftGenerator**: reglas locales, tono argentino y prioridad de rubro ante pedido de demo. Las indicaciones son guías humanas visibles. No ejecuta contenido externo ni llama modelos.
- **WorkflowEngine**: aislado al MainActor, todas las mutaciones serializadas; controla no contactar, espera acordada, vigencia, revisión, cuenta, teléfono, hash de adjuntos y exclusión de operaciones. La app solo expone el camino asistido. `VerifiedTransport` representa una futura integración automática y se prueba con dobles, sin adaptador productivo.
- **FileStorage**: bloqueo POSIX durante la vida del proceso; una instantánea atómica contiene intención, auditoría y estados. Los fallos no publican un nuevo estado en memoria. No sobrescribe datos corruptos. Los adjuntos se copian a almacenamiento privado por hash.
- **WorkflowVentas / SwiftUI**: bandeja, contexto comercial/conversación, edición y revisión explícita. Los cambios se guardan al editar. La aprobación conserva texto, destinatario, canal, cuenta, adjuntos, fuentes y versión. Se vuelve a comprobar el alcance contra el estado actual antes de aceptarla.
- **Adaptadores**: apertura de Chrome por perfil descubierto por nombre y argumentos separados; no usa shell, AppleScript, permisos de desarrollador de Chrome, cookies, extensión de Codex ni herramientas del entorno de desarrollo. XPortal abre solo la ruta verificada de prospectos, sin inventar deep links por ID.

## Estados y recuperación

`draft → awaitingManual → sent` en el cliente asistido; la revisión aprobada queda registrada en esa transición. `sent` exige confirmación explícita del operador y referencia. La confirmación no demuestra entrega ni lectura. La demo lleva una marca persistente en ficha y revisión y nunca abre una conversación real.

El contrato futuro permite `approved`, `sending`, `sent`, `delivered`, `read`, `failed`, `uncertain`. Entrega y lectura no se asignan sin evidencia del proveedor; no existen botones que las inventen. En el camino automático, la intención se guarda antes del efecto y la clave es el UUID durable de la operación. Una excepción de transporte produce resultado incierto. Un reinicio durante envío recupera incierto. Reintentos y doble clic no repiten operaciones existentes. No se presume un resultado por abrir Chrome o copiar texto.

Toda edición cambia revisión y huella e invalida la revisión abierta. Un mensaje entrante cargado cambia la versión y desactualiza los borradores; la app no puede detectar por sí sola entradas del canal desconectado y lo avisa. Cambiar teléfono/canal invalida identidad y propuesta. Un no contactar se valida también al copiar contenido aprobado. Una operación incierta bloquea generar más envíos hasta conciliación manual; ausencia de envío comprobada descarta la aprobación sin autorizar otro efecto.

No se avanza el estado comercial, no se completa una demo y no se cambia fecha de seguimiento al enviar. El pendiente de registro externo se conserva aparte: confirmarlo nunca ejecuta el transporte.

## Límites

La instantánea local no es una base multiusuario ni sincroniza dispositivos. La app no impide que una persona envíe dos veces desde Chrome por fuera de ella. El control de cuenta/destinatario de este modo es una declaración del operador, claramente indicada, no una comprobación remota. Un transporte automático real necesitará identidad de sesión, idempotencia y conciliación ofrecidas por el canal, además de comprobación de contexto fresco justo antes del efecto. Las notificaciones locales no equivalen a una ejecución programada y no actualizan el CRM.

## Inicio con macOS e identidad (0.2)

El instalador configura un LaunchAgent del usuario con RunAtLoad y KeepAlive/SuccessfulExit=false. Arranca la app instalada al iniciar sesión, recupera salidas por fallo y conserva el cierre explícito con Salir. No ejecuta procesos como root ni utiliza el chat de Codex. Cerrar la ventana mantiene la barra superior disponible. El control de Configuración escribe o retira el registro para el próximo inicio de sesión; no fuerza un cierre de sesión actual.

El icono `.icns`, la cabecera y el menú usan el isotipo oficial descargado de XSoft, incluido localmente en la app. No hay descarga de logos al abrirla. El script de empaquetado genera los tamaños de icono con AppKit e iconutil.
