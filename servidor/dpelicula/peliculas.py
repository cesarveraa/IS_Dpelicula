"""Películas, salas y opiniones."""

from typing import Annotated, Literal

from fastapi import APIRouter, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from psycopg import errors
from pydantic import BaseModel, Field

from . import imagenes
from .comun import Admin, Ahora, LaBase, Persona, Personal, imagen, texto

rutas = APIRouter()
LADO = {"afiche": 900, "fondo": 1400}
Nombres = Annotated[list[texto(1, 60)], Field(min_length=1, max_length=12)]


class Pelicula(BaseModel):
    titulo: texto(1, 50)
    resumen: texto(1, 400)
    calificacion: float = Field(ge=1, le=10, multiple_of=0.1)
    estado: Literal["en cartelera", "muy pronto", "ya no disponible"]
    generos: Nombres
    directores: Nombres
    actores: Nombres
    minutos: int = Field(ge=1, le=400)
    taquilla: int = Field(ge=0, le=10**12)


class Sala(BaseModel):
    nombre: texto(1, 30)
    tipo: Literal["2D", "3D", "VIP"]
    filas: int = Field(ge=1, le=20)
    columnas: int = Field(ge=1, le=20)


class Opinion(BaseModel):
    puntos: int = Field(ge=1, le=5)


PELICULA = "id, titulo, resumen, calificacion::float8, estado, generos, directores, actores, minutos, taquilla, afiche, fondo"


def _ver(p: dict | None) -> dict:
    if not p:
        raise HTTPException(404, "Esa película ya no existe.")
    return p | {"afiche": imagen(p["afiche"]), "fondo": imagen(p["fondo"])}


@rutas.get("/peliculas", tags=["Cartelera"])
def peliculas(base: LaBase) -> list[dict]:
    return [_ver(p) for p in base.todos(f"SELECT {PELICULA} FROM peliculas ORDER BY id")]


@rutas.post("/peliculas", status_code=201, tags=["Personal"])
def registrar_pelicula(d: Pelicula, _: Personal, base: LaBase) -> dict:
    return _ver(
        base.uno(
            f"""INSERT INTO peliculas (titulo, resumen, calificacion, estado, generos, directores, actores, minutos, taquilla)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s) RETURNING {PELICULA}""",
            *d.model_dump().values(),
        )
    )


@rutas.put("/peliculas/{pelicula}", tags=["Personal"])
def cambiar_pelicula(pelicula: int, d: Pelicula, _: Personal, base: LaBase) -> dict:
    """Las funciones que ya están en la cartelera conservan su horario."""
    return _ver(
        base.uno(
            f"""UPDATE peliculas SET titulo = %s, resumen = %s, calificacion = %s, estado = %s, generos = %s, directores = %s,
                actores = %s, minutos = %s, taquilla = %s WHERE id = %s RETURNING {PELICULA}""",
            *d.model_dump().values(),
            pelicula,
        )
    )


@rutas.put(
    "/peliculas/{pelicula}/{cual}",
    tags=["Personal"],
    openapi_extra={"requestBody": {"content": {"image/*": {"schema": {"type": "string", "format": "binary"}}}}},
)
async def poner_imagen(pelicula: int, cual: Literal["afiche", "fondo"], pedido: Request, _: Personal, base: LaBase) -> dict:
    datos = await imagenes.recibir(pedido)

    def guardar() -> dict:
        jpeg = imagenes.achicar(datos, LADO[cual])
        with base.juntos() as c:
            imagenes.cambiar(c, "peliculas", cual, pelicula, jpeg)
            return _ver(c.execute(f"SELECT {PELICULA} FROM peliculas WHERE id = %s", (pelicula,)).fetchone())

    return await run_in_threadpool(guardar)


def _borrar(base, tabla: str, columna: str, fila: int, si_hay: str, si_no_esta: str) -> dict:
    """Con entradas vendidas no se borra; sin ellas, se van también sus funciones."""
    try:
        with base.juntos() as c:
            c.execute(f"SELECT 1 FROM funciones WHERE {columna} = %s FOR UPDATE", (fila,))
            c.execute(f"DELETE FROM funciones WHERE {columna} = %s", (fila,))
            borrada = c.execute(f"DELETE FROM {tabla} WHERE id = %s RETURNING *", (fila,)).fetchone()
            if not borrada:
                raise HTTPException(404, si_no_esta)
            if tabla == "peliculas":
                c.execute("DELETE FROM imagenes WHERE id = ANY(%s)", ([borrada["afiche"], borrada["fondo"]],))
    except errors.ForeignKeyViolation:
        raise HTTPException(409, si_hay) from None


@rutas.delete("/peliculas/{pelicula}", status_code=204, tags=["Personal"])
def borrar_pelicula(pelicula: int, _: Personal, base: LaBase) -> None:
    aviso = "Esa película ya vendió entradas. Cámbiala a «ya no disponible»."
    _borrar(base, "peliculas", "pelicula", pelicula, aviso, "Esa película ya no existe.")


@rutas.get("/salas", tags=["Cartelera"])
def salas(base: LaBase) -> list[dict]:
    return base.todos("SELECT * FROM salas ORDER BY nombre")


@rutas.post("/salas", status_code=201, tags=["Administración"])
def crear_sala(d: Sala, _: Admin, base: LaBase) -> dict:
    try:
        return base.uno("INSERT INTO salas (nombre, tipo, filas, columnas) VALUES (%s, %s, %s, %s) RETURNING *", *d.model_dump().values())
    except errors.UniqueViolation:
        raise HTTPException(409, "Ya hay una sala con ese nombre.") from None


@rutas.put("/salas/{sala}", tags=["Administración"])
def cambiar_sala(sala: int, d: Sala, _: Admin, base: LaBase, ahora: Ahora) -> dict:
    try:
        with base.juntos() as c:
            if not c.execute("SELECT 1 FROM salas WHERE id = %s FOR UPDATE", (sala,)).fetchone():
                raise HTTPException(404, "Esa sala ya no existe.")
            afuera = c.execute(
                """SELECT 1 FROM entradas e JOIN funciones f ON f.id = e.funcion
                   WHERE f.sala = %s AND f.fin > %s AND (e.fila > %s OR e.asiento > %s) LIMIT 1""",
                (sala, ahora, d.filas, d.columnas),
            ).fetchone()
            if afuera:
                raise HTTPException(409, "Hay entradas vendidas para butacas que quedarían fuera de la sala.")
            return c.execute(
                "UPDATE salas SET nombre = %s, tipo = %s, filas = %s, columnas = %s WHERE id = %s RETURNING *", (*d.model_dump().values(), sala)
            ).fetchone()
    except errors.UniqueViolation:
        raise HTTPException(409, "Ya hay una sala con ese nombre.") from None


@rutas.delete("/salas/{sala}", status_code=204, tags=["Administración"])
def borrar_sala(sala: int, _: Admin, base: LaBase) -> None:
    _borrar(base, "salas", "sala", sala, "Esa sala tiene entradas vendidas y no se puede eliminar.", "Esa sala ya no existe.")


@rutas.put("/peliculas/{pelicula}/opinion/mia", status_code=204, tags=["Entradas"])
def opinar(pelicula: int, d: Opinion, yo: Persona, base: LaBase, ahora: Ahora) -> None:
    """Solo opina quien tuvo una entrada para una función que ya terminó."""
    vista = base.uno(
        "SELECT 1 FROM entradas e JOIN funciones f ON f.id = e.funcion WHERE e.cuenta = %s AND f.pelicula = %s AND f.fin <= %s LIMIT 1",
        yo["id"], pelicula, ahora,
    )  # fmt: skip
    if not vista:
        raise HTTPException(403, "Puedes calificar una película después de verla en el cine.")
    base.hacer(
        """INSERT INTO opiniones VALUES (%s, %s, %s, %s)
           ON CONFLICT (cuenta, pelicula) DO UPDATE SET puntos = excluded.puntos, cuando = excluded.cuando""",
        yo["id"], pelicula, d.puntos, ahora,
    )  # fmt: skip


@rutas.get("/opiniones", tags=["Administración"])
def opiniones(_: Admin, base: LaBase) -> list[dict]:
    """Sin el nombre de quien opinó."""
    return base.todos(
        "SELECT p.id AS pelicula, p.titulo, o.puntos, o.cuando FROM opiniones o JOIN peliculas p ON p.id = o.pelicula ORDER BY o.cuando DESC"
    )
