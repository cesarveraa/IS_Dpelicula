"""Las funciones, las entradas y el panel."""

from datetime import date, datetime, time, timedelta
from itertools import pairwise
from typing import Annotated

from fastapi import APIRouter, HTTPException
from psycopg import errors
from pydantic import BaseModel, Field

from .comun import Admin, Ahora, LaBase, Persona, Personal

rutas = APIRouter()
PRECIOS = {"2D": 30, "3D": 45, "VIP": 60}  # en bolivianos
MAX_BUTACAS = 10

FUNCION = """SELECT f.id, f.pelicula, f.sala, f.inicio, f.fin, f.precio::float8, s.tipo,
                    s.filas * s.columnas - (SELECT count(*) FROM entradas e WHERE e.funcion = f.id) AS libres
             FROM funciones f JOIN salas s ON s.id = f.sala"""
ENTRADA = """SELECT e.id, e.fila, e.asiento, e.precio::float8, e.funcion, f.inicio, f.fin, s.nombre AS sala, p.id AS pelicula, p.titulo
             FROM entradas e JOIN funciones f ON f.id = e.funcion JOIN salas s ON s.id = f.sala JOIN peliculas p ON p.id = f.pelicula"""


class Celda(BaseModel):
    pelicula: int
    sala: int
    hora: time


class Cartelera(BaseModel):
    desde: date
    dias: int = Field(ge=1, le=14)
    celdas: list[Celda] = Field(min_length=1, max_length=200)


class Butaca(BaseModel):
    fila: int = Field(ge=1, le=20)
    asiento: int = Field(ge=1, le=20)


class Compra(BaseModel):
    butacas: Annotated[list[Butaca], Field(min_length=1, max_length=MAX_BUTACAS)]


class CambioEntrada(Butaca):
    precio: float = Field(ge=0, le=100_000, multiple_of=0.01)


@rutas.get("/funciones", tags=["Cartelera"])
def funciones(base: LaBase, ahora: Ahora) -> list[dict]:
    """Las que todavía no empezaron."""
    return base.todos(FUNCION + " WHERE f.inicio > %s ORDER BY f.inicio, s.nombre", ahora)


@rutas.get("/funciones/{funcion}/ocupadas", tags=["Cartelera"])
def ocupadas(funcion: int, base: LaBase) -> list[dict]:
    return base.todos("SELECT fila, asiento FROM entradas WHERE funcion = %s ORDER BY fila, asiento", funcion)


@rutas.put("/cartelera", tags=["Administración"])
def guardar_cartelera(d: Cartelera, _: Admin, base: LaBase, ahora: Ahora) -> dict:
    """Repite el mismo horario durante varios días. Reemplaza lo que había en esas fechas, menos las funciones que ya vendieron."""
    if d.desde < ahora.date():
        raise HTTPException(422, "La cartelera no puede empezar en una fecha pasada.")
    hasta = d.desde + timedelta(days=d.dias)
    with base.juntos() as c:
        c.execute("SELECT pg_advisory_xact_lock(20240615)")
        pelis = {p["id"]: p for p in c.execute("SELECT id, titulo, minutos, estado FROM peliculas FOR SHARE").fetchall()}
        salas = {s["id"]: s for s in c.execute("SELECT * FROM salas FOR SHARE").fetchall()}
        for x in d.celdas:
            if x.pelicula not in pelis or x.sala not in salas:
                raise HTTPException(409, "Una película o una sala ya no existe. Vuelve a cargar la página.")
            if pelis[x.pelicula]["estado"] != "en cartelera":
                raise HTTPException(409, f"«{pelis[x.pelicula]['titulo']}» no está en cartelera.")

        def tramo(x: Celda, dia: date) -> tuple[datetime, datetime]:
            inicio = datetime.combine(dia, x.hora.replace(second=0, microsecond=0, tzinfo=None))
            return inicio, inicio + timedelta(minutes=pelis[x.pelicula]["minutos"])

        for sala in salas:
            suyas = sorted(tramo(x, d.desde) for x in d.celdas if x.sala == sala)
            if any(b[0] < a[1] for a, b in pairwise(suyas)) or (suyas and suyas[-1][1] > suyas[0][0] + timedelta(days=1)):
                raise HTTPException(409, f"En {salas[sala]['nombre']} hay dos funciones que se cruzan.")

        # Primero se bloquean y después se miran las ventas: una compra a medio hacer termina antes.
        c.execute("SELECT 1 FROM funciones WHERE inicio >= %s AND inicio < %s FOR UPDATE", (d.desde, hasta))
        c.execute(
            """DELETE FROM funciones f WHERE inicio >= %s AND inicio < %s AND inicio > %s
               AND NOT EXISTS (SELECT 1 FROM entradas e WHERE e.funcion = f.id)""",
            (d.desde, hasta, ahora),
        )
        creadas = saltadas = 0
        for n in range(d.dias):
            for x in d.celdas:
                inicio, fin = tramo(x, d.desde + timedelta(days=n))
                if inicio <= ahora:
                    continue
                puesta = c.execute(
                    "INSERT INTO funciones (pelicula, sala, inicio, fin, precio) VALUES (%s, %s, %s, %s, %s) ON CONFLICT DO NOTHING",
                    (x.pelicula, x.sala, inicio, fin, PRECIOS[salas[x.sala]["tipo"]]),
                ).rowcount
                creadas += puesta
                saltadas += 1 - puesta
    return {"creadas": creadas, "saltadas": saltadas}


@rutas.post("/funciones/{funcion}/entradas", status_code=201, tags=["Entradas"])
def comprar(funcion: int, d: Compra, yo: Persona, base: LaBase, ahora: Ahora) -> list[dict]:
    """O se compran todas las butacas pedidas o ninguna."""
    butacas = {(b.fila, b.asiento) for b in d.butacas}
    try:
        with base.juntos() as c:
            f = c.execute(
                "SELECT f.inicio, f.precio, s.filas, s.columnas FROM funciones f JOIN salas s ON s.id = f.sala WHERE f.id = %s FOR SHARE", (funcion,)
            ).fetchone()
            if not f:
                raise HTTPException(404, "Esa función ya no está en la cartelera.")
            if f["inicio"] <= ahora:
                raise HTTPException(409, "Esa función ya empezó.")
            if any(fila > f["filas"] or asiento > f["columnas"] for fila, asiento in butacas):
                raise HTTPException(422, "Esa butaca no existe en la sala.")
            # En orden: dos compras que comparten butacas se esperan, no se traban.
            c.cursor().executemany(
                "INSERT INTO entradas (funcion, cuenta, fila, asiento, precio, comprada) VALUES (%s, %s, %s, %s, %s, %s)",
                [(funcion, yo["id"], fila, asiento, f["precio"], ahora) for fila, asiento in sorted(butacas)],
            )
            return c.execute(ENTRADA + " WHERE e.funcion = %s AND e.cuenta = %s ORDER BY e.fila, e.asiento", (funcion, yo["id"])).fetchall()
    except errors.UniqueViolation:
        raise HTTPException(409, "Alguien acaba de comprar una de esas butacas. Elige otra.") from None


@rutas.get("/entradas/mias", tags=["Entradas"])
def mis_entradas(yo: Persona, base: LaBase, ahora: Ahora) -> list[dict]:
    mias = base.todos(ENTRADA + " WHERE e.cuenta = %s ORDER BY f.inicio DESC, e.fila, e.asiento", yo["id"])
    puntos = {o["pelicula"]: o["puntos"] for o in base.todos("SELECT pelicula, puntos FROM opiniones WHERE cuenta = %s", yo["id"])}
    return [e | {"vista": e["fin"] <= ahora, "puntos": puntos.get(e["pelicula"])} for e in mias]


@rutas.get("/entradas", tags=["Personal"])
def entradas(_: Personal, base: LaBase) -> list[dict]:
    con_nombre = ENTRADA.replace("p.titulo", "p.titulo, coalesce(nullif(c.nombre, ''), c.correo) AS cliente") + " JOIN cuentas c ON c.id = e.cuenta"
    return base.todos(con_nombre + " ORDER BY f.inicio DESC, s.nombre, e.fila, e.asiento LIMIT 2000")


@rutas.put("/entradas/{entrada}", status_code=204, tags=["Personal"])
def cambiar_entrada(entrada: int, d: CambioEntrada, _: Personal, base: LaBase) -> None:
    sala = base.uno(
        "SELECT s.filas, s.columnas FROM entradas e JOIN funciones f ON f.id = e.funcion JOIN salas s ON s.id = f.sala WHERE e.id = %s", entrada
    )
    if not sala:
        raise HTTPException(404, "Esa entrada ya no existe.")
    if d.fila > sala["filas"] or d.asiento > sala["columnas"]:
        raise HTTPException(422, "Esa butaca no existe en la sala.")
    try:
        base.hacer("UPDATE entradas SET fila = %s, asiento = %s, precio = %s WHERE id = %s", d.fila, d.asiento, d.precio, entrada)
    except errors.UniqueViolation:
        raise HTTPException(409, "Esa butaca ya está vendida.") from None


@rutas.delete("/entradas/{entrada}", status_code=204, tags=["Personal"])
def anular_entrada(entrada: int, _: Personal, base: LaBase) -> None:
    """La butaca vuelve a estar libre."""
    base.hacer("DELETE FROM entradas WHERE id = %s", entrada)


@rutas.get("/panel", tags=["Administración"])
def panel(_: Admin, base: LaBase, ahora: Ahora) -> dict:
    desde = datetime.combine(ahora.date() - timedelta(days=13), time())
    return {
        "bien": base.uno("SELECT count(*) AS n FROM entradas_al_sistema WHERE bien AND cuando >= %s", desde)["n"],
        "mal": base.uno("SELECT count(*) AS n FROM entradas_al_sistema WHERE NOT bien AND cuando >= %s", desde)["n"],
        "por_persona": base.todos(
            "SELECT correo AS nombre, count(*) AS n FROM entradas_al_sistema WHERE cuando >= %s GROUP BY 1 ORDER BY 2 DESC, 1 LIMIT 20", desde
        ),
        "por_dia": base.todos(
            """SELECT d::date AS dia, count(e.id) AS n FROM generate_series(%s::timestamp, %s::timestamp, '1 day') d
               LEFT JOIN entradas_al_sistema e ON e.cuando >= d AND e.cuando < d + interval '1 day' GROUP BY 1 ORDER BY 1""",
            desde, datetime.combine(ahora.date(), time()),
        ),
        "por_hora": base.todos(
            "SELECT extract(hour FROM cuando)::int AS hora, count(*) AS n FROM entradas_al_sistema WHERE cuando >= %s GROUP BY 1 ORDER BY 1", desde
        ),
        "ventas": base.todos(
            """SELECT p.titulo AS nombre, count(e.id) AS n FROM peliculas p JOIN funciones f ON f.pelicula = p.id JOIN entradas e ON e.funcion = f.id
               GROUP BY p.id ORDER BY 2 DESC, 1 LIMIT 10"""
        ),
        "generos": base.todos(
            """SELECT g AS nombre, count(*) AS n, round(avg(calificacion), 1)::float8 AS promedio
               FROM peliculas, unnest(generos) g GROUP BY 1 ORDER BY 2 DESC, 1"""
        ),
    }  # fmt: skip
