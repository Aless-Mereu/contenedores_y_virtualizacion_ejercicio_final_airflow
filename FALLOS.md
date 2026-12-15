# Fallos y diagnóstico

Registra el fallo real que encuentres en la configuración inicial y cualquier
otro problema relevante. Si algo funciona a la primera, documenta esa
comprobación en `COMANDOS.md`; no inventes errores.


| Síntoma | Diagnóstico: comando/log | Causa | Solución aplicada | Verificación |
|---|---|---|---|---|
| La tarea `cargar` del DAG `etl_productos` falla; `extraer` y `transformar` salen en verde | Log de la tarea en la UI: `connection to server at "localhost" (127.0.0.1), port 5432 failed: Connection refused`, en `etl_productos.py` línea 41 (`evidencias/02-fallo-log.png`). `SELECT count(*) FROM productos` da `relation "productos" does not exist` | `ETL_DB_HOST` valía `localhost`: en `docker-compose.yml` como valor por defecto y en `.env.example`, que lo pisaba. Dentro del contenedor `localhost` es el propio Airflow, no PostgreSQL | En `docker-compose.yml`, `ETL_DB_HOST: postgres` fijo (nombre del servicio, que Compose resuelve por DNS). Borrada la línea `ETL_DB_HOST` de `.env.example` y de `.env` | `printenv ETL_DB_HOST` devuelve `postgres`; el DAG termina con las 3 tareas en verde (`evidencias/04-dag-ok.png`) y `SELECT` devuelve 3 filas: TECLADO 24.20, RATON 12.10, PANTALLA 121.00 (`evidencias/05-resultado-sql.png`) |