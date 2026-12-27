"""Registro, inicio de sesión, perfil y administración de clientes y empleados."""

import secrets
from datetime import timedelta
from typing import Annotated, Literal

from fastapi import APIRouter, BackgroundTasks, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from psycopg import errors
from pydantic import BaseModel, StringConstraints

from . import correo, imagenes
from .base import Base
from .claves import NADIE, cifrar, codigo, coincide, falta_en_clave, huella
from .comun import Admin, Ahora, Correo, LaBase, Persona, Quien, imagen, texto

rutas = APIRouter()
DIAS_SESION = 30
FALLOS, ESPERA = 3, timedelta(minutes=15)
FALLOS_POR_ORIGEN = 30
MINUTOS_CODIGO, INTENTOS_CODIGO, SEGUNDOS_ENTRE_CODIGOS = 15, 5, 60

Clave = Annotated[str, StringConstraints(max_length=200)]
Codigo = Annotated[str, StringConstraints(strip_whitespace=True, pattern=r"^\d{6}$")]


class Credenciales(BaseModel):
    correo: Correo
    clave: Clave


class SoloCorreo(BaseModel):
    correo: Correo


class ConCodigo(BaseModel):
    correo: Correo
    codigo: Codigo


class ClaveOlvidada(ConCodigo):
    clave: Clave


class CambioClave(BaseModel):
    actual: Clave
    nueva: Clave


class Perfil(BaseModel):
    nombre: texto(2, 40)
    telefono: texto(0, 15) = ""
    direccion: texto(0, 60) = ""


class Empleado(Perfil):
    correo: Correo
    ci: texto(4, 15)
    rol: Literal["empleado", "admin"]


class CambioCuenta(Perfil):
    rol: Literal["cliente", "empleado", "admin"]


def ver(c: dict) -> dict:
    return {k: c[k] for k in ("id", "correo", "rol", "nombre", "ci", "telefono", "direccion", "cambiar_clave")} | {"foto": imagen(c["foto"])}


def _abrir(base: Base, cuenta: int) -> dict:
    llave = secrets.token_urlsafe(32)
    with base.juntos() as c:
        c.execute("DELETE FROM sesiones WHERE vence < now()")
        c.execute("INSERT INTO sesiones VALUES (%s, %s, now() + make_interval(days => %s))", (huella(llave), cuenta, DIAS_SESION))
        return {"sesion": llave, "cuenta": ver(c.execute("SELECT * FROM cuentas WHERE id = %s", (cuenta,)).fetchone())}


def _mandar_codigo(base: Base, cuenta: dict, para: str, despues: BackgroundTasks) -> None:
    """Un código por minuto como mucho. Si se pide antes, vale el que ya se mandó."""
    nuevo = codigo()
    puesto = base.hacer(
        """INSERT INTO codigos VALUES (%s, %s, %s, 0, now() + make_interval(mins => %s))
           ON CONFLICT (cuenta, para) DO UPDATE SET huella = excluded.huella, intentos = 0, vence = excluded.vence
           WHERE codigos.vence < excluded.vence - make_interval(secs => %s)""",
        cuenta["id"], para, huella(nuevo), MINUTOS_CODIGO, SEGUNDOS_ENTRE_CODIGOS,
    )  # fmt: skip
    if puesto:
        asunto, frase = {
            "verificar": ("Confirma tu correo", "Para confirmar tu correo, escribe este código en la app:"),
            "clave": ("Cambia tu contraseña", "Para poner una contraseña nueva, escribe este código en la app:"),
        }[para]
        texto_ = f"{frase}\n\n{nuevo}\n\nVale por {MINUTOS_CODIGO} minutos. Si no lo pediste, no hagas nada."
        despues.add_task(correo.enviar, cuenta["correo"], asunto, texto_)


def _usar_codigo(base: Base, correo_: str, para: str, dado: str) -> dict:
    # Primero se cuenta el intento: dos pedidos a la vez no consiguen intentos de más.
    fila = base.uno(
        """UPDATE codigos k SET intentos = intentos + 1 FROM cuentas c
           WHERE c.id = k.cuenta AND c.correo = %s AND k.para = %s AND k.vence > now() AND k.intentos < %s
           RETURNING k.huella, c.id""",
        correo_, para, INTENTOS_CODIGO,
    )  # fmt: skip
    if not fila or not secrets.compare_digest(fila["huella"], huella(dado)):
        raise HTTPException(422, "El código no es correcto o ya venció.")
    if not base.hacer("DELETE FROM codigos WHERE cuenta = %s AND para = %s AND huella = %s", fila["id"], para, fila["huella"]):
        raise HTTPException(422, "Ese código ya se usó.")
    return fila


@rutas.post("/cuentas", status_code=201, tags=["Cuenta"])
def registrarse(d: Credenciales, base: LaBase, despues: BackgroundTasks) -> dict:
    if falta := falta_en_clave(d.clave):
        raise HTTPException(422, falta)
    try:
        nueva = base.uno("INSERT INTO cuentas (correo, clave, rol) VALUES (%s, %s, 'cliente') RETURNING id, correo", d.correo, cifrar(d.clave))
    except errors.UniqueViolation:
        raise HTTPException(409, "Ese correo ya tiene una cuenta. Inicia sesión.") from None
    _mandar_codigo(base, nueva, "verificar", despues)
    return {"correo": d.correo}


@rutas.post("/cuentas/verificar", status_code=201, tags=["Cuenta"])
def verificar(d: ConCodigo, base: LaBase) -> dict:
    fila = _usar_codigo(base, d.correo, "verificar", d.codigo)
    base.hacer("UPDATE cuentas SET verificada = true WHERE id = %s", fila["id"])
    return _abrir(base, fila["id"])


@rutas.post("/cuentas/reenviar", status_code=202, tags=["Cuenta"])
def reenviar(d: SoloCorreo, base: LaBase, despues: BackgroundTasks) -> None:
    if c := base.uno("SELECT id, correo FROM cuentas WHERE correo = %s AND NOT verificada", d.correo):
        _mandar_codigo(base, c, "verificar", despues)


@rutas.post("/sesiones", status_code=201, tags=["Cuenta"])
def entrar(d: Credenciales, base: LaBase, ahora: Ahora, pedido: Request, despues: BackgroundTasks) -> dict:
    origen = pedido.client.host if pedido.client else "?"
    with base.juntos() as c:
        # De a uno por correo: varios pedidos a la vez no consiguen intentos de más.
        c.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))", (d.correo,))
        fallos = c.execute(
            """SELECT cuando FROM entradas_al_sistema e
               WHERE correo = %(correo)s AND origen = %(origen)s AND NOT bien AND cuando > %(desde)s
                 AND NOT EXISTS (SELECT 1 FROM entradas_al_sistema b WHERE b.correo = e.correo AND b.origen = e.origen AND b.bien AND b.id > e.id)
               ORDER BY cuando DESC LIMIT %(tope)s""",
            {"correo": d.correo, "origen": origen, "desde": ahora - ESPERA, "tope": FALLOS},
        ).fetchall()
        muchos = c.execute(
            "SELECT count(*) AS n FROM entradas_al_sistema WHERE origen = %s AND NOT bien AND cuando > %s", (origen, ahora - ESPERA)
        ).fetchone()["n"]
        if len(fallos) >= FALLOS or muchos >= FALLOS_POR_ORIGEN:
            # Se puede volver a probar cuando el más viejo de los tres sale de la cuenta.
            faltan = int((fallos[-1]["cuando"] + ESPERA - ahora).total_seconds()) if len(fallos) >= FALLOS else int(ESPERA.total_seconds())
            raise HTTPException(429, "Demasiados intentos. Espera antes de volver a probar.", {"Retry-After": str(max(1, faltan))})
        cuenta = c.execute("SELECT * FROM cuentas WHERE correo = %s", (d.correo,)).fetchone()
        bien = coincide(d.clave, cuenta["clave"] if cuenta else NADIE) and cuenta is not None
        c.execute("INSERT INTO entradas_al_sistema (correo, origen, bien, cuando) VALUES (%s, %s, %s, %s)", (d.correo, origen, bien, ahora))
    if not bien:
        raise HTTPException(403, "El correo o la contraseña no coinciden.")
    if not cuenta["verificada"]:
        _mandar_codigo(base, cuenta, "verificar", despues)
        raise HTTPException(409, "Falta confirmar tu correo. Te mandamos un código.")
    return _abrir(base, cuenta["id"])


@rutas.delete("/sesiones", status_code=204, tags=["Cuenta"])
def salir(pedido: Request, base: LaBase) -> None:
    base.hacer("DELETE FROM sesiones WHERE huella = %s", huella(pedido.headers.get("authorization", "").partition(" ")[2]))


@rutas.post("/clave/olvidada", status_code=202, tags=["Cuenta"])
def olvidada(d: SoloCorreo, base: LaBase, despues: BackgroundTasks) -> None:
    """Responde lo mismo exista o no la cuenta."""
    if c := base.uno("SELECT id, correo FROM cuentas WHERE correo = %s", d.correo):
        _mandar_codigo(base, c, "clave", despues)


@rutas.post("/clave/nueva", status_code=201, tags=["Cuenta"])
def clave_nueva(d: ClaveOlvidada, base: LaBase) -> dict:
    if falta := falta_en_clave(d.clave):
        raise HTTPException(422, falta)
    fila = _usar_codigo(base, d.correo, "clave", d.codigo)
    # El código llegó a su correo: queda confirmado. Las sesiones abiertas se cierran.
    base.hacer("UPDATE cuentas SET clave = %s, verificada = true, cambiar_clave = false WHERE id = %s", cifrar(d.clave), fila["id"])
    base.hacer("DELETE FROM sesiones WHERE cuenta = %s", fila["id"])
    return _abrir(base, fila["id"])


@rutas.get("/cuenta", tags=["Cuenta"])
def mi_cuenta(yo: Quien) -> dict:
    return ver(yo)


@rutas.put("/cuenta", tags=["Cuenta"])
def cambiar_perfil(d: Perfil, yo: Persona, base: LaBase) -> dict:
    return ver(
        base.uno(
            "UPDATE cuentas SET nombre = %s, telefono = %s, direccion = %s WHERE id = %s RETURNING *", d.nombre, d.telefono, d.direccion, yo["id"]
        )
    )


@rutas.put("/cuenta/clave", status_code=201, tags=["Cuenta"])
def cambiar_clave(d: CambioClave, yo: Quien, base: LaBase) -> dict:
    if not coincide(d.actual, yo["clave"]):
        raise HTTPException(403, "Esa no es tu contraseña actual.")
    if falta := falta_en_clave(d.nueva):
        raise HTTPException(422, falta)
    if d.nueva == d.actual:
        raise HTTPException(422, "La contraseña nueva es igual a la anterior.")
    base.hacer("UPDATE cuentas SET clave = %s, cambiar_clave = false WHERE id = %s", cifrar(d.nueva), yo["id"])
    base.hacer("DELETE FROM sesiones WHERE cuenta = %s", yo["id"])
    return _abrir(base, yo["id"])


@rutas.put(
    "/cuenta/foto",
    tags=["Cuenta"],
    openapi_extra={"requestBody": {"content": {"image/*": {"schema": {"type": "string", "format": "binary"}}}}},
)
async def poner_foto(pedido: Request, yo: Persona, base: LaBase) -> dict:
    datos = await imagenes.recibir(pedido)

    def guardar() -> dict:
        jpeg = imagenes.achicar(datos, 400)
        with base.juntos() as c:
            imagenes.cambiar(c, "cuentas", "foto", yo["id"], jpeg)
            return ver(c.execute("SELECT * FROM cuentas WHERE id = %s", (yo["id"],)).fetchone())

    return await run_in_threadpool(guardar)


@rutas.get("/cuentas", tags=["Administración"])
def cuentas(_: Admin, base: LaBase) -> list[dict]:
    return [ver(c) for c in base.todos("SELECT * FROM cuentas ORDER BY nombre, correo")]


@rutas.post("/empleados", status_code=201, tags=["Administración"])
def registrar_empleado(d: Empleado, _: Admin, base: LaBase, despues: BackgroundTasks) -> dict:
    """La contraseña temporal le llega por correo, y tiene que cambiarla al entrar."""
    temporal = secrets.token_urlsafe(9)
    try:
        nueva = base.uno(
            """INSERT INTO cuentas (correo, clave, rol, nombre, ci, telefono, direccion, verificada, cambiar_clave)
               VALUES (%s, %s, %s, %s, %s, %s, %s, true, true) RETURNING *""",
            d.correo, cifrar(temporal), d.rol, d.nombre, d.ci, d.telefono, d.direccion,
        )  # fmt: skip
    except errors.UniqueViolation:
        raise HTTPException(409, "Ese correo ya tiene una cuenta.") from None
    texto_ = f"Hola, {d.nombre}:\n\nTu contraseña temporal es {temporal}\n\nAl entrar por primera vez vas a poner la tuya."
    despues.add_task(correo.enviar, d.correo, "Tu cuenta de Dpelículas", texto_)
    return ver(nueva)


def _queda_admin(c, menos: int) -> None:
    # Se bloquean todas las cuentas de administración: dos cambios a la vez no dejan al cine sin nadie.
    otros = [f["id"] for f in c.execute("SELECT id FROM cuentas WHERE rol = 'admin' ORDER BY id FOR UPDATE").fetchall()]
    if otros == [menos]:
        raise HTTPException(409, "Es la única cuenta de administración. Primero nombra a otra persona.")


@rutas.put("/cuentas/{cuenta}", tags=["Administración"])
def cambiar_cuenta(cuenta: int, d: CambioCuenta, _: Admin, base: LaBase) -> dict:
    with base.juntos() as c:
        if d.rol != "admin":
            _queda_admin(c, cuenta)
        fila = c.execute(
            "UPDATE cuentas SET nombre = %s, telefono = %s, direccion = %s, rol = %s WHERE id = %s RETURNING *",
            (d.nombre, d.telefono, d.direccion, d.rol, cuenta),
        ).fetchone()
        if not fila:
            raise HTTPException(404, "Esa cuenta ya no existe.")
        return ver(fila)


@rutas.delete("/cuentas/{cuenta}", status_code=204, tags=["Administración"])
def borrar_cuenta(cuenta: int, yo: Admin, base: LaBase) -> None:
    if cuenta == yo["id"]:
        raise HTTPException(409, "No puedes eliminar tu propia cuenta.")
    try:
        with base.juntos() as c:
            fila = c.execute("DELETE FROM cuentas WHERE id = %s RETURNING foto", (cuenta,)).fetchone()
            if fila:
                c.execute("DELETE FROM imagenes WHERE id = %s", (fila["foto"],))
    except errors.ForeignKeyViolation:
        raise HTTPException(409, "Esa cuenta tiene entradas compradas y no se puede eliminar.") from None
