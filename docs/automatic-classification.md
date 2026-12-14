# Clasificación automática inicial (0.4.3)

En cada sincronización con la BD, la app busca la ficha existente por teléfono
internacional verificado, sin cambiar prefijos. Solo vincula una coincidencia
global, activa y de vendedor 405. Preserva registros con actividad local o
conflictos. No crea fichas incompletas ni inventa nombres.

Las reglas actuales clasifican Consulta cuando una consulta de información o
combos recibió respuesta y el último mensaje observado fue saliente; Muy caro
ante objeciones explícitas de precio; Dudoso ante una consulta explícita a socio
o pareja. Conservan decisiones existentes. No infieren compra, bloqueo ni
interés por haber enviado material. Los demás casos requieren más contexto.
La evidencia puede ser parcial: no se afirma haber leído mensajes ausentes.

El evento se registra como etiqueta, historial y nota en la ficha vinculada.
Solo se confirma después de releer etiqueta e historial. Repetir la misma
sincronización no duplica el evento. Los contactos sin ficha permanecen locales
hasta reunir sus datos mínimos. La aprobación de mensajes es independiente.

Las sugerencias que nunca se editaron se actualizan al quedar desactualizadas.
Se preservan las ediciones, los archivos y las operaciones existentes.

Validación: clasificación conservadora, negaciones, idempotencia, coincidencia
única y conflictos, preservación de ediciones e integración en BD descartable.
