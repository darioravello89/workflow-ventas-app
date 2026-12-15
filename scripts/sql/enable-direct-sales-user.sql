-- Ejecutar como root en 77.37.41.201:3306, después de habilitar TLS en MariaDB.
-- No crea contraseñas ni amplía permisos de tablas. RENAME conserva contraseña/grants.
-- Si ya existe vendedor@%, revisar ambas cuentas antes de ejecutar RENAME.
SHOW VARIABLES LIKE 'have_ssl';
SELECT User,Host,plugin,ssl_type FROM mysql.user WHERE User='vendedor';

RENAME USER 'vendedor'@'localhost' TO 'vendedor'@'%';
ALTER USER 'vendedor'@'%' REQUIRE SSL;

SELECT User,Host,plugin,ssl_type FROM mysql.user WHERE User='vendedor';
-- have_ssl debe ser YES y ssl_type de vendedor@% debe ser ANY.
-- Mantener el firewall de 3306 restringido a las IP de clientes autorizadas.
