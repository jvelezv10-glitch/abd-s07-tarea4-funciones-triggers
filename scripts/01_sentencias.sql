-- Tarea 4 · S07 Reservas de hostales · Parte B: 8 sentencias SQL (MariaDB 10.5, MV2)
-- @@S S1 · JOIN: llegadas de diciembre de 2026 con huésped, hostal y habitación
SELECT r.codigo_reserva, r.fecha_checkin, CONCAT(hu.nombres, ' ', hu.apellidos) AS huesped,
       h.nombre AS hostal, hb.numero AS hab, r.estado
FROM reserva r
JOIN huesped hu        ON hu.id_huesped = r.id_huesped
JOIN detalle_reserva d ON d.id_reserva = r.id_reserva
JOIN habitacion hb     ON hb.id_habitacion = d.id_habitacion
JOIN hostal h          ON h.id_hostal = hb.id_hostal
WHERE r.fecha_checkin BETWEEN '2026-12-01' AND '2026-12-10' AND r.estado = 'confirmada'
ORDER BY r.fecha_checkin, h.nombre;

-- @@S S2 · LEFT JOIN: habitaciones que nunca se han reservado
SELECT h.nombre AS hostal, hb.numero AS hab, t.nombre AS tipo, hb.estado
FROM habitacion hb
JOIN hostal h                ON h.id_hostal = hb.id_hostal
JOIN tipo_habitacion t       ON t.id_tipo = hb.id_tipo
LEFT JOIN detalle_reserva d  ON d.id_habitacion = hb.id_habitacion
WHERE d.id_detalle IS NULL;

-- @@S S3 · GROUP BY y HAVING: hostales con más de 500 USD de hospedaje finalizado
SELECT h.nombre AS hostal, COUNT(DISTINCT r.id_reserva) AS reservas,
       SUM(d.precio_noche * DATEDIFF(r.fecha_checkout, r.fecha_checkin)) AS ingreso_usd
FROM reserva r
JOIN detalle_reserva d ON d.id_reserva = r.id_reserva
JOIN habitacion hb     ON hb.id_habitacion = d.id_habitacion
JOIN hostal h          ON h.id_hostal = hb.id_hostal
WHERE r.estado = 'finalizada'
GROUP BY h.id_hostal, h.nombre
HAVING ingreso_usd > 500
ORDER BY ingreso_usd DESC;

-- @@S S4 · Subconsulta: reservas finalizadas que superan 1,5 veces el total promedio
SELECT codigo_reserva, total,
       ROUND((SELECT AVG(total) FROM reserva WHERE estado = 'finalizada'), 2) AS promedio
FROM reserva
WHERE estado = 'finalizada'
  AND total > 1.5 * (SELECT AVG(total) FROM reserva WHERE estado = 'finalizada')
ORDER BY total DESC;

-- @@S S5 · CTE y función de ventana: ranking de experiencias por ingreso
WITH ventas AS (
  SELECT e.nombre, SUM(x.num_personas) AS personas, SUM(x.num_personas * x.precio_unitario) AS ingreso
  FROM reserva_experiencia x JOIN experiencia e ON e.id_experiencia = x.id_experiencia
  GROUP BY e.id_experiencia, e.nombre
)
SELECT RANK() OVER (ORDER BY ingreso DESC) AS puesto, nombre, personas, ingreso
FROM ventas ORDER BY puesto LIMIT 5;

-- @@S S6 · INSERT ... SELECT: contratar una experiencia con el precio vigente del catálogo
INSERT INTO reserva_experiencia (id_reserva, id_experiencia, fecha_experiencia, num_personas, precio_unitario)
SELECT r.id_reserva, e.id_experiencia, DATE_ADD(r.fecha_checkin, INTERVAL 1 DAY), r.num_huespedes, e.precio_persona
FROM reserva r JOIN experiencia e ON e.nombre = 'Ruta del cacao fino de aroma'
WHERE r.codigo_reserva = 'RSV-0000042' AND e.activa;
UPDATE reserva r JOIN reserva_experiencia x ON x.id_reserva = r.id_reserva AND x.id_reserva_exp = LAST_INSERT_ID()
SET r.total = r.total + x.num_personas * x.precio_unitario;
SELECT r.codigo_reserva, x.num_personas, x.precio_unitario, r.total
FROM reserva r JOIN reserva_experiencia x ON x.id_reserva = r.id_reserva WHERE r.codigo_reserva = 'RSV-0000042';

-- @@S S7 · UPDATE con subconsulta: cancelar reservas pendientes vencidas y sin pago aprobado
UPDATE reserva r SET r.estado = 'cancelada'
WHERE r.estado = 'pendiente' AND r.fecha_checkin < '2026-12-20'
  AND NOT EXISTS (SELECT 1 FROM pago p WHERE p.id_reserva = r.id_reserva AND p.estado = 'aprobado');
SELECT estado, COUNT(*) AS reservas FROM reserva GROUP BY estado;

-- @@S S8 · DELETE con JOIN: quitar los pagos rechazados de reservas canceladas
DELETE p FROM pago p JOIN reserva r ON r.id_reserva = p.id_reserva
WHERE p.estado = 'rechazado' AND r.estado = 'cancelada';
SELECT estado, COUNT(*) AS pagos FROM pago GROUP BY estado;
