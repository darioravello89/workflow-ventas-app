-- Ejecutar como root con detención ante el primer error.
-- Reemplazar IP_DE_ESTA_MAC por el origen que ve MySQL para esta Mac o túnel.
-- No usar %. No cambia el login del portal ni modifica usuarios existentes.
CREATE USER 'vendedor'@'IP_DE_ESTA_MAC' IDENTIFIED BY 'COMPLETAR_PASSWORD' REQUIRE SSL;
GRANT
SELECT (ID_Prospecto,Fecha_Contacto,Nombre_Negocio,Nombre_Contacto,Telefono,Email,ID_Rubro,ID_TipoProspecto,ID_Origen,ID_ProspectoEstado,ID_Usuario,ID_UsuarioOriginal,Fecha_Proximo_Seguimiento,Hora_Proximo_Seguimiento,Notas,Interes_Por_Portal,Interes_Por_Consultador,Interes_Por_Lector,Interes_Por_Comandera,Es_Info_Enviada,Es_Demo_Realizada,Fecha_Demo,Notas_Demo,Fecha_Cierre,Activo,fecha_insert,usuario_insert,fecha_update,usuario_update),
INSERT (Fecha_Contacto,Nombre_Negocio,Nombre_Contacto,Telefono,Email,ID_Rubro,ID_TipoProspecto,ID_Origen,ID_ProspectoEstado,ID_Usuario,ID_UsuarioOriginal,Fecha_Proximo_Seguimiento,Hora_Proximo_Seguimiento,Notas,Interes_Por_Portal,Interes_Por_Consultador,Interes_Por_Lector,Interes_Por_Comandera,fecha_insert,usuario_insert),
UPDATE (Nombre_Negocio,Nombre_Contacto,Telefono,Email,ID_Rubro,ID_TipoProspecto,ID_Origen,ID_ProspectoEstado,Fecha_Proximo_Seguimiento,Hora_Proximo_Seguimiento,Notas,Interes_Por_Portal,Interes_Por_Consultador,Interes_Por_Lector,Interes_Por_Comandera,Es_Info_Enviada,Es_Demo_Realizada,Fecha_Demo,Notas_Demo,Fecha_Cierre,fecha_update,usuario_update)
ON xsoft.t_emp_Prospecto TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT
SELECT (ID_ProspectoSeguimiento,ID_Prospecto,Comentarios,ID_TipoSeguimiento,ID_EstadoProspecto,Link,activo,usuario_insert,fecha_insert),
INSERT (ID_Prospecto,Comentarios,ID_TipoSeguimiento,ID_EstadoProspecto,Link,usuario_insert,fecha_insert)
ON xsoft.t_emp_ProspectoSeguimiento TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT SELECT ON xsoft.t_emp_ProspectoEstado TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT SELECT ON xsoft.t_emp_ProspectoOrigen TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT SELECT ON xsoft.t_emp_ProspectoTipo TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT SELECT ON xsoft.t_emp_TipoSeguimiento TO 'vendedor'@'IP_DE_ESTA_MAC';
GRANT SELECT ON xsoft.t_mae_Rubro TO 'vendedor'@'IP_DE_ESTA_MAC';
SHOW GRANTS FOR 'vendedor'@'IP_DE_ESTA_MAC';
