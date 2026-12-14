# Validación del 10/12/2026

Entorno: MacBook Apple Silicon (arm64), macOS 26.5.2, Xcode / Swift 6.3.3. Hora America/Argentina/Cordoba.

## Compilación e instalación

- `swift test`: **22 pruebas, 0 fallos** en el estado final del código.
- `swift build -c release`: **correcto**.
- `scripts/build-app.sh`: bundle `.app` generado, firma ad hoc aplicada y verificada.
- `plutil -lint dist/Workflow Ventas.app/Contents/Info.plist`: **OK**.
- `codesign --verify --deep --strict` sobre la app instalada: **correcto**.
- `scripts/install.sh`: instalada en `~/Applications/Workflow Ventas.app`; arranque nativo confirmado.

## Casos automatizados

1. Sin aprobación explícita no se invoca el transporte.
2. Editar texto o referencias invalida la revisión abierta.
3. Mensaje entrante posterior bloquea la propuesta anterior y exige regenerar.
4. Cuenta, destinatario y versión incorrectos bloquean el envío.
5. Cambiar destinatario/canal invalida la verificación y revisión anteriores.
6. Doble clic secuencial y reinicio no repiten el envío.
7. Doble clic concurrente durante un transporte suspendido observa la intención durable y no duplica.
8. Reinicio durante envío recupera resultado incierto y bloquea otra propuesta.
9. Timeout produce resultado incierto y nunca reintenta.
10. No contactar bloquea revisión y programación de tarea; cancela la tarea comercial local.
11. Fecha acordada de espera bloquea revisión y seguimiento adelantados.
12. Envío exitoso con fallo posterior de registro conserva el envío y solo permite retomar registro.
13. Aprobación asistida permanece pendiente hasta confirmación manual con evidencia; doble confirmación rechazada.
14. Fallo de disco antes de guardar intención impide llamar al transporte.
15. Fallo de disco después del efecto conserva intención y recupera incierto sin repetir.
16. Alterar bytes del adjunto o incorporar mensaje nuevo bloquea copiar contenido aprobado.
17. Persistencia real en disco con bloqueo exclusivo de segunda instancia.
18. Archivo corrupto no se sobrescribe con datos de demostración.
19. Reprocesar la conversación no mueve el seguimiento guardado.
20. Conciliar ausencia de envío exige evidencia y una nueva propuesta/revisión, sin reenvío.
21. Ante pedido de demo sin rubro se pregunta el negocio, sin inventar material ni pedir reunión.

Los transportes son dobles de prueba y no realizan solicitudes externas. Las pruebas de edición de adjuntos y almacenamiento utilizan carpetas temporales. No se usaron prospectos reales para pruebas de envío.

## Recorrido comprobado en pantalla

Se inspeccionó la app instalada en macOS mediante accesibilidad y captura visual. Se comprobó:

- Ventana de tres paneles con ficha ficticia y advertencias DEMO / modo asistido.
- Revisión completa con destinatario, cuenta, texto, fuente y huella; aprobación deshabilitada hasta marcar revisión explícita.
- Aprobación de la simulación mantiene estado Requiere envío manual, sin atribuir envío por aprobar.
- Confirmación del resultado ficticio con evidencia; envío simulado visible en Historial.
- Registro externo simulado por separado, sin repetir el envío.
- Cerrar, reabrir y conservar resultado y registro.
- Nueva propuesta independiente, con nueva aprobación requerida.
- Apertura desde Integraciones de WhatsApp Web: la ventana nativa de Chrome confirmó el perfil **Ventas**. No se escribió ni envió ningún mensaje real.
- Edición del producto en el contexto de ejemplo incrementó versión y bloqueó revisión anterior; regenerar habilitó una nueva revisión.
- Versión final instalada abre datos ya existentes sin perderlos.

No se pidieron permisos de notificación durante la prueba ni se verificó su presentación en una fecha futura. El botón y la implementación están disponibles, con mensajes genéricos para proteger privacidad. No se ingresaron claves al Llavero porque no hay proveedor externo activo.

## Pendientes externos

- Autenticación vendedor y permisos actuales de XPortal no disponibles en la sesión de Ventas inspeccionada.
- No se verificó API de Ventas, sincronización, envío interno ni registro remoto automático.
- No se ensayaron deep links de contacto ni envío real a un teléfono.
- No se implementó IA externa, transcripción automática ni catálogo remoto autorizado de PDFs/videos.
- Firma Developer ID y notarización para distribución a otras Macs pendientes; firma local válida para esta instalación.

Estos límites se muestran también en Integraciones y en el README. La versión entregada es una app funcional de revisión y gestión local con envío asistido; no una integración automática terminada.


## Actualización 0.2: interfaz, icono e inicio automático

- Compilación Release correcta y firma local verificada tras los cambios.
- Isotipo oficial de XSoft incluido en el bundle, icono `.icns` generado y visible en la cabecera; barra superior utiliza el mismo isotipo.
- Texto principal de 17 puntos, textos secundarios de 14, acciones principales a la vista; historial completo, ficha y opciones plegadas por defecto.
- Se abrió y cerró el acordeón del historial en la app instalada.
- Cambiar enfoque guardó una nueva redacción en la ficha de demostración, manteniéndola Por revisar.
- Configuración mostró Abrir al iniciar sesión activado. El LaunchAgent instalado pasó `plutil -lint`; `launchctl print` confirmó `running` y PID coincidente con el proceso de Workflow Ventas.
- No se reinició la Mac ni se cerró la sesión del usuario para probar el próximo login; el registro y proceso actuales están verificados.
- Se añadió una prueba de solicitudes de skill/enfoque: no aprueban, no envían y una nueva redacción invalida la revisión previa. Total final: 22 pruebas, 0 fallos.
- La aprobación remota se inspeccionó en los repositorios existentes de Backend y XPortal Mobile. No se publicó ninguna consulta ni se probaron permisos CTO con vendedor.


## Actualización 0.3: adaptadores y aprobación móvil

- Swift: 32 pruebas correctas, 0 fallos. Se agregaron 10 escenarios de sincronización idempotente, conflicto de identidad, lectura antigua, revisión móvil, cambios solicitados, duplicados y persistencia.
- Backend: 10 pruebas focales Jest correctas, con Node 22.12.0 y dobles de sesión/Prisma/bandeja. PR 750 en borrador. No se ejecutaron build/lint globales ni MySQL en un checkout completo: son gates pendientes, no aprobados.
- Extensión: cuatro pruebas Node correctas para permisos mínimos, ausencia de acciones de envío, identidad ausente y rechazo de origen incorrecto.
- Release: ejecutables macOS y host nativo compilados, app empaquetada y firma ad hoc verificada; instalada en esta Mac. El host está registrado con un único allowed_origin de extensión.
- Comparación visual con la referencia adjunta: cabecera azul oscuro, fondo claro, dos paneles, estado de lectura y botones de Aprobaciones/Actualizar. Se inspeccionó la ventana instalada y el formulario de Conectar canales; no se introdujo contraseña ni se capturaron conversaciones reales en el repositorio.
- Estado no conectado visible, demo oculta por defecto. La lectura automática de origen real no fue acreditada.
- Backend productivo: ruta nueva respondió 404. Móvil real/push, inicio de sesión vendedor y captura del DOM de WhatsApp siguen pendientes. El depurador del perfil Ventas no estuvo adjunto al intentar inspeccionarlo; no se sustituyó por otra sesión.

## Corrección del icono del Dock (0.3.1)

El archivo ICNS instalado se convirtió a PNG y se inspeccionó: contiene el isotipo de XSoft. El acceso anclado del Dock apunta a la app instalada correcta. Se fijó applicationIconImage explícitamente al iniciar desde launchd, se incluyó el nombre completo XSoft.icns en Info.plist y el instalador registra únicamente este bundle en LaunchServices. Release compilado, firma verificada y app reinstalada; no se reinició el Dock ni se borraron sus preferencias.

## 0.4.1 · 14/12/2026

- Suite completa: 48 pruebas Swift aprobadas, incluidas 4 de integración real en MariaDB descartable, TLS con CA temporal y GRANT por columna de la plantilla de vendedor.
- Probados alta concurrente/repetida, coincidencias ambiguas/ajenas, identidad cambiada, registro idempotente de estados, cancelación de seguimiento y denegación de claves fiscales y DELETE.
- Estados Bloqueado/Obsoleto preservados tras reinicio y cambio de clasificación; no se reactiva el contacto sin acción explícita. Persistencia fallida no publica cambios parciales.
- Sin pruebas de escritura en producción. La conexión real queda pendiente de que la usuaria complete su contraseña en la app y supere la comprobación de servidor/TLS/permisos.

- Arranque verificado por UI tras mover la lectura del Llavero fuera de la inicialización de la ventana y usar LAContext sin interacción. La conexión puede mantenerse solo en memoria si el Llavero no permite persistirla.
- Etiquetas reales en BD descartable: reemplazo de estado preservando la etiqueta ajena Mayorista, y rechazo del reintento de un estado anterior. Los saludos numéricos se corrigen en borradores y se bloquean en aprobaciones antiguas.
