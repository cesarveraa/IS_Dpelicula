"""Un cine de ejemplo, con las fechas alrededor de hoy. Sale de datos/ejemplos.json, el mismo archivo que usa la demo del navegador."""

import json
from datetime import date, datetime, time, timedelta
from pathlib import Path

from .base import Base
from .cartelera import PRECIOS
from .claves import cifrar

DATOS = Path(__file__).resolve().parents[2] / "datos"


def sembrar(base: Base, hoy: date) -> None:
    datos = json.loads((DATOS / "ejemplos.json").read_text(encoding="utf-8"))
    clave = cifrar(datos["clave"])

    def cuando(dia: int, hora: str) -> datetime:
        return datetime.combine(hoy + timedelta(days=dia), time.fromisoformat(hora))

    with base.juntos() as c:
        c.execute("SELECT pg_advisory_xact_lock(20240616)")
        if c.execute("SELECT 1 FROM cuentas LIMIT 1").fetchone():
            return

        def poner(tabla: str, **v) -> int:
            columnas = ", ".join(v)
            return c.execute(f"INSERT INTO {tabla} ({columnas}) VALUES ({', '.join(['%s'] * len(v))}) RETURNING id", tuple(v.values())).fetchone()[
                "id"
            ]

        cuentas = {x["correo"]: poner("cuentas", **x, clave=clave, verificada=True) for x in datos["cuentas"]}
        pelis = []
        for p in datos["peliculas"]:
            nombre = p.pop("imagen")
            for cual in ("afiche", "fondo"):
                p[cual] = f"{nombre}-{cual}"
                c.execute("INSERT INTO imagenes VALUES (%s, 'image/jpeg', %s)", (p[cual], (DATOS / "imagenes" / f"{p[cual]}.jpg").read_bytes()))
            pelis.append((poner("peliculas", **p), p["minutos"]))
        salas = [(poner("salas", **s), PRECIOS[s["tipo"]]) for s in datos["salas"]]
        funciones = {}
        for dia in range(datos["dias"][0], datos["dias"][1] + 1):
            for hora, fila in datos["horario"].items():
                for s, p in enumerate(fila):
                    inicio = cuando(dia, hora)
                    f = poner(
                        "funciones",
                        pelicula=pelis[p][0],
                        sala=salas[s][0],
                        inicio=inicio,
                        fin=inicio + timedelta(minutes=pelis[p][1]),
                        precio=salas[s][1],
                    )
                    funciones[dia, hora, s] = f, salas[s][1]
        for dia, hora, s, correo, fila, asientos in datos["entradas"]:
            f, precio = funciones[dia, hora, s]
            for asiento in asientos:
                poner(
                    "entradas",
                    funcion=f,
                    cuenta=cuentas[correo],
                    fila=fila,
                    asiento=asiento,
                    precio=precio,
                    comprada=cuando(dia, hora) - timedelta(days=1),
                )
        for dia, hora, correo, p, puntos in datos["opiniones"]:
            c.execute("INSERT INTO opiniones VALUES (%s, %s, %s, %s)", (cuentas[correo], pelis[p][0], puntos, cuando(dia, hora)))
        for dia, hora, correo, bien in datos["accesos"]:
            poner("entradas_al_sistema", correo=correo, origen="ejemplo", bien=bien, cuando=cuando(dia, hora))
