# Conexión directa de vendedor y retirada de SSH · 0.5.3

## Acciones completadas en esta sesión

- Cerrado el proceso SSH del usuario meli que conectaba a 77.37.41.201.
- Eliminados la clave privada dedicada, clave pública, pin del servidor y configuración de `~/Library/Application Support/Workflow Ventas/ssh/`, sin conservar copias.
- Verificado que el agente SSH actual no contiene identidades y no quedan procesos SSH detectados hacia esa IP.
- Eliminado SalesDatabaseTunnel de la app y el interruptor de túnel de la conexión. El cliente MariaDB usa siempre TLS con verificación de certificado. Las credenciales heredadas que solicitaban túnel no reactivan ese acceso.
- Preparados un script de limpieza por usuario y la migración SQL conservando contraseña y grants. Las pruebas usan archivos temporales y una BD descartable.

Esto no es una certificación de revocación remota ni de todas las cuentas de macOS: esos alcances pendientes se indican a continuación.

## Otros usuarios de la Mac

Las carpetas SSH de darioravello y root no son accesibles desde la sesión meli y sudo sin interacción fue rechazado por requerir contraseña. Para completar su inspección y limpieza, un administrador de esta Mac debe revisar y ejecutar:

```sh
sudo /usr/bin/python3 /Users/meli/Documents/ChatGPT/VENTAS/workflow-ventas-app/scripts/security/remove-production-ssh.py --all-users --apply
```

Sin `--apply`, el script solo audita. El modo aplicado detiene sesiones dirigidas a la IP, elimina carpetas de claves dedicadas verificadas como de producción y bloques SSH específicos de ese host, y retira sus entradas de known_hosts sin dejar un backup nuevo. Conserva bloques para otros servidores y claves generales que pueden compartirse con GitHub u otros destinos; las reporta para revisar su autorización en el servidor.

No considera que un directorio protegido esté vacío ni informa éxito por no poder leerlo. No sigue symlinks para borrar sus destinos. No imprime el contenido de claves privadas. La auditoría local no sustituye inspeccionar clientes SSH de terceros o llaveros de otras cuentas, que pueden requerir sus respectivas sesiones.

## Revocación en el servidor

Eliminar una clave de la Mac no modifica `authorized_keys` del servidor. El administrador del servidor debe retirar la autorización de la clave dedicada con huella pública:

`SHA256:E/I2YmzEJlL97SdQ11uNUMkwkNPN65xwzESaaTMFpv0`

También debe revisar/revocar las claves compartidas de otras cuentas que aparezcan asociadas al host en el informe. No se abrió otra sesión SSH ni se utilizó un acceso de administrador del servidor para hacerlo. No se afirma que esa revocación remota esté completada.

## Conexión de BD sin túnel

Inicialmente MariaDB 10.11.16 en 77.37.41.201:3306 no anunciaba TLS. El 14 de diciembre de 2026 se habilitó desde la consola web root de Hostinger, sin crear conexiones ni claves SSH en la Mac.

Renombrar a vendedor@% conserva contraseña/grants y permite orígenes remotos; no habilita TLS en MariaDB. Antes de ejecutar la migración, el servidor debe disponer de TLS y un certificado que valide para el host de conexión. Si se usa un certificado de CA privada, seleccionar esa CA en la app. No desactivar la validación para sortear este requisito.

Ejecutar [el SQL de migración](../scripts/sql/enable-direct-sales-user.sql) con root en la instancia correcta, comprobando antes si ya existe vendedor@%. Su resultado debe ser `have_ssl=YES`, vendedor con Host `%` y `ssl_type=ANY`. El script no conoce ni cambia la contraseña y no amplía permisos de tablas. Configurar el firewall para los clientes autorizados de 3306 es una acción separada del administrador del servidor.

### Verificación productiva · 14 de diciembre de 2026

- Servidor de conexión: `mail.xsoft-sistemas.com:3306`, que resuelve a la misma IP. Usar el dominio para validar el nombre del certificado.
- MariaDB: `have_ssl=YES`; `vendedor@%` conserva contraseña y permisos y tiene `REQUIRE SSL` (`ssl_type=ANY`). No se ejecutó el renombrado porque la cuenta `%` ya existía.
- Certificado Let's Encrypt existente para ese dominio, vigente hasta el 17 de febrero de 2027. No se copiaron claves privadas a la Mac.
- Configuración añadida: `/etc/my.cnf.d/z-workflow-tls.cnf`. Certificado y clave restringidos a mysql en `/etc/mysql-tls-workflow/`.
- Hook `/etc/letsencrypt/renewal-hooks/deploy/60-workflow-mariadb-tls`: copia el certificado renovado y ejecuta `FLUSH SSL`. Su ejecución manual fue verificada; no se forzó una renovación de Let's Encrypt.
- Reinicio de MariaDB verificado activo. El primer trabajo fue cancelado y la recuperación retiró temporalmente la configuración; se reactivó y el siguiente arranque confirmó TLS.
- Desde esta Mac: negociación TLS 1.2 y certificado verificado con la confianza del sistema, sin CA privada ni desactivar validaciones.
- Desde Workflow Ventas 0.5.3: conexión autenticada con vendedor, 35 fichas recientes cargadas, conexión guardada en el Llavero y pantalla principal con BD conectada.

La retirada de accesos SSH de otros usuarios de macOS y la revocación remota de claves continúan con el alcance pendiente descrito arriba. Habilitar TLS no certifica esos otros trabajos.
