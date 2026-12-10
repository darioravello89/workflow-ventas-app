# Conector de lectura de WhatsApp Web

Extensión MV3 de XSoft para este proyecto. Funciona fuera de Codex con Chrome y el host nativo incluido en la app. Solo pide nativeMessaging, storage y acceso a https://web.whatsapp.com. No pide cookies, debugger ni acceso a otros sitios; no envía mensajes ni pulsa elementos del chat.

## Activación en el perfil Ventas

1. Instalá la versión actual de Workflow Ventas con `scripts/install.sh`.
2. En Chrome **Ventas**, abrí `chrome://extensions`, habilitá el modo de desarrollo y elegí Cargar descomprimida. Seleccioná la carpeta `~/Applications/Workflow Ventas.app/Contents/Resources/BrowserExtension`.
3. En la app → Conectar canales → Configurar lectura automática → Generar código de vínculo.
4. En la extensión → Configurar, verificá que el perfil sea Ventas, pegá el código y conectá. Vence en cinco minutos y solo puede usarse una vez. Otra instancia de extensión o perfil no puede publicar con ese vínculo.
5. Abrí una conversación individual de WhatsApp. Los mensajes de texto visibles se capturan automáticamente y la app los incorpora cada 30 segundos; Actualizar permite incorporarlos antes.

El host solo acepta el ID fijo de esta extensión y la instancia emparejada. Los archivos privados se guardan con permisos 0600, en `~/Library/Application Support/Workflow Ventas/browser-inbox`. No se copian cookies ni se escriben credenciales en el repositorio.

## Cobertura real y límites

**No es un lector exhaustivo de todos los chats.** Captura la conversación individual abierta, si la identidad JID, los IDs de mensaje y las fechas del DOM se pueden comprobar. No navega chats no abiertos ni marca mensajes leídos por su cuenta; el usuario sigue usando WhatsApp normalmente. Los historiales están marcados como parciales. No captura grupos, audios, archivos o mensajes sin texto/fecha comprobable.

Los selectores están aislados en capture.js. Dependen de la interfaz de WhatsApp y requieren verificación tras cambios de la web. En esta entrega el acceso DOM de la sesión de Ventas mediante el depurador del entorno no estuvo disponible: se verificaron los permisos y límites con fixtures, pero **todavía no se verificó la captura real ni se instaló la extensión en el perfil comercial**. No afirmar cobertura productiva hasta instalar, emparejar y comprobar una conversación real sin hacer envíos.

La primera instalación y su acceso persistente a WhatsApp requieren confirmación del usuario. El instalador de la app registra el host nativo, pero no fuerza una instalación de la extensión ni modifica las preferencias privadas de Chrome.
