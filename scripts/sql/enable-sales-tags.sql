-- Ejecutar como root para el usuario vendedor YA creado.
-- Sustituir IP_DE_ESTA_MAC por el MISMO host usado al crear ese usuario.
-- No cambia contraseñas ni permite borrar prospectos o historial.
GRANT SELECT,
INSERT (ID_Empresa,ID_UsuarioAmbito,Nombre,usuario_insert,fecha_insert)
ON xsoft.t_emp_ProspectoEtiqueta TO 'vendedor'@'IP_DE_ESTA_MAC';

-- DELETE se limita a relaciones entre prospecto y etiqueta para reemplazar el estado anterior.
GRANT SELECT,
INSERT (ID_Prospecto,ID_ProspectoEtiqueta,usuario_insert,fecha_insert), DELETE
ON xsoft.t_emp_ProspectoEtiquetaRelacion TO 'vendedor'@'IP_DE_ESTA_MAC';
