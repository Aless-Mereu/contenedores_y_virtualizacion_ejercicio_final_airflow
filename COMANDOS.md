# Comandos y resultados

Registra los comandos principales en orden. Incluye la ejecución del DAG, la
consulta a PostgreSQL, la prueba de persistencia, la construcción de la imagen
y la comprobación del Deployment. No pegues contraseñas ni tokens.


| Fase | Comando o acción | Qué quería comprobar | Resultado observado |
|---|---|---|---|
| 2 | `docker info --format "{{.ServerVersion}}"` | Docker está listo | Devuelve la versión (28.5.1) |
| 2 | `docker compose config -q` | La sintaxis del compose es válida | Sin salida: válido |
| 2 | `docker compose up -d` y `docker compose ps` | Que los contenedores arrancan | `postgres` (healthy) y `airflow` en Up |
| 2 | `docker compose logs --tail=100 airflow` | El arranque no da errores ni pide credenciales | Solo mensajes de migración y creación de tablas de Airflow |
| 2 | Trigger del DAG `etl_productos` en http://localhost:8082 | La ETL corre de principio a fin | `extraer` y `transformar` OK, `cargar` falla con `Connection refused` a `localhost:5432` (`evidencias/01-fallo-dag.png`, `02-fallo-log.png`) |
| 2 | `docker compose exec postgres psql -U airflow -d datos -c "SELECT count(*) FROM productos;"` | Si se cargó algo | `relation "productos" does not exist`: no se cargó nada (`evidencias/03-tabla-no-existe.png`) |
| 3 | Editar `docker-compose.yml` (`ETL_DB_HOST: postgres`) y borrar `ETL_DB_HOST` de `.env.example` y `.env` | Corregir la causa del fallo | Cambios aplicados |
| 3 | `docker compose config -q` | El compose sigue siendo válido | Sin salida: válido |
| 3 | `docker compose up -d` | Recrear `airflow` con la variable nueva | `airflow` recreado |
| 3 | `docker compose exec airflow printenv ETL_DB_HOST` | El contenedor ve el valor correcto | `postgres` |
| 3 | Trigger de `etl_productos` | Que ahora `cargar` funciona | Las 3 tareas en verde (`evidencias/04-dag-ok.png`) |
| 3 | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Resultado de la ETL | 3 filas: TECLADO 24.20, RATON 12.10, PANTALLA 121.00 (`evidencias/05-resultado-sql.png`) |
| 4 | `docker compose exec postgres psql -U airflow -d datos -c "SELECT count(*) FROM productos;"` | Contar filas antes de parar | 3 |
| 4 | `docker compose down` y `docker compose up -d` (sin `-v`) | Recrear los contenedores conservando el volumen | Contenedores recreados; `postgres` pasa a `healthy` |
| 4 | `docker compose exec postgres psql -U airflow -d datos -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"` | Los datos siguen tras recrear los contenedores | Las mismas 3 filas (`evidencias/06-persistencia.png`) |
| 5 | `docker build -t airflow-etl:1.0 .` | Construir la imagen con el DAG y el CSV | Imagen `airflow-etl:1.0` creada |
| 5 | `docker images airflow-etl` | Que la imagen existe con la etiqueta `1.0` | `airflow-etl:1.0` listada |
| 5 | `docker run --rm --entrypoint ls airflow-etl:1.0 -l /opt/airflow/dags /opt/airflow/data` | El DAG y el CSV están dentro de la imagen | `etl_productos.py` y `productos.csv` en sus rutas (`evidencias/07-imagen-contenido.png`) |
| 6 | `docker compose down` | Liberar memoria antes de Minikube | Contenedores detenidos, volumen conservado |
| 6 | `minikube start --driver=docker` y `kubectl get nodes` | Que el clúster local funciona | Nodo `minikube` en `Ready` (Kubernetes v1.37.0) |
| 6 | `minikube image load airflow-etl:1.0` | Poner la imagen local dentro del clúster | Imagen cargada |
| 6 | `kubectl apply -f k8s/airflow-deployment.yaml` | Crear el Deployment | `deployment.apps/airflow-etl created` |
| 6 | `kubectl rollout status deployment/airflow-etl --timeout=300s` y `kubectl get pods` | Que el pod arranca y pasa la sonda de readiness | Rollout correcto; pod `1/1 Running`, 0 reinicios (`evidencias/09-pod-running.png`) |
| 6 | `kubectl port-forward deployment/airflow-etl 8083:8080` | Acceder a la interfaz de Airflow | UI en http://localhost:8083 con el DAG `etl_productos` listado, sin ejecutarlo (`evidencias/08-minikube-ui.png`) |
| 6 | `kubectl exec deployment/airflow-etl -- printenv` (filtrando `ETL_DB`) y log de la tarea `cargar` | Qué pasa si se lanza el DAG en Minikube (prueba no prevista; la ETL solo corre en Compose) | Sin variables `ETL_DB_*`; `cargar` falla con `KeyError: 'ETL_DB_HOST'`, comportamiento esperado (ver `FALLOS.md`) |
| 6 | `kubectl delete -f k8s/airflow-deployment.yaml` y `kubectl get pods` | Retirar el Deployment | Deployment eliminado; sin pods |