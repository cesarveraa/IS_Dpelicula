import io
import os
import re
from datetime import datetime, timedelta

import psycopg
import pytest
from fastapi.testclient import TestClient
from PIL import Image

from dpelicula import correo
from dpelicula.app import crear_app

DIRECCION = os.environ.get("BASE_PRUEBAS", "postgresql://postgres:dpel@127.0.0.1:5461/dpel")
CLAVE = "Butaca*7"
LUNES = datetime(2026, 3, 2, 9, 0)
PELICULA = {
    "titulo": "El chico", "resumen": "Un vagabundo cría a un bebé.", "calificacion": 8.3, "estado": "en cartelera", "generos": ["Comedia"],
    "directores": ["Charles Chaplin"], "actores": ["Jackie Coogan"], "minutos": 68, "taquilla": 2_500_000,
}  # fmt: skip


class Cine:
    """La API con un reloj que se mueve a mano y un buzón para leer los correos."""

    def __init__(self) -> None:
        self.ahora = LUNES
        self.buzon: list[tuple[str, str, str]] = []
        with psycopg.connect(DIRECCION, autocommit=True) as c:
            c.execute("DROP SCHEMA public CASCADE")
            c.execute("CREATE SCHEMA public")
        self.app = crear_app(DIRECCION, False, lambda: self.ahora)
        self.base = self.app.state.base

    def cliente(self, sesion: str | None = None) -> TestClient:
        return TestClient(self.app, headers={"Authorization": f"Bearer {sesion}"} if sesion else {})

    def codigo(self, para: str) -> str:
        return next(re.search(r"\b\d{6}\b", texto)[0] for a, _, texto in reversed(self.buzon) if a == para)

    def persona(self, correo_: str = "ana@example.com", rol: str = "cliente") -> TestClient:
        c = self.cliente()
        assert c.post("/cuentas", json={"correo": correo_, "clave": CLAVE}).status_code == 201
        r = c.post("/cuentas/verificar", json={"correo": correo_, "codigo": self.codigo(correo_)})
        assert r.status_code == 201, r.text
        self.base.hacer("UPDATE cuentas SET rol = %s WHERE correo = %s", rol, correo_)
        c.headers["Authorization"] = f"Bearer {r.json()['sesion']}"
        return c

    def dormir(self, **t) -> None:
        self.ahora += timedelta(**t)


@pytest.fixture
def cine(monkeypatch):
    nuevo = Cine()
    monkeypatch.setattr(correo, "enviar", lambda *a: nuevo.buzon.append(a))
    yield nuevo
    nuevo.base.cerrar()


@pytest.fixture
def admin(cine):
    return cine.persona("jefa@example.com", "admin")


@pytest.fixture
def funcion(cine, admin) -> dict:
    """Una sala de 3 x 4 con «El chico» hoy a las 18:00."""
    p = admin.post("/peliculas", json=PELICULA).json()
    s = admin.post("/salas", json={"nombre": "Sala 1", "tipo": "3D", "filas": 3, "columnas": 4}).json()
    r = admin.put("/cartelera", json={"desde": "2026-03-02", "dias": 1, "celdas": [{"pelicula": p["id"], "sala": s["id"], "hora": "18:00"}]})
    assert r.json() == {"creadas": 1, "saltadas": 0}
    return admin.get("/funciones").json()[0]


def foto(ancho: int = 1200, alto: int = 1800, formato: str = "PNG") -> bytes:
    salida = io.BytesIO()
    Image.new("RGB", (ancho, alto), "#f4b33c").save(salida, formato)
    return salida.getvalue()
