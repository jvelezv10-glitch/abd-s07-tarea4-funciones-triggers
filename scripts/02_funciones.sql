-- Tarea 4 · S07 · Parte B: 2 funciones definidas por el usuario (MariaDB 10.5, MV2)
DELIMITER $$
-- F1 · Escalar: costo de una habitación por toda la estadía (noches × precio por noche)
CREATE OR REPLACE FUNCTION fn_costo_estadia(
  p_checkin DATE, p_checkout DATE, p_precio_noche DECIMAL(10,2)
) RETURNS DECIMAL(10,2)
DETERMINISTIC NO SQL
COMMENT 'Noches por precio; rechaza fechas invertidas y precios no positivos'
BEGIN
  IF p_checkin IS NULL OR p_checkout IS NULL OR p_checkout <= p_checkin THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La salida debe ser posterior a la llegada';
  END IF;
  IF p_precio_noche IS NULL OR p_precio_noche <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio por noche debe ser mayor que cero';
  END IF;
  RETURN DATEDIFF(p_checkout, p_checkin) * p_precio_noche;
END$$

-- F2 · Conjunto: habitaciones libres de un hostal entre dos fechas, como arreglo JSON.
-- MariaDB no tiene RETURNS TABLE: cada elemento del arreglo es una fila.
CREATE OR REPLACE FUNCTION fn_habitaciones_libres(
  p_hostal INT, p_checkin DATE, p_checkout DATE
) RETURNS LONGTEXT CHARACTER SET utf8mb4
NOT DETERMINISTIC READS SQL DATA
COMMENT 'Arreglo JSON: habitacion, tipo y costo de la estadía'
BEGIN
  DECLARE v_json LONGTEXT CHARACTER SET utf8mb4;
  IF p_checkin IS NULL OR p_checkout IS NULL OR p_checkout <= p_checkin THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La salida debe ser posterior a la llegada';
  END IF;
  SELECT JSON_ARRAYAGG(JSON_OBJECT('habitacion', x.numero, 'tipo', x.tipo,
           'costo', fn_costo_estadia(p_checkin, p_checkout, x.precio)) ORDER BY x.numero)
  INTO v_json
  FROM (
    SELECT hb.numero, t.nombre AS tipo,
           (SELECT ta.precio_noche
            FROM tarifa ta JOIN temporada te ON te.id_temporada = ta.id_temporada
            WHERE ta.id_hostal = hb.id_hostal AND ta.id_tipo = hb.id_tipo AND ta.vigente
              AND p_checkin BETWEEN te.fecha_inicio AND te.fecha_fin
            ORDER BY te.fecha_inicio DESC LIMIT 1) AS precio
    FROM habitacion hb JOIN tipo_habitacion t ON t.id_tipo = hb.id_tipo
    WHERE hb.id_hostal = p_hostal AND hb.estado <> 'mantenimiento'
      AND NOT EXISTS (
        SELECT 1 FROM detalle_reserva d JOIN reserva r ON r.id_reserva = d.id_reserva
        WHERE d.id_habitacion = hb.id_habitacion AND r.estado <> 'cancelada'
          AND r.fecha_checkin < p_checkout AND r.fecha_checkout > p_checkin)
  ) x
  WHERE x.precio IS NOT NULL;
  RETURN COALESCE(v_json, JSON_ARRAY());
END$$
DELIMITER ;
-- @@E E2
-- @@S F1 pasa: 3 noches a 36,40 USD (esperado: 109,20)
SELECT fn_costo_estadia('2027-03-10', '2027-03-13', 36.40) AS costo;

-- @@S F1 pasa: recalcula las 50 reservas del proyecto y las compara con el total guardado
SELECT COUNT(*) AS reservas, SUM(ABS(b.total - b.calculado) < 0.005) AS iguales
FROM (SELECT r.total,
             (SELECT SUM(fn_costo_estadia(r.fecha_checkin, r.fecha_checkout, d.precio_noche))
              FROM detalle_reserva d WHERE d.id_reserva = r.id_reserva)
             + COALESCE((SELECT SUM(x.num_personas * x.precio_unitario)
                         FROM reserva_experiencia x WHERE x.id_reserva = r.id_reserva), 0) AS calculado
      FROM reserva r WHERE r.id_reserva <= 50) b;

-- @@S F1 falla: fechas invertidas
-- @@ERROR
SELECT fn_costo_estadia('2027-03-13', '2027-03-10', 36.40) AS costo;

-- @@S F1 falla: precio cero
-- @@ERROR
SELECT fn_costo_estadia('2027-03-10', '2027-03-13', 0) AS costo;

-- @@E E3
-- @@S F2 pasa: habitaciones libres del hostal 1 del 10 al 13 de marzo de 2027, vistas como tabla
SELECT JSON_VALUE(f.doc, CONCAT('$[', n.n - 1, '].habitacion')) AS habitacion,
       JSON_VALUE(f.doc, CONCAT('$[', n.n - 1, '].tipo'))       AS tipo,
       JSON_VALUE(f.doc, CONCAT('$[', n.n - 1, '].costo'))      AS costo_estadia
FROM (SELECT fn_habitaciones_libres(1, '2027-03-10', '2027-03-13') AS doc) f
JOIN aux_numeros n ON n.n <= JSON_LENGTH(f.doc)
ORDER BY n.n;

-- @@S Se reserva la habitación 101 (id 1) para esas fechas
INSERT INTO reserva (id_huesped, codigo_reserva, fecha_reserva, fecha_checkin, fecha_checkout, estado)
VALUES (5, 'T4-0001', '2026-12-26 10:00:00', '2027-03-10', '2027-03-13', 'confirmada');
INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche)
SELECT r.id_reserva, 1, t.id_tarifa, t.precio_noche
FROM reserva r JOIN tarifa t ON t.id_hostal = 1 AND t.id_tipo = 1 AND t.id_temporada = 2
WHERE r.codigo_reserva = 'T4-0001';

-- @@S F2 pasa: con los mismos argumentos devuelve una fila menos (por eso NO es determinista)
SELECT JSON_LENGTH(fn_habitaciones_libres(1, '2027-03-10', '2027-03-13')) AS libres_ahora,
       fn_habitaciones_libres(1, '2027-03-10', '2027-03-13') LIKE '%"101"%' AS aparece_la_101;

-- @@S F2 pasa: hostal inexistente, conjunto vacío
SELECT fn_habitaciones_libres(99, '2027-03-10', '2027-03-13') AS conjunto;

-- @@S F2 falla: fechas invertidas
-- @@ERROR
SELECT fn_habitaciones_libres(1, '2027-03-13', '2027-03-10') AS conjunto;
