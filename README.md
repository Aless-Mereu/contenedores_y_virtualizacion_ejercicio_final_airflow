# Entrega final — ETL con Airflow y PostgreSQL

## Alumno y repositorio

- **Nombre:** Alessandro Gracía Mereu
- **URL del repositorio:** https://github.com/Aless-Mereu/contenedores_y_virtualizacion_ejercicio_final_airflow

## Requisitos

- Sistema operativo: Windows 11 Home, con PowerShell.
- Docker 28.5.1 (Docker Desktop) y Docker Compose v2.40.3.
- Minikube v1.39.0 (driver Docker, Kubernetes v1.37.0).
- kubectl v1.34.1. Avisa de que su versión está desfasada respecto al clúster
  (1.37.0), pero todo funcionó correctamente.

## Arrancar el proyecto

1. Copié `.env.example` a `.env` y puse una contraseña local de prueba, sin
   caracteres especiales (`@ : / # %`). `.env` no se sube al repositorio.
2. `docker compose config -q` valida la sintaxis (usé `-q` para no imprimir la
   contraseña).
3. `docker compose up -d` arranca PostgreSQL y Airflow.
4. Airflow queda en http://localhost:8082.
5. Ejecuté el DAG `etl_productos` desde la interfaz.

**Fallo del material inicial.** Al ejecutar el DAG, la tarea `cargar` fallaba con
`Connection refused` a `localhost:5432` (`evidencias/01-fallo-dag.png`,
`evidencias/02-fallo-log.png`). La causa era `ETL_DB_HOST=localhost`, definido como
valor por defecto en `docker-compose.yml` y también en `.env.example`, que lo pisaba.
Dentro del contenedor de Airflow, `localhost` es el propio contenedor y no PostgreSQL.

Lo corregí fijando `ETL_DB_HOST: postgres` en el compose (el nombre del servicio, que
Compose resuelve por DNS) y borrando la variable de `.env.example` y de `.env`. Lo dejé
fijo y no en `.env` porque no es un secreto ni varía entre entornos: depende de cómo
está montado el compose, y así nadie puede reintroducir el error desde `.env`.
Detalle del diagnóstico en [FALLOS.md](FALLOS.md).

## Comprobar la ETL

```bash
docker compose exec postgres psql -U airflow -d datos \
  -c "SELECT id, nombre, precio_con_iva FROM productos ORDER BY id;"
```

El DAG `etl_productos` tiene tres tareas encadenadas:

1. `extraer` lee `data/productos.csv` (columnas `producto` y `precio`) y falla si el
   archivo no tiene filas.
2. `transformar` limpia el nombre (quita espacios y lo pasa a mayúsculas) y calcula
   `precio_con_iva` multiplicando el precio por 1,21 (IVA del 21 %) y redondeando a
   dos decimales.
3. `cargar` crea la tabla `productos` si no existe e inserta las filas en la base
   `datos`.

Resultado tras corregir el fallo: TECLADO 24.20, RATON 12.10 y PANTALLA 121.00, que
son los precios del CSV (20, 10 y 100) más el 21 %. Evidencias:
`evidencias/04-dag-ok.png` (las tres tareas en verde) y
`evidencias/05-resultado-sql.png` (resultado de la consulta).

**Limitación conocida:** `cargar` solo hace `INSERT`, así que una segunda ejecución
duplica las filas (de 3 a 6). No modifiqué el DAG; se menciona como mejora en las
conclusiones.

## Persistencia y limpieza

Ejecuté `docker compose down` y después `docker compose up -d`. Los contenedores se
recrearon y la consulta siguió devolviendo las mismas 3 filas
(`evidencias/06-persistencia.png`), porque los datos viven en el volumen con nombre
`postgres_data` y no dentro del contenedor.

- Detener sin perder datos: `docker compose stop` (pausa los contenedores) o
  `docker compose down` (elimina contenedores y red, pero conserva el volumen).
- Borrar también los datos: `docker compose down -v`, que elimina el volumen.

## Imagen de Docker y Deployment local

**Imagen.** El `Dockerfile` parte de `apache/airflow:3.3.1-python3.14` y añade dos
`COPY`: el DAG a `/opt/airflow/dags/` y el CSV a `/opt/airflow/data/`. No hace falta
`pip install` porque la imagen oficial ya incluye `psycopg2`. El `.dockerignore` es una
lista blanca (`**` y solo se permiten esos dos archivos), de modo que `.env` y el resto
del proyecto nunca entran en la imagen.

```bash
docker build -t airflow-etl:1.0 .
docker run --rm --entrypoint ls airflow-etl:1.0 -l /opt/airflow/dags /opt/airflow/data
```

El segundo comando arranca un contenedor temporal que solo lista las carpetas, sin
iniciar Airflow, y confirma que `etl_productos.py` y `productos.csv` están dentro de la
imagen (`evidencias/07-imagen-contenido.png`).

**Deployment en Minikube.** Antes paré Compose (`docker compose down`, sin `-v`) para
liberar memoria. Después:

```bash
minikube start --driver=docker
minikube image load airflow-etl:1.0
kubectl apply -f k8s/airflow-deployment.yaml
kubectl rollout status deployment/airflow-etl --timeout=300s
kubectl get pods
kubectl port-forward deployment/airflow-etl 8083:8080
```

El Deployment usa `imagePullPolicy: Never`, así que la imagen local hay que cargarla
antes en el clúster con `minikube image load`. El pod llegó a `1/1 Running` sin
reinicios (`evidencias/09-pod-running.png`) y, con el `port-forward`, la interfaz en
http://localhost:8083 mostraba el DAG `etl_productos` (`evidencias/08-minikube-ui.png`).

La ETL no se ejecuta en Minikube, solo en Compose: el Deployment únicamente levanta
Airflow, sin las variables `ETL_DB_*` ni un PostgreSQL. Si se lanza el DAG allí, `cargar`
falla con `KeyError: 'ETL_DB_HOST'`, que es el comportamiento esperado (ver
[FALLOS.md](FALLOS.md)).

Para retirar el Deployment al terminar:

```bash
kubectl delete -f k8s/airflow-deployment.yaml
```

Los comandos en orden, con sus resultados, están en [COMANDOS.md](COMANDOS.md).

## Conclusiones

- En Docker, `localhost` es relativo al contenedor: para comunicar servicios de Compose
  hay que usar el nombre del servicio (`postgres`). El fallo del material inicial venía
  de ahí, y lo diagnostiqué leyendo el log de la tarea y no adivinando.
- Los datos de PostgreSQL sobreviven a `docker compose down` porque están en un volumen;
  solo `down -v` los borra. Diferenciar contenedor, imagen y volumen fue lo que más me
  aclaró esta práctica.
- Para usar una imagen local en Minikube hay que cargarla en el clúster
  (`minikube image load`) y poner `imagePullPolicy: Never`; el `port-forward` permite
  acceder a la interfaz sin exponer un Service.

Qué mejoraría:

- Hacer la carga idempotente (por ejemplo `TRUNCATE` antes de insertar, o una clave única
  con `ON CONFLICT DO NOTHING`) para que ejecutar el DAG dos veces no duplique filas.
- En Kubernetes, guardar la contraseña en un `Secret` y desplegar también PostgreSQL con
  un volumen persistente, para poder ejecutar la ETL completa allí.
- Fijar la versión de la imagen de PostgreSQL y añadir comprobaciones automáticas
  (por ejemplo, validar `docker compose config` en CI).
