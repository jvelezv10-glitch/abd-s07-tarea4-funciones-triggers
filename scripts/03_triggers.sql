-- Tarea 4 · S07 · Parte C: triggers de auditoría y de integridad (MariaDB 10.5, MV2)
-- MariaDB 10.5 admite un solo evento por trigger: cada regla usa un trigger por evento.

CREATE TABLE auditoria_reserva (
  id_auditoria  BIGINT AUTO_INCREMENT PRIMARY KEY,
  id_reserva    INT          NOT NULL,
  operacion     ENUM('INSERT', 'UPDATE', 'DELETE') NOT NULL,
  usuario       VARCHAR(100) NOT NULL,
  momento       DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  antes         JSON,
  despues       JSON
) ENGINE = InnoDB COMMENT = 'Historial de cambios de reserva; sin FK para conservar lo borrado';

DELIMITER $$
-- T1 · AUDITORÍA: AFTER, FOR EACH ROW
CREATE TRIGGER trg_aud_reserva_ai AFTER INSERT ON reserva FOR EACH ROW
  INSERT INTO auditoria_reserva (id_reserva, operacion, usuario, despues)
  VALUES (NEW.id_reserva, 'INSERT', USER(),
          JSON_OBJECT('estado', NEW.estado, 'checkin', NEW.fecha_checkin,
                      'checkout', NEW.fecha_checkout, 'total', NEW.total))$$

CREATE TRIGGER trg_aud_reserva_au AFTER UPDATE ON reserva FOR EACH ROW
  INSERT INTO auditoria_reserva (id_reserva, operacion, usuario, antes, despues)
  VALUES (NEW.id_reserva, 'UPDATE', USER(),
          JSON_OBJECT('estado', OLD.estado, 'checkin', OLD.fecha_checkin,
                      'checkout', OLD.fecha_checkout, 'total', OLD.total),
          JSON_OBJECT('estado', NEW.estado, 'checkin', NEW.fecha_checkin,
                      'checkout', NEW.fecha_checkout, 'total', NEW.total))$$

CREATE TRIGGER trg_aud_reserva_ad AFTER DELETE ON reserva FOR EACH ROW
  INSERT INTO auditoria_reserva (id_reserva, operacion, usuario, antes)
  VALUES (OLD.id_reserva, 'DELETE', USER(),
          JSON_OBJECT('estado', OLD.estado, 'checkin', OLD.fecha_checkin,
                      'checkout', OLD.fecha_checkout, 'total', OLD.total))$$

-- T2 · INTEGRIDAD: BEFORE, FOR EACH ROW
-- Regla: una habitación no puede tener dos reservas activas con fechas que se crucen.
CREATE PROCEDURE sp_validar_traslape(
  IN p_habitacion INT, IN p_reserva INT, IN p_checkin DATE, IN p_checkout DATE)
READS SQL DATA
BEGIN
  DECLARE v_hab INT;
  DECLARE v_cruces INT;
  DECLARE v_msg VARCHAR(120);
  -- Bloquea la fila de la habitación: dos sesiones no pueden validar a la vez
  SELECT id_habitacion INTO v_hab FROM habitacion WHERE id_habitacion = p_habitacion FOR UPDATE;
  -- Lectura con bloqueo: ve lo último confirmado, no la foto de la transacción
  SELECT COUNT(*) INTO v_cruces
  FROM detalle_reserva d JOIN reserva r ON r.id_reserva = d.id_reserva
  WHERE d.id_habitacion = p_habitacion AND d.id_reserva <> p_reserva AND r.estado <> 'cancelada'
    AND r.fecha_checkin < p_checkout AND r.fecha_checkout > p_checkin
  LOCK IN SHARE MODE;
  IF v_cruces > 0 THEN
    SET v_msg = CONCAT('Traslape: la habitación ', p_habitacion, ' ya está reservada en esas fechas');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END$$

CREATE TRIGGER trg_traslape_detalle_bi BEFORE INSERT ON detalle_reserva FOR EACH ROW
BEGIN
  DECLARE v_ci, v_co DATE;
  DECLARE v_estado VARCHAR(12);
  SELECT fecha_checkin, fecha_checkout, estado INTO v_ci, v_co, v_estado
  FROM reserva WHERE id_reserva = NEW.id_reserva;
  IF v_estado <> 'cancelada' THEN
    CALL sp_validar_traslape(NEW.id_habitacion, NEW.id_reserva, v_ci, v_co);
  END IF;
END$$

CREATE TRIGGER trg_traslape_detalle_bu BEFORE UPDATE ON detalle_reserva FOR EACH ROW
BEGIN
  DECLARE v_ci, v_co DATE;
  DECLARE v_estado VARCHAR(12);
  SELECT fecha_checkin, fecha_checkout, estado INTO v_ci, v_co, v_estado
  FROM reserva WHERE id_reserva = NEW.id_reserva;
  IF v_estado <> 'cancelada' THEN
    CALL sp_validar_traslape(NEW.id_habitacion, NEW.id_reserva, v_ci, v_co);
  END IF;
END$$

-- La regla también se rompería al mover las fechas o al reactivar una reserva cancelada
CREATE TRIGGER trg_traslape_reserva_bu BEFORE UPDATE ON reserva FOR EACH ROW
BEGIN
  DECLARE v_hab INT;
  DECLARE v_fin BOOLEAN DEFAULT FALSE;
  DECLARE c_hab CURSOR FOR
    SELECT id_habitacion FROM detalle_reserva WHERE id_reserva = NEW.id_reserva ORDER BY id_habitacion;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_fin = TRUE;
  IF NEW.estado <> 'cancelada'
     AND (NEW.fecha_checkin <> OLD.fecha_checkin OR NEW.fecha_checkout <> OLD.fecha_checkout
          OR OLD.estado = 'cancelada') THEN
    OPEN c_hab;
    recorrer: LOOP
      FETCH c_hab INTO v_hab;
      IF v_fin THEN LEAVE recorrer; END IF;
      CALL sp_validar_traslape(v_hab, NEW.id_reserva, NEW.fecha_checkin, NEW.fecha_checkout);
    END LOOP;
    CLOSE c_hab;
  END IF;
END$$
DELIMITER ;

-- @@E E4
-- @@S T1 pasa: INSERT, UPDATE y DELETE de una reserva quedan en el historial
INSERT INTO reserva (id_huesped, codigo_reserva, fecha_checkin, fecha_checkout) VALUES (7, 'T4-0002', '2027-03-20', '2027-03-22');
UPDATE reserva SET estado = 'confirmada', total = 72.80 WHERE codigo_reserva = 'T4-0002';
DELETE FROM reserva WHERE codigo_reserva = 'T4-0002';
SELECT operacion, SUBSTRING_INDEX(usuario, '@', 1) AS usuario,
       JSON_VALUE(antes, '$.estado') AS estado_antes, JSON_VALUE(despues, '$.estado') AS estado_despues,
       JSON_VALUE(antes, '$.total') AS total_antes, JSON_VALUE(despues, '$.total') AS total_despues
FROM auditoria_reserva ORDER BY id_auditoria;

-- @@S T1 falla: un UPDATE inválido se rechaza y no deja rastro falso
-- @@ERROR
UPDATE reserva SET fecha_checkout = '2027-03-01' WHERE codigo_reserva = 'T4-0001';
SELECT COUNT(*) AS filas_auditoria FROM auditoria_reserva;

-- @@S T1: si la transacción se deshace, su auditoría también
START TRANSACTION;
UPDATE reserva SET estado = 'cancelada' WHERE codigo_reserva = 'T4-0001';
SELECT COUNT(*) AS filas_dentro_de_la_transaccion FROM auditoria_reserva;
ROLLBACK;
SELECT COUNT(*) AS filas_despues_del_rollback FROM auditoria_reserva;

-- @@E E5
-- @@S Dos reservas nuevas: T4-0003 se cruza con T4-0001 (10 al 13 de marzo); T4-0004 llega el día de salida
INSERT INTO reserva (id_huesped, codigo_reserva, fecha_checkin, fecha_checkout, estado) VALUES
  (8, 'T4-0003', '2027-03-12', '2027-03-14', 'confirmada'),
  (9, 'T4-0004', '2027-03-13', '2027-03-15', 'confirmada');

-- @@S T2 pasa: T4-0004 llega el 13, el mismo día en que se desocupa la habitación
INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche)
SELECT r.id_reserva, 1, t.id_tarifa, t.precio_noche FROM reserva r
JOIN tarifa t ON t.id_hostal = 1 AND t.id_tipo = 1 AND t.id_temporada = 2 WHERE r.codigo_reserva = 'T4-0004';

-- @@S T2 falla: T4-0003 (12 al 14) se cruza en la misma habitación
-- @@ERROR
INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche)
SELECT r.id_reserva, 1, t.id_tarifa, t.precio_noche FROM reserva r
JOIN tarifa t ON t.id_hostal = 1 AND t.id_tipo = 1 AND t.id_temporada = 2 WHERE r.codigo_reserva = 'T4-0003';

-- @@S T2 falla: adelantar la llegada de T4-0004 al 12 también crearía un cruce
-- @@ERROR
UPDATE reserva SET fecha_checkin = '2027-03-12' WHERE codigo_reserva = 'T4-0004';

-- @@S T2 falla: T4-0003 toma la habitación 102 (pasa) y luego intenta cambiarse a la 101
INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche)
SELECT r.id_reserva, 2, t.id_tarifa, t.precio_noche FROM reserva r
JOIN tarifa t ON t.id_hostal = 1 AND t.id_tipo = 2 AND t.id_temporada = 2 WHERE r.codigo_reserva = 'T4-0003';
-- @@ERROR
UPDATE detalle_reserva SET id_habitacion = 1
WHERE id_reserva = (SELECT id_reserva FROM reserva WHERE codigo_reserva = 'T4-0003');

-- @@S Estado final: la habitación 101 (id 1) no tiene cruces en marzo
SELECT r.codigo_reserva, d.id_habitacion, r.fecha_checkin, r.fecha_checkout
FROM reserva r JOIN detalle_reserva d ON d.id_reserva = r.id_reserva
WHERE r.codigo_reserva LIKE 'T4-%' ORDER BY d.id_habitacion, r.fecha_checkin;
