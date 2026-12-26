# ABD · Tarea 4 · Semana 5: sentencias SQL, funciones y triggers

Código de la tarea sobre el sistema **S07 · Reservas de hostales y catálogo de experiencias**.
Todos los datos son ficticios.

## Contenido

| Archivo | Qué hace | Evidencia |
|---|---|---|
| `scripts/00_base_hostales.sql` | Crea la base con datos ficticios | |
| `scripts/01_sentencias.sql` | Ocho sentencias SQL | `salidas/E1.txt` |
| `scripts/02_funciones.sql` | Dos funciones y sus pruebas | `salidas/E2.txt`, `E3.txt` |
| `scripts/03_triggers.sql` | Triggers de auditoría y de integridad | `salidas/E4.txt`, `E5.txt` |
| `scripts/04_medicion.sql` | Mide el costo del trigger de auditoría | `salidas/TIEMPOS.txt` |
| `scripts/05_ia_postgresql.sql` | Prueba y corrección del trigger propuesto por la IA | `salidas/E6_postgresql.txt` |
| `scripts/06_ia_mariadb.sql` | El mismo caso en MariaDB | `salidas/E6_mariadb.txt` |
| `scripts/ejecutar_tarea4.py` | Ejecuta todo y guarda las salidas | |

## Cómo ejecutarlo

Se probó con MariaDB 10.5.29 y PostgreSQL 16.15, en los puertos locales 13307 y 15432.

```
pip install pymysql pg8000
python scripts/ejecutar_tarea4.py todo
```

El programa pide la clave por teclado o la lee de la variable `ABD_CLAVE`.
Trabaja en la base `hostales_t4`, que borra y vuelve a crear.

**No ejecutes `00_base_hostales.sql` por separado si ya tienes una base `hostales`: la borra y la crea de nuevo.**
El programa redirige ese script a `hostales_t4`.

## Uso de IA

Los scripts se escribieron y ejecutaron con Claude Code. El detalle está en la bitácora del informe.
