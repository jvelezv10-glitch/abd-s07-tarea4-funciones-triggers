-- ======================================================================
-- S04_hostales_base.sql · MySQL 8.0 (MV3) y MariaDB 10.5 (MV2)
-- Base común de los cuadernos S01–S06 adaptada al Proyecto S07 (datos ficticios).
-- Es la misma base de la versión PostgreSQL, escrita en el dialecto de MySQL/MariaDB
-- y basada en S07_Hostales_crear_BD.sql del proyecto. Es repetible.
--
--   mysql -h 127.0.0.1 -u hostales_dba -p --default-character-set=utf8mb4 --table < S04_hostales_base.sql
-- ======================================================================

-- 1. Borra y crea la base (repetible) ---------------------------------
DROP DATABASE IF EXISTS hostales;
CREATE DATABASE hostales CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE hostales;
SET time_zone = '-05:00';

-- Tabla auxiliar: números del 1 al 10 000 (MySQL no tiene generate_series)
CREATE TABLE aux_numeros (n INT PRIMARY KEY) COMMENT = 'Auxiliar: números 1..10000 para generar datos';
INSERT INTO aux_numeros (n)
SELECT 1 + a.d + 10 * b.d + 100 * c.d + 1000 * e.d
FROM (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
      UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) a
CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
      UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) b
CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
      UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) c
CROSS JOIN (SELECT 0 d UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
      UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9) e;

-- 2. Tablas ------------------------------------------------------------
CREATE TABLE hostal (
  id_hostal  INT AUTO_INCREMENT PRIMARY KEY,
  ruc        CHAR(13)     NOT NULL,
  nombre     VARCHAR(100) NOT NULL,
  direccion  VARCHAR(150) NOT NULL,
  ciudad     VARCHAR(60)  NOT NULL,
  telefono   VARCHAR(15),
  email      VARCHAR(100),
  estrellas  TINYINT      NOT NULL DEFAULT 1,
  CONSTRAINT uq_hostal_ruc UNIQUE (ruc),
  CONSTRAINT ck_hostal_ruc CHECK (ruc REGEXP '^[0-9]{10}001$'),
  CONSTRAINT ck_hostal_estrellas CHECK (estrellas BETWEEN 1 AND 5)
) ENGINE = InnoDB COMMENT = 'Establecimientos de hospedaje registrados en la plataforma';

CREATE TABLE tipo_habitacion (
  id_tipo        INT AUTO_INCREMENT PRIMARY KEY,
  nombre         VARCHAR(40)  NOT NULL,
  descripcion    VARCHAR(150),
  capacidad_max  TINYINT      NOT NULL,
  num_camas      TINYINT      NOT NULL,
  CONSTRAINT uq_tipo_nombre UNIQUE (nombre),
  CONSTRAINT ck_tipo_capacidad CHECK (capacidad_max > 0),
  CONSTRAINT ck_tipo_camas CHECK (num_camas > 0)
) ENGINE = InnoDB;

CREATE TABLE temporada (
  id_temporada  INT AUTO_INCREMENT PRIMARY KEY,
  nombre        VARCHAR(40) NOT NULL,
  fecha_inicio  DATE        NOT NULL,
  fecha_fin     DATE        NOT NULL,
  descripcion   VARCHAR(150),
  CONSTRAINT ck_temporada_fechas CHECK (fecha_fin >= fecha_inicio)
) ENGINE = InnoDB;

CREATE TABLE habitacion (
  id_habitacion  INT AUTO_INCREMENT PRIMARY KEY,
  id_hostal      INT         NOT NULL,
  id_tipo        INT         NOT NULL,
  numero         VARCHAR(10) NOT NULL,
  piso           TINYINT     NOT NULL DEFAULT 1,
  estado         ENUM('disponible', 'ocupada', 'mantenimiento') NOT NULL DEFAULT 'disponible',
  CONSTRAINT uq_habitacion_numero UNIQUE (id_hostal, numero),
  CONSTRAINT fk_habitacion_hostal FOREIGN KEY (id_hostal) REFERENCES hostal (id_hostal) ON UPDATE CASCADE,
  CONSTRAINT fk_habitacion_tipo FOREIGN KEY (id_tipo) REFERENCES tipo_habitacion (id_tipo) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Habitaciones de cada hostal y su estado operativo';

CREATE TABLE tarifa (
  id_tarifa     INT AUTO_INCREMENT PRIMARY KEY,
  id_hostal     INT           NOT NULL,
  id_tipo       INT           NOT NULL,
  id_temporada  INT           NOT NULL,
  precio_noche  DECIMAL(10,2) NOT NULL,
  moneda        CHAR(3)       NOT NULL DEFAULT 'USD',
  vigente       BOOLEAN       NOT NULL DEFAULT TRUE,
  CONSTRAINT uq_tarifa UNIQUE (id_hostal, id_tipo, id_temporada),
  CONSTRAINT ck_tarifa_precio CHECK (precio_noche > 0),
  CONSTRAINT fk_tarifa_hostal FOREIGN KEY (id_hostal) REFERENCES hostal (id_hostal) ON UPDATE CASCADE,
  CONSTRAINT fk_tarifa_tipo FOREIGN KEY (id_tipo) REFERENCES tipo_habitacion (id_tipo) ON UPDATE CASCADE,
  CONSTRAINT fk_tarifa_temporada FOREIGN KEY (id_temporada) REFERENCES temporada (id_temporada) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Precio por noche según hostal, tipo de habitación y temporada';

CREATE TABLE huesped (
  id_huesped         INT AUTO_INCREMENT PRIMARY KEY,
  tipo_documento     ENUM('cédula', 'pasaporte') NOT NULL,
  num_documento      VARCHAR(20)  NOT NULL COMMENT 'Cédula o pasaporte ficticio; dato personal protegido por la LOPDP',
  pasaporte_cifrado  VARBINARY(255) COMMENT 'AES_ENCRYPT; la clave nunca se guarda en la base',
  nombres            VARCHAR(80)  NOT NULL,
  apellidos          VARCHAR(80)  NOT NULL,
  nacionalidad       VARCHAR(50)  NOT NULL,
  fecha_nacimiento   DATE,
  telefono           VARCHAR(15),
  email              VARCHAR(100),
  CONSTRAINT uq_huesped_documento UNIQUE (num_documento)
) ENGINE = InnoDB COMMENT = 'Huéspedes (personas ficticias: documentos que empiezan con 99)';

CREATE TABLE reserva (
  id_reserva      INT AUTO_INCREMENT PRIMARY KEY,
  id_huesped      INT           NOT NULL,
  codigo_reserva  VARCHAR(12)   NOT NULL,
  fecha_reserva   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_checkin   DATE          NOT NULL,
  fecha_checkout  DATE          NOT NULL,
  num_huespedes   INT           NOT NULL DEFAULT 1,
  estado          ENUM('pendiente', 'confirmada', 'cancelada', 'finalizada') NOT NULL DEFAULT 'pendiente',
  total           DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT 'Desnormalización controlada: en la Semana 5 la mantiene un trigger',
  CONSTRAINT uq_reserva_codigo UNIQUE (codigo_reserva),
  CONSTRAINT ck_reserva_fechas CHECK (fecha_checkout > fecha_checkin),
  CONSTRAINT ck_reserva_huespedes CHECK (num_huespedes > 0),
  CONSTRAINT fk_reserva_huesped FOREIGN KEY (id_huesped) REFERENCES huesped (id_huesped) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Reserva de hospedaje; el total sale de habitaciones y experiencias';

CREATE TABLE detalle_reserva (
  id_detalle     INT AUTO_INCREMENT PRIMARY KEY,
  id_reserva     INT           NOT NULL,
  id_habitacion  INT           NOT NULL,
  id_tarifa      INT           NOT NULL,
  precio_noche   DECIMAL(10,2) NOT NULL COMMENT 'Precio histórico al momento de reservar',
  CONSTRAINT uq_detalle UNIQUE (id_reserva, id_habitacion),
  CONSTRAINT ck_detalle_precio CHECK (precio_noche > 0),
  CONSTRAINT fk_detalle_reserva FOREIGN KEY (id_reserva) REFERENCES reserva (id_reserva) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_detalle_habitacion FOREIGN KEY (id_habitacion) REFERENCES habitacion (id_habitacion) ON UPDATE CASCADE,
  CONSTRAINT fk_detalle_tarifa FOREIGN KEY (id_tarifa) REFERENCES tarifa (id_tarifa) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Habitaciones de una reserva con el precio histórico por noche';

CREATE TABLE pago (
  id_pago      INT AUTO_INCREMENT PRIMARY KEY,
  id_reserva   INT           NOT NULL,
  fecha_pago   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  monto        DECIMAL(10,2) NOT NULL,
  metodo_pago  ENUM('efectivo', 'tarjeta', 'transferencia') NOT NULL,
  referencia   VARCHAR(50),
  estado       ENUM('pendiente', 'aprobado', 'rechazado') NOT NULL DEFAULT 'pendiente',
  CONSTRAINT ck_pago_monto CHECK (monto > 0),
  CONSTRAINT fk_pago_reserva FOREIGN KEY (id_reserva) REFERENCES reserva (id_reserva) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Pagos y abonos de cada reserva';

CREATE TABLE operador (
  id_operador   INT AUTO_INCREMENT PRIMARY KEY,
  ruc           CHAR(13)     NOT NULL,
  razon_social  VARCHAR(120) NOT NULL,
  contacto      VARCHAR(100),
  telefono      VARCHAR(15),
  email         VARCHAR(100),
  ciudad        VARCHAR(60)  NOT NULL,
  CONSTRAINT uq_operador_ruc UNIQUE (ruc),
  CONSTRAINT ck_operador_ruc CHECK (ruc REGEXP '^[0-9]{10}001$')
) ENGINE = InnoDB;

CREATE TABLE experiencia (
  id_experiencia  INT AUTO_INCREMENT PRIMARY KEY,
  id_operador     INT           NOT NULL,
  nombre          VARCHAR(120)  NOT NULL,
  categoria       VARCHAR(40)   NOT NULL,
  descripcion     TEXT,
  ubicacion       VARCHAR(120)  NOT NULL,
  duracion_horas  DECIMAL(4,1)  NOT NULL,
  cupo_maximo     INT           NOT NULL,
  precio_persona  DECIMAL(10,2) NOT NULL,
  activa          BOOLEAN       NOT NULL DEFAULT TRUE,
  detalle         JSON          NOT NULL COMMENT 'Documento JSON: incluye, idiomas, dificultad, edad_minima...',
  CONSTRAINT ck_exp_duracion CHECK (duracion_horas > 0),
  CONSTRAINT ck_exp_cupo CHECK (cupo_maximo > 0),
  CONSTRAINT ck_exp_precio CHECK (precio_persona >= 0),
  CONSTRAINT fk_experiencia_operador FOREIGN KEY (id_operador) REFERENCES operador (id_operador) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Catálogo de experiencias; el detalle flexible va en JSON (en la arquitectura final, en MongoDB)';

CREATE TABLE reserva_experiencia (
  id_reserva_exp     INT AUTO_INCREMENT PRIMARY KEY,
  id_reserva         INT           NOT NULL,
  id_experiencia     INT           NOT NULL,
  fecha_experiencia  DATE          NOT NULL,
  num_personas       INT           NOT NULL,
  precio_unitario    DECIMAL(10,2) NOT NULL,
  CONSTRAINT ck_resexp_personas CHECK (num_personas > 0),
  CONSTRAINT ck_resexp_precio CHECK (precio_unitario >= 0),
  CONSTRAINT fk_resexp_reserva FOREIGN KEY (id_reserva) REFERENCES reserva (id_reserva) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT fk_resexp_experiencia FOREIGN KEY (id_experiencia) REFERENCES experiencia (id_experiencia) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Experiencias contratadas dentro de una reserva';

CREATE TABLE resena (
  id_resena     INT AUTO_INCREMENT PRIMARY KEY,
  id_huesped    INT      NOT NULL,
  id_hostal     INT      NOT NULL,
  calificacion  TINYINT  NOT NULL,
  comentario    TEXT,
  fecha_resena  DATE     NOT NULL,
  CONSTRAINT ck_resena_calificacion CHECK (calificacion BETWEEN 1 AND 5),
  CONSTRAINT fk_resena_huesped FOREIGN KEY (id_huesped) REFERENCES huesped (id_huesped) ON UPDATE CASCADE,
  CONSTRAINT fk_resena_hostal FOREIGN KEY (id_hostal) REFERENCES hostal (id_hostal) ON UPDATE CASCADE
) ENGINE = InnoDB COMMENT = 'Calificación de 1 a 5 que deja un huésped sobre un hostal';

CREATE INDEX ix_reserva_fechas ON reserva (fecha_checkin, fecha_checkout);
CREATE INDEX ix_reserva_estado ON reserva (estado);
CREATE INDEX ix_experiencia_categoria ON experiencia (categoria);

-- 3. Datos ficticios (los mismos de la versión PostgreSQL) ----------------
INSERT INTO hostal (ruc, nombre, direccion, ciudad, telefono, email, estrellas) VALUES
  ('1299000001001', 'Hostal Río Quevedo',    'Av. 7 de Octubre y Calle 12', 'Quevedo',             '052750111', 'info@rioquevedo.example',    3),
  ('1799000002001', 'Casa Cacao Hostel',     'Calle Bolívar 210',           'Mindo',               '022390222', 'hola@casacacao.example',     2),
  ('0999000003001', 'Montañita Surf Hostel', 'Calle 10 de Agosto s/n',      'Montañita',           '042060333', 'reservas@surfhostel.example', 2),
  ('1899000004001', 'Cascada Baños Hostal',  'Calle Ambato y Halflants',    'Baños de Agua Santa', '032740444', 'info@cascadabanos.example',  3),
  ('1399000005001', 'Ballena Azul Hostel',   'Malecón Julio Izurieta',      'Puerto López',        '052300555', 'hola@ballenaazul.example',   2);

INSERT INTO tipo_habitacion (nombre, descripcion, capacidad_max, num_camas) VALUES
  ('Simple', 'Una cama de una plaza', 1, 1), ('Doble', 'Dos camas de una plaza', 2, 2),
  ('Matrimonial', 'Una cama de dos plazas', 2, 1), ('Compartida', 'Dormitorio con literas', 6, 6);

INSERT INTO temporada (nombre, fecha_inicio, fecha_fin, descripcion) VALUES
  ('Baja 2026', '2026-05-01', '2026-11-30', 'Temporada de menor demanda'),
  ('Alta 2026', '2026-12-01', '2027-04-30', 'Vacaciones de la Costa y feriados'),
  ('Feriado Carnaval 2027', '2027-02-06', '2027-02-09', 'Carnaval');

INSERT INTO habitacion (id_hostal, id_tipo, numero, piso, estado)
SELECT h.n, t.n, CAST(IF(t.n <= 2, 100, 200) + t.n AS CHAR), IF(t.n <= 2, 1, 2),
       IF(h.n = 5 AND t.n = 4, 'mantenimiento', 'disponible')
FROM aux_numeros h CROSS JOIN aux_numeros t
WHERE h.n <= 5 AND t.n <= 4
ORDER BY h.n, t.n;

INSERT INTO tarifa (id_hostal, id_tipo, id_temporada, precio_noche)
SELECT h.n, t.n, s.n,
       ROUND((ELT(t.n, 18, 28, 32, 12) + 2 * h.n) * IF(s.n = 1, 1.0, 1.3), 2)
FROM aux_numeros h CROSS JOIN aux_numeros t CROSS JOIN aux_numeros s
WHERE h.n <= 5 AND t.n <= 4 AND s.n <= 2
ORDER BY h.n, t.n, s.n;

INSERT INTO tarifa (id_hostal, id_tipo, id_temporada, precio_noche)
SELECT 3, t.n, 3, ROUND((ELT(t.n, 18, 28, 32, 12) + 6) * 1.6, 2)
FROM aux_numeros t WHERE t.n <= 4 ORDER BY t.n;

INSERT INTO huesped (tipo_documento, num_documento, nombres, apellidos, nacionalidad,
                     fecha_nacimiento, telefono, email)
SELECT IF(g % 5 = 0, 'pasaporte', 'cédula'),
       IF(g % 5 = 0, CONCAT('P99', LPAD(g, 6, '0')), CONCAT('99', LPAD(g, 8, '0'))),
       ELT(1 + g % 10, 'Ana','Luis','Rosa','Carlos','María','José','Lucía','Pedro','Elena','Jorge'),
       CONCAT(ELT(1 + (g * 3 + g DIV 10) % 10, 'Zambrano','Cedeño','Macías','Vera','Mora','Loor','Intriago','Alcívar','Bravo','Chávez'),
              ' ',
              ELT(1 + (g * 7 + 3 * (g DIV 10)) % 10, 'Vélez','Mendoza','Ponce','Moreira','García','Torres','Pincay','Solórzano','Muñoz','Castro')),
       IF(g % 5 = 0, ELT(1 + (g DIV 5) % 5, 'Alemana','Estadounidense','Colombiana','Francesa','Peruana'), 'Ecuatoriana'),
       DATE_ADD('1960-01-01', INTERVAL (g * 397) % 15000 DAY),
       CONCAT('0990', LPAD(g, 6, '0')),
       CONCAT('huesped', g, '@example.com')
FROM (SELECT n AS g FROM aux_numeros WHERE n <= 40) x ORDER BY g;

-- Pasaporte cifrado con AES (la clave de prueba viene de fuera de la base)
SET @clave_aes = 'clave_de_prueba_S07';
UPDATE huesped SET pasaporte_cifrado = AES_ENCRYPT(num_documento, @clave_aes) WHERE tipo_documento = 'pasaporte';

INSERT INTO operador (ruc, razon_social, contacto, telefono, email, ciudad) VALUES
  ('1299000101001', 'Aventura Los Ríos S.A.', 'Pedro León',  '0991110001', 'ventas@aventurarios.example',  'Quevedo'),
  ('1799000102001', 'Ruta del Cacao Mindo',   'María Paz',   '0991110002', 'tours@rutacacao.example',      'Mindo'),
  ('1399000103001', 'Pacífico Tours',         'Rafael Pin',  '0991110003', 'info@pacificotours.example',   'Puerto López'),
  ('1899000104001', 'Baños Extremo',          'Diana Silva', '0991110004', 'reservas@banosextremo.example', 'Baños de Agua Santa');

INSERT INTO experiencia (id_operador, nombre, categoria, descripcion, ubicacion, duracion_horas,
                         cupo_maximo, precio_persona, activa, detalle) VALUES
  (1, 'Rafting en el río Quevedo', 'rafting', 'Descenso de rápidos clase II-III con guía', 'Río Quevedo', 3.0, 10, 25.00, TRUE,
   '{"incluye": ["casco", "chaleco", "guía"], "idiomas": ["español"], "dificultad": "media", "edad_minima": 12}'),
  (2, 'Ruta del cacao fino de aroma', 'ruta del cacao', 'Visita a finca y degustación de chocolate', 'Mindo', 2.5, 15, 18.00, TRUE,
   '{"incluye": ["degustación", "guía"], "idiomas": ["español", "inglés"], "dificultad": "baja"}'),
  (2, 'Taller de cocina manabita', 'gastronomía', 'Preparación de platos típicos', 'Mindo', 2.0, 8, 22.00, TRUE,
   '{"incluye": ["ingredientes", "recetario"], "idiomas": ["español"], "dificultad": "baja", "alergenos": ["maní", "mariscos"]}'),
  (3, 'Avistamiento de ballenas jorobadas', 'naturaleza', 'Salida en lancha para observar ballenas', 'Puerto López', 4.0, 20, 35.00, TRUE,
   '{"incluye": ["lancha", "chaleco", "refrigerio"], "idiomas": ["español", "inglés"], "dificultad": "baja", "meses": [6, 7, 8, 9]}'),
  (3, 'Isla de la Plata', 'naturaleza', 'Excursión de día completo con snorkel', 'Puerto López', 7.0, 16, 45.00, TRUE,
   '{"incluye": ["lancha", "almuerzo", "snorkel"], "idiomas": ["español", "inglés", "alemán"], "dificultad": "media"}'),
  (4, 'Canopy en Baños', 'aventura', 'Recorrido en tirolesa sobre el cañón', 'Baños de Agua Santa', 1.5, 12, 20.00, TRUE,
   '{"incluye": ["arnés", "casco"], "idiomas": ["español"], "dificultad": "media", "edad_minima": 10}'),
  (4, 'Puenting en el puente San Francisco', 'aventura', 'Salto pendular desde el puente', 'Baños de Agua Santa', 1.0, 10, 25.00, TRUE,
   '{"incluye": ["arnés", "video"], "idiomas": ["español", "inglés"], "dificultad": "alta", "edad_minima": 18}'),
  (4, 'Tarabita del Pastaza', 'aventura', 'Cruce del río en canastilla', 'Baños de Agua Santa', 0.5, 6, 5.00, FALSE,
   '{"incluye": ["casco"], "idiomas": ["español"], "dificultad": "baja", "nota": "suspendida por mantenimiento"}');

INSERT INTO reserva (id_huesped, codigo_reserva, fecha_reserva, fecha_checkin, fecha_checkout, num_huespedes, estado)
SELECT 1 + (g * 7) % 37, CONCAT('RSV-', LPAD(g, 7, '0')),
       DATE_SUB(ci, INTERVAL 20 DAY), ci, DATE_ADD(ci, INTERVAL 1 + g % 4 DAY), 1 + g % 2,
       CASE WHEN g <= 30 THEN 'finalizada' WHEN g <= 38 THEN 'confirmada'
            WHEN g <= 44 THEN 'pendiente' ELSE 'cancelada' END
FROM (SELECT n AS g,
             CASE WHEN n <= 30 THEN DATE_ADD('2026-06-01', INTERVAL n * 5 DAY)
                  WHEN n <= 38 THEN DATE_ADD('2026-12-05', INTERVAL (n - 31) % 4 DAY)
                  WHEN n <= 44 THEN DATE_ADD('2026-12-15', INTERVAL (n - 39) * 3 DAY)
                  ELSE DATE_ADD('2026-10-01', INTERVAL (n - 45) * 6 DAY) END AS ci
      FROM aux_numeros WHERE n <= 50) x
ORDER BY g;

INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche)
SELECT r.id_reserva, hb.id_habitacion, t.id_tarifa, t.precio_noche
FROM (SELECT id_reserva, fecha_checkin, 1 + (id_reserva * 3) % 19 AS hab FROM reserva
      UNION ALL
      SELECT id_reserva, fecha_checkin, 1 + ((id_reserva * 3) % 19 DIV 4) * 4 + ((id_reserva * 3) % 19 + 1) % 4
      FROM reserva WHERE id_reserva % 10 = 0) r
JOIN habitacion hb ON hb.id_habitacion = r.hab
JOIN tarifa t ON t.id_hostal = hb.id_hostal AND t.id_tipo = hb.id_tipo
             AND t.id_temporada = IF(r.fecha_checkin >= '2026-12-01', 2, 1)
ORDER BY r.id_reserva, hb.id_habitacion;

INSERT INTO reserva_experiencia (id_reserva, id_experiencia, fecha_experiencia, num_personas, precio_unitario)
SELECT r.id_reserva, e.id_experiencia, DATE_ADD(r.fecha_checkin, INTERVAL 1 DAY), r.num_huespedes, e.precio_persona
FROM reserva r JOIN experiencia e ON e.id_experiencia = 1 + r.id_reserva % 7
WHERE r.id_reserva <= 44 AND r.id_reserva % 5 IN (1, 3)
ORDER BY r.id_reserva;

UPDATE reserva r
SET total = COALESCE((SELECT SUM(d.precio_noche) FROM detalle_reserva d WHERE d.id_reserva = r.id_reserva), 0)
            * DATEDIFF(r.fecha_checkout, r.fecha_checkin)
          + COALESCE((SELECT SUM(x.num_personas * x.precio_unitario) FROM reserva_experiencia x
                      WHERE x.id_reserva = r.id_reserva), 0);

INSERT INTO pago (id_reserva, fecha_pago, monto, metodo_pago, referencia, estado)
SELECT id_reserva, fp, monto, metodo, ref, est
FROM (
  SELECT r.id_reserva, CAST(r.fecha_checkin AS DATETIME) AS fp,
         IF(r.id_reserva % 3 = 0, ROUND(r.total / 2, 2), r.total) AS monto,
         ELT(1 + r.id_reserva % 3, 'efectivo', 'tarjeta', 'transferencia') AS metodo,
         CONCAT('TRX-', LPAD(r.id_reserva, 6, '0'), '-1') AS ref, 'aprobado' AS est, 1 AS orden
  FROM reserva r WHERE r.estado = 'finalizada'
  UNION ALL
  SELECT r.id_reserva, CAST(r.fecha_checkout AS DATETIME), r.total - ROUND(r.total / 2, 2), 'tarjeta',
         CONCAT('TRX-', LPAD(r.id_reserva, 6, '0'), '-2'), 'aprobado', 2
  FROM reserva r WHERE r.estado = 'finalizada' AND r.id_reserva % 3 = 0
  UNION ALL
  SELECT r.id_reserva, r.fecha_reserva, ROUND(r.total / 2, 2), 'transferencia',
         CONCAT('ANT-', LPAD(r.id_reserva, 6, '0')), 'aprobado', 1
  FROM reserva r WHERE r.estado = 'confirmada'
  UNION ALL
  SELECT id_reserva, fecha_reserva, 20.00, 'transferencia', 'ANT-000039', 'pendiente', 1 FROM reserva WHERE id_reserva = 39
  UNION ALL
  SELECT id_reserva, fecha_reserva, 30.00, 'tarjeta', 'AUT-000045', 'rechazado', 1 FROM reserva WHERE id_reserva = 45
) p
ORDER BY id_reserva, orden;

INSERT INTO resena (id_huesped, id_hostal, calificacion, comentario, fecha_resena)
SELECT r.id_huesped, hb.id_hostal,
       IF(r.id_reserva % 11 = 0, 2, 3 + r.id_reserva % 3),
       ELT(1 + r.id_reserva % 5, 'Muy limpio y buena atención.', 'Excelente ubicación.', 'El desayuno podría mejorar.',
           'Personal amable y wifi estable.', 'Volvería sin dudar.'),
       DATE_ADD(r.fecha_checkout, INTERVAL 1 DAY)
FROM reserva r
JOIN detalle_reserva d ON d.id_detalle = (SELECT MIN(d2.id_detalle) FROM detalle_reserva d2 WHERE d2.id_reserva = r.id_reserva)
JOIN habitacion hb ON hb.id_habitacion = d.id_habitacion
WHERE r.id_reserva <= 25
ORDER BY r.id_reserva;

-- 4. Vistas del nivel externo ------------------------------------------
CREATE VIEW v_ocupacion_habitaciones AS
SELECT h.nombre AS hostal,
       SUM(hb.estado = 'disponible')    AS disponibles,
       SUM(hb.estado = 'ocupada')       AS ocupadas,
       SUM(hb.estado = 'mantenimiento') AS mantenimiento,
       COUNT(*)                         AS total
FROM hostal h JOIN habitacion hb ON hb.id_hostal = h.id_hostal
GROUP BY h.nombre;

CREATE VIEW v_llegadas AS
SELECT r.fecha_checkin, h.nombre AS hostal, hb.numero AS habitacion,
       CONCAT(hu.apellidos, ', ', hu.nombres) AS huesped, r.codigo_reserva, r.estado, r.num_huespedes
FROM reserva r
JOIN huesped hu        ON hu.id_huesped = r.id_huesped
JOIN detalle_reserva d ON d.id_reserva = r.id_reserva
JOIN habitacion hb     ON hb.id_habitacion = d.id_habitacion
JOIN hostal h          ON h.id_hostal = hb.id_hostal;

-- Procedimiento didáctico del curso: ejecuta una sentencia y muestra 'OK' o el error, sin detener
-- nada (deja el resultado en @resultado). Va en la base porque DROP DATABASE también lo borra.
DROP PROCEDURE IF EXISTS probar;
DELIMITER $$
CREATE PROCEDURE probar(IN p_prueba VARCHAR(120), IN p_sentencia TEXT)
BEGIN
  DECLARE v_estado CHAR(5) DEFAULT '00000';
  DECLARE v_msg TEXT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_estado = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
    SET @resultado = CONCAT('ERROR (', v_estado, '): ', v_msg);
    SELECT p_prueba AS prueba, @resultado AS resultado;
  END;
  SET @probar_sql = p_sentencia;
  PREPARE probar_st FROM @probar_sql;
  EXECUTE probar_st;
  DEALLOCATE PREPARE probar_st;
  SET @resultado = 'OK';
  SELECT p_prueba AS prueba, @resultado AS resultado;
END$$
DELIMITER ;

-- 5. Verificación -------------------------------------------------------
SELECT 'hostal' AS tabla, COUNT(*) AS filas FROM hostal
UNION ALL SELECT 'habitacion', COUNT(*) FROM habitacion
UNION ALL SELECT 'tarifa', COUNT(*) FROM tarifa
UNION ALL SELECT 'huesped', COUNT(*) FROM huesped
UNION ALL SELECT 'reserva', COUNT(*) FROM reserva
UNION ALL SELECT 'detalle_reserva', COUNT(*) FROM detalle_reserva
UNION ALL SELECT 'reserva_experiencia', COUNT(*) FROM reserva_experiencia
UNION ALL SELECT 'pago', COUNT(*) FROM pago
UNION ALL SELECT 'experiencia', COUNT(*) FROM experiencia
UNION ALL SELECT 'resena', COUNT(*) FROM resena;
