-- Tarea 4 · S07 · Parte C: costo del trigger de auditoría al insertar 10 000 reservas (MariaDB 10.5, MV2)
CREATE TABLE medicion (
  modo         VARCHAR(12)  NOT NULL,
  con_trigger  BOOLEAN      NOT NULL,
  repeticion   INT          NOT NULL COMMENT '0 = calentamiento, no se cuenta',
  ms           DECIMAL(12,3) NOT NULL,
  PRIMARY KEY (modo, con_trigger, repeticion)
);

DELIMITER $$
CREATE PROCEDURE sp_medir(IN p_modo VARCHAR(12), IN p_con BOOLEAN, IN p_rep INT)
MODIFIES SQL DATA
BEGIN
  DECLARE t0, t1 DATETIME(6);
  DECLARE i INT DEFAULT 1;
  SET t0 = SYSDATE(6);           -- SYSDATE() avanza dentro del procedimiento; NOW() no
  START TRANSACTION;
  IF p_modo = 'masivo' THEN      -- una sola sentencia para las 10 000 filas
    INSERT INTO reserva (id_huesped, codigo_reserva, fecha_checkin, fecha_checkout, total)
    SELECT 1 + n % 40, CONCAT('MED-', n), '2027-04-01', '2027-04-03', 80 FROM aux_numeros;
  ELSE                           -- 10 000 sentencias INSERT, una por reserva
    WHILE i <= 10000 DO
      INSERT INTO reserva (id_huesped, codigo_reserva, fecha_checkin, fecha_checkout, total)
      VALUES (1 + i % 40, CONCAT('MED-', i), '2027-04-01', '2027-04-03', 80);
      SET i = i + 1;
    END WHILE;
  END IF;
  COMMIT;
  SET t1 = SYSDATE(6);
  INSERT INTO medicion VALUES (p_modo, p_con, p_rep, TIMESTAMPDIFF(MICROSECOND, t0, t1) / 1000);
END$$
DELIMITER ;
