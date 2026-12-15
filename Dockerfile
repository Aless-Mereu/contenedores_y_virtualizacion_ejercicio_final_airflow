FROM apache/airflow:3.3.1-python3.14

COPY dags/etl_productos.py /opt/airflow/dags/etl_productos.py
COPY data/productos.csv /opt/airflow/data/productos.csv

# La imagen oficial ya trae Airflow y psycopg2, así que no hace falta pip install.
# Las rutas de destino son las mismas que montaba Compose con volúmenes, así que el DAG
# encuentra el CSV donde lo espera
# La imagen oficial ya se ejecuta como el usuario airflow, así que no hace falta --chown.

