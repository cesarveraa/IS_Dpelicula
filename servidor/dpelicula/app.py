"""La API de Dpelículas."""

import os
from collections.abc import Callable
from contextlib import asynccontextmanager
from datetime import datetime

from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from . import cartelera, cuentas, peliculas
from .base import Base
from .comun import ZONA, LaBase
from .ejemplo import sembrar


def crear_app(direccion: str | None = None, ejemplos: bool | None = None, reloj: Callable[[], datetime] | None = None) -> FastAPI:
    reloj = reloj or (lambda: datetime.now(ZONA).replace(tzinfo=None, microsecond=0))
    base = Base(direccion or os.environ["BASE_DATOS"])
    if ejemplos if ejemplos is not None else os.environ.get("EJEMPLOS") == "1":
        sembrar(base, reloj().date())

    @asynccontextmanager
    async def vida(_: FastAPI):
        yield
        base.cerrar()

    app = FastAPI(title="Dpelículas", version="2.0.0", lifespan=vida)
    app.state.base, app.state.reloj = base, reloj
    # La sesión va en un encabezado y no en una cookie: una web ajena no puede usar la de nadie.
    app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"], expose_headers=["Retry-After"], max_age=3600)

    @app.exception_handler(RequestValidationError)
    def mal(_: Request, e: RequestValidationError) -> JSONResponse:
        campo = next((str(x) for x in reversed(e.errors()[0]["loc"]) if isinstance(x, str) and x != "body"), "datos")
        return JSONResponse({"detail": f"Hay algo que no se puede guardar así: {campo}."}, 422)

    for modulo in (cuentas, peliculas, cartelera):
        app.include_router(modulo.rutas)

    @app.get("/imagenes/{identidad}", response_class=Response, tags=["Cartelera"])
    def ver_imagen(identidad: str, base: LaBase) -> Response:
        i = base.uno("SELECT tipo, datos FROM imagenes WHERE id = %s", identidad)
        if not i:
            raise HTTPException(404, "Esa imagen ya no está.")
        return Response(i["datos"], media_type=i["tipo"], headers={"Cache-Control": "public, max-age=31536000, immutable"})

    @app.get("/salud", tags=["Servidor"])
    def salud(base: LaBase) -> dict:
        base.uno("SELECT 1")
        return {"bien": True}

    return app
