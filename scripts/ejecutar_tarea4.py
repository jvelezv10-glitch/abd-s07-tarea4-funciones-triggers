"""Tarea 4 de ABD · S07. Ejecuta los scripts 00 a 06 y guarda cada evidencia en ../salidas/E*.txt.

Uso:  python ejecutar_tarea4.py [todo | pruebas | medicion | postgresql]
Necesita MV2-MariaDB (puerto 13307) y, para la Parte D, MV4-PostgreSQL (puerto 15432).
La clave del laboratorio se lee de la variable ABD_CLAVE o se pide por teclado: no va en el código.
Trabaja en la base hostales_t4 (la borra y la crea); la base hostales del proyecto no se toca.
"""
import getpass
import os
import pathlib
import re
import statistics
import sys
import threading
import time

import pg8000.dbapi
import pymysql

sys.stdout.reconfigure(encoding="utf-8")
AQUI = pathlib.Path(__file__).resolve().parent
SALIDAS = AQUI.parent / "salidas"
BASE_SQL = AQUI / "00_base_hostales.sql"
DB = "hostales_t4"
USUARIO = os.environ.get("ABD_USUARIO", "admin")
CLAVE = os.environ.get("ABD_CLAVE") or getpass.getpass("Clave del laboratorio: ")
LOGS = {}


def log(ev, texto=""):
    LOGS.setdefault(ev, []).append(texto)


def maria(db=DB):
    c = pymysql.connect(host="127.0.0.1", port=13307, user=USUARIO, password=CLAVE, database=db,
                        charset="utf8mb4", autocommit=True)
    with c.cursor() as k:
        k.execute("SET time_zone = '-05:00'")
    return c


def postgres():
    c = pg8000.dbapi.connect(host="127.0.0.1", port=15432, user=USUARIO, password=CLAVE, database="abd_pruebas")
    c.autocommit = True
    return c


def partir(texto):
    """Sentencias del script (respeta DELIMITER y $$ de PostgreSQL) con sus marcas -- @@."""
    out, buf, delim, marcas = [], [], ";", []
    for linea in texto.splitlines():
        s = linea.strip()
        if s.startswith("-- @@"):
            marcas.append(s[5:].partition(" "))
            continue
        if s.upper().startswith("DELIMITER "):
            delim = s.split()[1]
            continue
        if not buf and (not s or s.startswith("--")):
            continue
        buf.append(linea)
        abierto = delim == ";" and "\n".join(buf).count("$$") % 2
        if s.endswith(delim) and not abierto:
            out.append(("\n".join(buf).rstrip()[:-len(delim)].strip(), marcas))
            buf, marcas = [], []
    return out


def tabla(cur):
    cols = [d[0] for d in cur.description]
    filas = [["NULL" if v is None else str(v) for v in f] for f in cur.fetchall()]
    w = [max([len(c)] + [len(f[i]) for f in filas]) for i, c in enumerate(cols)]
    fila = lambda f: "| " + " | ".join(v.ljust(a) for v, a in zip(f, w)) + " |"
    raya = "+" + "+".join("-" * (a + 2) for a in w) + "+"
    return "\n".join([raya, fila(cols), raya] + [fila(f) for f in filas] + [raya, f"{len(filas)} fila(s)"])


def error(e):
    if isinstance(e, pymysql.MySQLError):
        return f"ERROR {e.args[0]}: {e.args[1]}"
    d = e.args[0]
    return f"ERROR {d['C']}: {d['M']}" if isinstance(d, dict) else f"ERROR: {d}"


def correr(con, ruta, ev, eco=True):
    fallos = (pymysql.MySQLError, pg8000.dbapi.Error)
    for st, marcas in partir(pathlib.Path(ruta).read_text(encoding="utf-8")):
        espera = False
        for k, _, v in marcas:
            if k == "E":
                ev = v
            elif k == "S":
                log(ev, f"\n### {v}")
            elif k == "ERROR":
                espera = True
        if eco:
            log(ev, "> " + st.replace("\n", "\n  ") + ";")
        cur = con.cursor()
        try:
            cur.execute(st)
            if espera:
                raise SystemExit(f"Se esperaba un error y no ocurrió: {st[:100]}")
            if eco:
                log(ev, tabla(cur) if cur.description else f"OK, {max(cur.rowcount, 0)} fila(s) afectada(s)")
        except fallos as e:
            if not espera:
                raise
            log(ev, error(e) + "   <- error esperado")
        finally:
            cur.close()


def cargar_base():
    sql = BASE_SQL.read_text(encoding="utf-8")
    sql, n = re.subn(r"(?m)^(DROP DATABASE IF EXISTS|CREATE DATABASE|USE) hostales\b", rf"\1 {DB}", sql)
    if n != 3 or re.search(r"(?i)\b(database|use)\s+hostales\b", re.sub(r"--.*", "", sql)):
        raise SystemExit("La base del proyecto cambió: no se pudo redirigir a " + DB)
    con = maria(None)
    for st, _ in partir(sql):
        with con.cursor() as k:
            k.execute(st)
            while k.nextset():
                pass
    return con


def huella():
    """Conteos de la base real, para comprobar que no se tocó."""
    try:
        con = maria("hostales")
    except pymysql.err.OperationalError:  # en otra máquina puede no existir
        return {}
    with con.cursor() as k:
        k.execute("SHOW FULL TABLES WHERE Table_type = 'BASE TABLE'")
        r = {}
        for (t, _) in k.fetchall():
            k.execute(f"SELECT COUNT(*) FROM `{t}`")
            r[t] = k.fetchone()[0]
    con.close()
    return r


def concurrencia():
    """Dos recepcionistas reservan a la vez la habitación 3 para las mismas noches."""
    a, b = maria(), maria()
    ka, kb = a.cursor(), b.cursor()
    ka.execute("INSERT INTO reserva (id_huesped, codigo_reserva, fecha_checkin, fecha_checkout, estado) VALUES "
               "(10,'T4-A','2027-03-25','2027-03-27','confirmada'),(11,'T4-B','2027-03-25','2027-03-27','confirmada')")
    ins = ("INSERT INTO detalle_reserva (id_reserva, id_habitacion, id_tarifa, precio_noche) "
           "SELECT id_reserva, 3, 6, 44.20 FROM reserva WHERE codigo_reserva = '{}'")
    log("E5", "\n### T2 con dos sesiones a la vez: A y B quieren la habitación 3 del 25 al 27 de marzo")
    ka.execute("START TRANSACTION")
    kb.execute("START TRANSACTION")
    kb.execute("SELECT COUNT(*) FROM detalle_reserva")  # B fija su foto antes de que A confirme
    ka.execute(ins.format("T4-A"))
    log("E5", "Sesión A > START TRANSACTION; INSERT del detalle de T4-A: OK, 1 fila(s) (sin confirmar)")
    res = {}

    def sesion_b():
        t = time.perf_counter()
        try:
            kb.execute(ins.format("T4-B"))
            res["r"] = "OK (¡doble reserva!)"
        except pymysql.MySQLError as e:
            res["r"] = error(e)
        res["t"] = time.perf_counter() - t

    h = threading.Thread(target=sesion_b)
    h.start()
    time.sleep(1)
    espera = h.is_alive()
    log("E5", f"Sesión B > START TRANSACTION; INSERT del detalle de T4-B: {'queda esperando el bloqueo de A' if espera else 'no esperó'}")
    ka.execute("COMMIT")
    log("E5", "Sesión A > COMMIT")
    h.join()
    kb.execute("ROLLBACK")
    log("E5", f"Sesión B < tras esperar {res['t']:.1f} s: {res['r']}")
    if not espera or "Traslape" not in res["r"]:
        raise SystemExit("La prueba de concurrencia no dio lo esperado")
    a.close(), b.close()


def pruebas():
    antes = huella()
    cargar_base()
    con = maria()
    with con.cursor() as k:
        k.execute("SELECT VERSION(), DATABASE()")
        log("E1", "MariaDB %s · base %s" % k.fetchone())
        # ¿Los datos de partida ya cumplen la regla del traslape?
        k.execute("SELECT COUNT(*) FROM detalle_reserva a JOIN detalle_reserva b ON a.id_habitacion = b.id_habitacion "
                  "AND a.id_reserva < b.id_reserva JOIN reserva x ON x.id_reserva = a.id_reserva JOIN reserva y ON "
                  "y.id_reserva = b.id_reserva WHERE x.estado <> 'cancelada' AND y.estado <> 'cancelada' AND "
                  "x.fecha_checkin < y.fecha_checkout AND x.fecha_checkout > y.fecha_checkin")
        log("PREPARACION", f"cruces en los datos de partida: {k.fetchone()[0]}")
    correr(con, AQUI / "01_sentencias.sql", "E1")
    correr(con, AQUI / "02_funciones.sql", "PREPARACION")
    correr(con, AQUI / "03_triggers.sql", "PREPARACION")
    concurrencia()
    log("E6_mariadb", "\n##### MariaDB (MV2)")
    correr(con, AQUI / "06_ia_mariadb.sql", "E6_mariadb")
    correr(con, AQUI / "04_medicion.sql", "PREPARACION")
    log("PREPARACION", f"base hostales intacta: {antes == huella()}")


def postgresql():
    con = postgres()
    k = con.cursor()
    k.execute("SHOW server_version")
    log("E6_postgresql", f"##### PostgreSQL {k.fetchone()[0]} (MV4)")
    correr(con, AQUI / "05_ia_postgresql.sql", "E6_postgresql")


TRG = "trg_aud_reserva_ai"


def medicion(reps=5):
    con = maria()
    k = con.cursor()
    k.execute(f"SHOW CREATE TRIGGER {TRG}")
    crear = k.fetchone()[2]
    k.execute("SELECT COALESCE(MAX(id_auditoria), 0) FROM auditoria_reserva")
    tope = k.fetchone()[0]
    k.execute("DELETE FROM medicion")
    puesto = True
    try:
        for modo in ("masivo", "fila a fila"):
            for rep in range(reps + 1):
                orden = (0, 1) if rep % 2 else (1, 0)  # alterna el orden para repartir la deriva
                for con_trg in orden:
                    if con_trg and not puesto:
                        k.execute(crear)
                    elif not con_trg and puesto:
                        k.execute(f"DROP TRIGGER {TRG}")
                    puesto = bool(con_trg)
                    k.execute("CALL sp_medir(%s, %s, %s)", (modo, con_trg, rep))
                    k.execute("SELECT COUNT(*) FROM auditoria_reserva WHERE id_auditoria > %s", (tope,))
                    aud = k.fetchone()[0]
                    k.execute("SELECT COUNT(*) FROM reserva WHERE codigo_reserva LIKE 'MED-%%'")
                    if (k.fetchone()[0], aud) != (10000, 10000 * con_trg):
                        raise SystemExit("Conteo inesperado en la medición")
                    k.execute("DELETE FROM reserva WHERE codigo_reserva LIKE 'MED-%%'")
                    k.execute("DELETE FROM auditoria_reserva WHERE id_auditoria > %s", (tope,))
    finally:
        if not puesto:
            k.execute(crear)
    log("TIEMPOS", "Insertar 10 000 reservas, en ms (la repetición 0 es calentamiento y no se cuenta)")
    for modo in ("masivo", "fila a fila"):
        medias = {}
        for con_trg in (0, 1):
            k.execute("SELECT ms FROM medicion WHERE modo=%s AND con_trigger=%s AND repeticion>0 ORDER BY repeticion",
                      (modo, con_trg))
            v = [float(x[0]) for x in k.fetchall()]
            medias[con_trg] = statistics.mean(v)
            log("TIEMPOS", f"{modo};{'con' if con_trg else 'sin'};" + ";".join(f"{x:.1f}" for x in v)
                + f";media={statistics.mean(v):.1f};desv={statistics.stdev(v):.1f}")
        d = medias[1] - medias[0]
        log("TIEMPOS", f"{modo}: +{d:.1f} ms, +{100 * d / medias[0]:.1f} %, {d / 10:.1f} µs por fila, x{medias[1] / medias[0]:.2f}")


if __name__ == "__main__":
    que = sys.argv[1] if len(sys.argv) > 1 else "todo"
    SALIDAS.mkdir(exist_ok=True)
    try:
        for nombre, f in (("pruebas", pruebas), ("postgresql", postgresql), ("medicion", medicion)):
            if que in ("todo", nombre):
                f()
    finally:
        for ev, lineas in LOGS.items():
            (SALIDAS / f"{ev}.txt").write_text("\n".join(lineas).strip() + "\n", encoding="utf-8")
    print("Listo:", ", ".join(sorted(LOGS)))
