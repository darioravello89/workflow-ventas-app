# Revisión visual de la bandeja · 0.5.0

## Referencia y alcance

Referencia: prototipo elegido `exec-44e672d2-bcda-4c56-b980-83838e77a1a4.png`, disponible en los adjuntos de diseño de esta conversación. Se aplican por encima las tres correcciones expresas del usuario: eliminar el título Conversaciones, mover la cantidad por página a Configuración y mantener Sin responder/Historial en un único rectángulo.

Implementación: app nativa instalada `~/Applications/Workflow Ventas.app`, versión 0.5.0 build 12. Capturas nativas CUA de la pantalla principal antes y después del ajuste, mostradas junto a la referencia en la misma llamada de comparación. No se copian las capturas productivas al repositorio porque contienen conversaciones y teléfonos reales. La evidencia visual queda en esta conversación, en «Comparando diseño y app instalada» y «Comparando versión final con el diseño elegido».

La referencia mide 1487 × 1058 px. La implementación se capturó a 2720 × 1720 px (ventana lógica 1360 × 860 puntos, Retina 2×). La comparación considera esa densidad y la menor altura de ventana. Los contactos, contadores y mensajes reales difieren de los ejemplos del mock; no se añadieron datos ficticios a producción para igualarlos.

## Comparación y correcciones

- Iteración inicial [P2]: textos auxiliares redundantes y aprobación móvil expuesta separaban el editor de su acción principal y empujaban los detalles demasiado abajo. Se eliminaron dos textos repetidos, se movió la acción móvil a Más opciones y se reunieron Indicaciones, Otra sugerencia y Enviar en una fila.
- Captura posterior: el mensaje editable y Enviar quedan visibles juntos. La navegación y paginación permanecen fijas en la barra lateral; los paneles se consultan mediante desplazamiento del área principal, sin desplazar estos controles persistentes.
- Las tres correcciones solicitadas se verificaron en la pantalla instalada. No se muestra un selector de cantidad ni un título redundante en la lista. El selector compartido usa un único contorno, sin separación entre botones.

## Superficies revisadas

- Tipografía: fuente nativa de macOS, texto principal 17–19 pt y títulos 20–25 pt. Contenido legible; los teléfonos largos pueden ocupar dos líneas. Etiquetas compactas usan un tamaño menor y conservan contraste.
- Espaciado: una columna de respuesta, bandeja de 310 pt, cabecera de 68 pt y separación por líneas/espacio. Sin panel derecho ni tarjetas anidadas para el recorrido principal. La ventana más baja permite desplazamiento vertical de detalles.
- Colores: blanco y azul XSoft, estados semánticos con texto, botón Enviar azul sólido visible incluso con la ventana inactiva. El aviso de conexión refleja la sesión real, sin simular éxito.
- Activos: isotipo XSoft existente del bundle y SF Symbols nativos; sin marcas dibujadas ni ilustraciones de sustitución.
- Contenido: el último mensaje se muestra como tal. No se afirma que se procesó un audio o que existe un resumen con IA. Indicaciones informa su alcance local. Envíos y decisiones móviles se distinguen.

La comparación completa fue suficiente para leer cabecera, selector, búsqueda, estado, editor, acción y paginación; no hizo falta un recorte adicional para esos controles. Los paneles abiertos se verificaron mediante accesibilidad nativa.

## Interacciones verificadas

- Alternar Sin responder/Historial: dos pendientes y ocho conversaciones observadas en la captura de prueba, sin contar fichas CRM vacías como chats.
- Abrir filtros, seleccionar Consulta, obtener la vista vacía coherente y limpiar filtros para restaurar los pendientes.
- Configuración: cambiar 20 a 10 y restaurar 20; tras reiniciar se conserva el selector dentro de Configuración.
- Abrir/cerrar Conversación completa sin perder el borrador ni expandir los demás paneles.
- Abrir/cancelar Indicaciones, con Guardar deshabilitado cuando está vacío y explicación del alcance local.

No se pulsó Enviar en producción. El broker y DOM de envío se probaron con datos descartables: destinatario diferente, borrador existente, cambio de contexto, confirmación visible, timeout, orden de un solo uso y lector anterior sin capacidad de envío.

## Límites y próximos trabajos

El resumen de IA, transcripción de audios, campañas y equivalente móvil no son parte de esta versión. El mock contiene esas aspiraciones; la app no inventa resultados de esos componentes. Registro de envíos mantiene las operaciones existentes. La activación de Enviar en WhatsApp requiere recargar la extensión actualizada; la BD requiere una sesión conectada.

P0/P1/P2 visuales pendientes para la bandeja solicitada: ninguno. La validación de un envío real queda pendiente de un mensaje elegido y enviado por el usuario, separada de este resultado visual.

final result: passed

## Corrección de contexto · 0.5.1

Se capturó e inspeccionó la app instalada en la misma ventana nativa, con el caso señalado por el usuario. La cabecera ahora muestra el rubro reconocido cuando no existe un nombre personal confirmado, y el área de estado resume el negocio, la información compartida y la coordinación pendiente con otra persona. La respuesta ya no pide datos que constan en el historial. Se verificó aparte la cabecera de una ficha vinculada: muestra su nombre y el ID numérico real, localizado según macOS. No se interpretó el nombre de la tercera persona como identidad del contacto original.

Se mantienen tipografía, colores, espacios y paneles plegables de la versión anterior. Actualizar y Corregir resumen están accesibles junto al título; el icono de IA queda identificado como pendiente de configurar. El texto distingue contexto local de análisis con IA y distingue guardado local de verificación en notas de la BD. Las capturas y la evidencia de accesibilidad están en esta conversación, no en el repositorio público.

La UI del caso real se verificó. La conexión de BD no se recuperó después de actualizar la firma local, por lo que no se afirma un guardado productivo del resumen. La escritura de notas y seguimiento se probó en MariaDB descartable, preservando notas anteriores, etapa y fecha de seguimiento, con reintentos idempotentes y bloqueo de identidad incorrecta o resumen anterior. No se enviaron mensajes reales.

final result: passed

## 0.5.3 · cabeceras completas y conexión sin SSH

Se añadió un DisclosureGroupStyle compartido que usa un único botón para flecha, título y todo el espacio de la cabecera. El contenido queda fuera del botón; interactuar con campos o enlaces no pliega el panel. Se aplica también a Configuración. La compilación pasó.

La revisión nativa de esta versión está bloqueada: CUA informó que la Mac está bloqueada y no pudo desbloquearla. No se sustituyó esa comprobación por un resultado de compilación ni se controló la UI por otro mecanismo. El bundle 0.5.3 está preparado; instalar y verificar abrir/cerrar los tres paneles por el texto y por el espacio vacío requiere que el usuario desbloquee la Mac.

El código de túnel SSH fue retirado; se verificaron 92 pruebas Swift, incluidas las de BD descartable, y cuatro de la limpieza de archivos SSH con datos sintéticos. Estos resultados no acreditan instalación, acceso directo productivo o limpieza de cuentas protegidas de macOS. Esos pendientes están detallados en docs/direct-database-no-ssh.md.

final result: blocked

## Verificación posterior al desbloqueo · 0.5.3 instalada

La Mac volvió a estar disponible. Se constató que la app instalada era 0.5.2 y mostraba el error del config.json retirado. Se cerró mediante su menú y se instaló la 0.5.3 con el instalador del repositorio, verificando versión y firma. El formulario abierto ya no tiene selector SSH ni muestra el error de archivo. No se recreó la clave ni la configuración del túnel.

Se capturó la pantalla principal y se pulsó deliberadamente el espacio vacío derecho de cada cabecera, alejado del texto y de la flecha. En Más opciones, Conversación completa y Datos y seguimiento se verificó el ciclo Contraído → Expandido → Contraído mediante accesibilidad, con aparición y desaparición del contenido. Los tres se dejaron plegados. Esta comprobación resuelve el bloqueo visual previo de esos paneles principales; no acredita el mismo comportamiento de todos los paneles anidados o sheets.

La conexión de BD sigue sin probarse con contraseña: el saludo del puerto 3306 se revalidó sin autenticación y aún no anuncia TLS. La limpieza de otros usuarios de macOS y la revocación remota siguen pendientes del administrador.

final result: passed
