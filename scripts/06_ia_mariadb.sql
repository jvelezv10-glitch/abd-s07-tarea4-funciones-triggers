-- Tarea 4 · Parte D: el mismo caso en MariaDB 10.5 (MV2), el SGBD de S07
CREATE TABLE ventas (id INT PRIMARY KEY, monto DECIMAL(10,2) NOT NULL);
INSERT INTO ventas VALUES (1, 100), (2, 200);

-- @@S 1. La idea de la IA en MariaDB: el trigger se crea, pero no puede modificar su propia tabla
CREATE TRIGGER trg_ventas_ins BEFORE INSERT ON ventas FOR EACH ROW
  UPDATE ventas SET monto = NEW.monto WHERE id = NEW.id;
-- @@ERROR
INSERT INTO ventas VALUES (3, 300);
DROP TRIGGER trg_ventas_ins;

-- @@S 2. Equivalente correcto: ON DUPLICATE KEY UPDATE (clave existente 1 y clave nueva 3)
INSERT INTO ventas VALUES (1, 175) ON DUPLICATE KEY UPDATE monto = VALUES(monto);
INSERT INTO ventas VALUES (3, 300) ON DUPLICATE KEY UPDATE monto = VALUES(monto);
SELECT * FROM ventas ORDER BY id;

-- @@S 3. Aplicado a S07: fijar la tarifa de un hostal, exista o no (UNIQUE hostal, tipo, temporada)
SELECT COUNT(*) AS tarifas_antes FROM tarifa;
INSERT INTO tarifa (id_hostal, id_tipo, id_temporada, precio_noche) VALUES (1, 1, 2, 27.50)
ON DUPLICATE KEY UPDATE precio_noche = VALUES(precio_noche);
INSERT INTO tarifa (id_hostal, id_tipo, id_temporada, precio_noche) VALUES (1, 1, 3, 32.00)
ON DUPLICATE KEY UPDATE precio_noche = VALUES(precio_noche);
SELECT COUNT(*) AS tarifas_despues FROM tarifa;
SELECT id_hostal, id_tipo, id_temporada, precio_noche FROM tarifa
WHERE id_hostal = 1 AND id_tipo = 1 ORDER BY id_temporada;
