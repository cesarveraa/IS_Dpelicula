"""Lo que comparten todas las rutas: la hora del cine, los tipos y quién hace el pedido."""

from datetime import datetime
from typing import Annotated
from zoneinfo import ZoneInfo

from fastapi import Depends, HTTPException, Request
from pydantic import StringConstraints

from .base import Base
from .claves import huella

ZONA = ZoneInfo("America/La_Paz")


def texto(minimo: int, maximo: int):
    return Annotated[str, StringConstraints(strip_whitespace=True, min_length=minimo, max_length=maximo)]


Correo = Annotated[str, StringConstraints(strip_whitespace=True, to_lower=True, max_length=120, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")]


def _base(pedido: Request) -> Base:
    return pedido.app.state.base


def _ahora(pedido: Request) -> datetime:
    """La hora del reloj del cine, sin zona."""
    return pedido.app.state.reloj()


def _quien(pedido: Request) -> dict:
    tipo, _, llave = pedido.headers.get("authorization", "").partition(" ")
    fila = tipo == "Bearer" and _base(pedido).uno(
        "SELECT c.* FROM sesiones s JOIN cuentas c ON c.id = s.cuenta WHERE s.huella = %s AND s.vence > now()", huella(llave)
    )
    if not fila:
        raise HTTPException(401, "Vuelve a iniciar sesión.")
    return fila


def _persona(yo: Annotated[dict, Depends(_quien)]) -> dict:
    if yo["cambiar_clave"]:
        raise HTTPException(403, "Primero cambia tu contraseña.")
    return yo


def _con_rol(*roles: str):
    def revisar(yo: Annotated[dict, Depends(_persona)]) -> dict:
        if yo["rol"] not in roles:
            raise HTTPException(403, "Tu cuenta no puede hacer eso.")
        return yo

    return revisar


LaBase = Annotated[Base, Depends(_base)]
Ahora = Annotated[datetime, Depends(_ahora)]
Quien = Annotated[dict, Depends(_quien)]
Persona = Annotated[dict, Depends(_persona)]
Personal = Annotated[dict, Depends(_con_rol("empleado", "admin"))]
Admin = Annotated[dict, Depends(_con_rol("admin"))]


def imagen(identidad: str | None) -> str | None:
    return identidad and f"/imagenes/{identidad}"
