# Túnel de BD de esta Mac

El servidor actual no ofrece TLS de MySQL. La versión 0.4.2 incorpora un túnel
OpenSSH con identidad del servidor verificada y una clave dedicada autorizada
por el usuario el 14/12/2026. No requiere reiniciar servicios ni abrir MySQL a
todas las IP.

En la conexión de BD, mantener **Usar túnel SSH cifrado de esta Mac** activado e
ingresar la contraseña de `vendedor`. La contraseña de la BD es independiente
de la contraseña del Llavero de macOS. Si el Llavero no está disponible, la app
conserva la contraseña solamente durante esta sesión.

El perfil, la clave y known_hosts están fuera de Git, en el directorio privado
`~/Library/Application Support/Workflow Ventas/ssh`. OpenSSH no consulta el
Llavero ni solicita contraseñas. El puerto local 15405 escucha únicamente en
127.0.0.1 y se abre con ExitOnForwardFailure. La contraseña SQL se entrega por
un archivo temporal privado, nunca por argumentos del proceso.

El cliente SQL desactiva su TLS únicamente para la conexión loopback dentro de
este túnel verificado. La conexión directa conserva TLS y validación de CA.
El perfil guardado debe corresponder al host y puerto de BD solicitados.

La clave SSH no permite shell, PTY ni ejecutar comandos. Solo permite reenviar
hacia 127.0.0.1:3306 del servidor. Para bloquear la escucha inversa con OpenSSH 8,
permitlisten se limita al puerto privilegiado 1; el aprovisionamiento comprueba
que la cuenta no pueda enlazarlo y falla si no está protegido. La prueba real
confirmó que la escucha inversa y otro destino fueron rechazados.

MySQL verá el origen como local. Si rechaza el usuario, revisar los permisos de
`vendedor` para ese origen con el administrador; usar `%` no corrige TLS ni es
necesario para este túnel. No se modifica la cuenta SQL automáticamente.

Validación del 14/12: autenticación SSH con la clave dedicada; recepción del
saludo MySQL mediante el túnel; rechazo de comandos, de otro destino y de
escucha inversa. Esto no acredita todavía autenticación SQL con vendedor: la
contraseña debe ingresarse en la app. No se escribieron prospectos como prueba.
