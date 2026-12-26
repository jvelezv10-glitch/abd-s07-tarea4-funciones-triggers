-- Tarea 4 · Parte D: el trigger propuesto por la IA, probado en PostgreSQL 16 (MV4)
DROP SCHEMA IF EXISTS tarea4 CASCADE;
CREATE SCHEMA tarea4;
SET search_path = tarea4;
CREATE TABLE ventas (id INT PRIMARY KEY, monto NUMERIC(10,2) NOT NULL);
INSERT INTO ventas VALUES (1, 100), (2, 200);

-- @@S 0. La IA acierta en esto: INSTEAD OF no se permite sobre una tabla
CREATE FUNCTION f_nada() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END $$;
-- @@ERROR
CREATE TRIGGER trg_nada INSTEAD OF INSERT ON ventas FOR EACH ROW EXECUTE FUNCTION f_nada();

-- @@S 1. Trigger de la IA, copiado sin cambios
CREATE OR REPLACE FUNCTION ventas_ins_a_upd() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN UPDATE ventas SET monto = NEW.monto WHERE id = NEW.id; RETURN NULL; -- cancela el INSERT original
END $$;
CREATE TRIGGER trg_ventas_ins BEFORE INSERT ON ventas FOR EACH ROW EXECUTE FUNCTION ventas_ins_a_upd();
SELECT COUNT(*) AS filas_antes FROM ventas;

-- @@S 2. Clave existente (id 1): se actualiza
INSERT INTO ventas VALUES (1, 150);
SELECT * FROM ventas ORDER BY id;

-- @@S 3. Clave nueva (id 3): no hay error, pero la fila se pierde
INSERT INTO ventas VALUES (3, 300);
SELECT COUNT(*) AS filas_despues, COUNT(*) FILTER (WHERE id = 3) AS filas_con_id_3 FROM ventas;

-- @@S 4. Corrección sin trigger: INSERT ... ON CONFLICT
DROP TRIGGER trg_ventas_ins ON ventas;
INSERT INTO ventas VALUES (1, 175) ON CONFLICT (id) DO UPDATE SET monto = EXCLUDED.monto;
INSERT INTO ventas VALUES (3, 300) ON CONFLICT (id) DO UPDATE SET monto = EXCLUDED.monto;
SELECT * FROM ventas ORDER BY id;
SELECT COUNT(*) AS filas_finales FROM ventas;
