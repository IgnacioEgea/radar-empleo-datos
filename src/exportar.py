"""Ejecuta las consultas de sql/02_analisis.sql y guarda cada resultado en docs/data/
en dos formatos: JSON (para la web) y CSV (para Looker Studio y Power BI)."""

import json
import os
import re
import sqlite3
from datetime import datetime, timezone

import pandas as pd

SALIDA = "docs/data"
os.makedirs(SALIDA, exist_ok=True)
conexion = sqlite3.connect("data/processed/radar.db")

# Separamos el archivo SQL en consultas usando las marcas "-- @nombre"
with open("sql/02_analisis.sql", encoding="utf-8") as f:
    trozos = re.split(r"^-- @(\w+)\s*$", f.read(), flags=re.M)
consultas = dict(zip(trozos[1::2], trozos[2::2]))

for nombre, sql in consultas.items():
    tabla = pd.read_sql_query(sql, conexion)
    tabla.to_csv(f"{SALIDA}/{nombre}.csv", index=False)
    tabla.to_json(f"{SALIDA}/{nombre}.json", orient="records", force_ascii=False)
    print(f"{nombre:<24} {len(tabla):>5} filas")

# Fecha de la última actualización, para mostrarla en la web
with open(f"{SALIDA}/meta.json", "w", encoding="utf-8") as f:
    json.dump({"actualizado": datetime.now(timezone.utc).isoformat(timespec="minutes")}, f)
conexion.close()
