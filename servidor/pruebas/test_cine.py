import json
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

import pytest

from dpelicula.app import crear_app
from dpelicula.ejemplo import DATOS

from .conftest import DIRECCION, PELICULA, foto

RUTAS_ADMIN = [
    ("GET", "/cuentas"), ("POST", "/empleados"), ("PUT", "/cuentas/1"), ("DELETE", "/cuentas/1"), ("POST", "/salas"), ("PUT", "/salas/1"),
    ("DELETE", "/salas/1"), ("GET", "/opiniones"), ("PUT", "/cartelera"), ("GET", "/panel"),
]  # fmt: skip
RUTAS_PERSONAL = [
    ("POST", "/peliculas"), ("PUT", "/peliculas/1"), ("PUT", "/peliculas/1/afiche"), ("DELETE", "/peliculas/1"), ("GET", "/entradas"),
    ("PUT", "/entradas/1"), ("DELETE", "/entradas/1"),
]  # fmt: skip
PUBLICAS = {
    ("GET", "/peliculas"), ("GET", "/salas"), ("GET", "/funciones"), ("GET", "/funciones/{funcion}/ocupadas"), ("GET", "/imagenes/{identidad}"),
    ("GET", "/salud"), ("POST", "/cuentas"), ("POST", "/cuentas/verificar"), ("POST", "/cuentas/reenviar"), ("POST", "/sesiones"),
    ("DELETE", "/sesiones"), ("POST", "/clave/olvidada"), ("POST", "/clave/nueva"),
}  # fmt: skip


def butacas(*b):
    return {"butacas": [{"fila": f, "asiento": a} for f, a in b]}


def test_cada_rol_llega_hasta_donde_debe(cine, admin):
    ana, rub = cine.persona(), cine.persona("rub@example.com", "empleado")
    for metodo, ruta in RUTAS_ADMIN:
        assert ana.request(metodo, ruta).status_code == 403, ruta
        assert rub.request(metodo, ruta).status_code == 403, ruta
        assert admin.request(metodo, ruta).status_code != 403, ruta
    for metodo, ruta in RUTAS_PERSONAL:
        assert ana.request(metodo, ruta).status_code == 403, ruta
        assert rub.request(metodo, ruta).status_code != 403, ruta


def test_sin_sesion_solo_se_ve_lo_publico(cine):
    c = cine.cliente()
    vistas = 0
    for ruta, metodos in cine.app.openapi()["paths"].items():
        for metodo in metodos:
            if (metodo.upper(), ruta) not in PUBLICAS:
                vistas += 1
                concreta = ruta.replace("{cual}", "afiche").replace("{", "").replace("}", "")
                for palabra in ("pelicula", "sala", "cuenta", "entrada", "funcion"):
                    concreta = concreta.replace(f"/{palabra}/", "/1/") if f"{{{palabra}}}" in ruta else concreta
                    if ruta.endswith(f"{{{palabra}}}"):
                        concreta = concreta.removesuffix(palabra) + "1"
                assert c.request(metodo, concreta).status_code == 401, (metodo, ruta)
    assert vistas > 20


def test_comprar_y_volver_a_pedir_la_misma(cine, funcion):
    ana, luis = cine.persona(), cine.persona("luis@example.com")
    ruta = f"/funciones/{funcion['id']}/entradas"
    assert funcion["precio"] == 45 and funcion["libres"] == 12
    assert [(e["fila"], e["asiento"], e["precio"]) for e in ana.post(ruta, json=butacas((2, 2), (2, 3))).json()] == [(2, 2, 45), (2, 3, 45)]
    assert luis.post(ruta, json=butacas((2, 1), (2, 2))).status_code == 409
    # Si una no se puede, no se compra ninguna.
    assert luis.get(f"/funciones/{funcion['id']}/ocupadas").json() == [{"fila": 2, "asiento": 2}, {"fila": 2, "asiento": 3}]
    assert luis.get("/entradas/mias").json() == []
    assert luis.post(ruta, json=butacas((4, 1))).status_code == 422
    assert luis.post(ruta, json=butacas((1, 5))).status_code == 422
    assert luis.post(ruta, json=butacas()).status_code == 422
    assert luis.get("/funciones").json()[0]["libres"] == 10


def test_dos_personas_quieren_la_misma_butaca(cine, funcion):
    gente = [cine.persona(f"p{n}@example.com") for n in range(6)]
    with ThreadPoolExecutor(6) as varios:
        r = list(
            varios.map(
                lambda par: par[1].post(f"/funciones/{funcion['id']}/entradas", json=butacas((1, 1), (1, 2 + par[0] % 3))).status_code,
                enumerate(gente),
            )
        )
    assert sorted(r) == [201] + [409] * 5
    assert cine.base.uno("SELECT count(*) AS n FROM entradas")["n"] == 2


def test_no_se_compra_una_funcion_que_empezo(cine, funcion):
    ana = cine.persona()
    cine.ahora = datetime(2026, 3, 2, 18, 0)
    assert ana.get("/funciones").json() == []
    assert ana.post(f"/funciones/{funcion['id']}/entradas", json=butacas((1, 1))).status_code == 409


def test_se_opina_despues_de_ver(cine, admin, funcion):
    ana, luis = cine.persona(), cine.persona("luis@example.com")
    ana.post(f"/funciones/{funcion['id']}/entradas", json=butacas((1, 1)))
    ruta = f"/peliculas/{funcion['pelicula']}/opinion/mia"
    cine.ahora = datetime(2026, 3, 2, 19, 7)
    assert ana.put(ruta, json={"puntos": 5}).status_code == 403
    cine.dormir(minutes=1)
    assert ana.put(ruta, json={"puntos": 5}).status_code == 204
    assert ana.put(ruta, json={"puntos": 4}).status_code == 204
    assert ana.put(ruta, json={"puntos": 6}).status_code == 422
    assert luis.put(ruta, json={"puntos": 1}).status_code == 403
    assert [o["puntos"] for o in admin.get("/opiniones").json()] == [4]
    assert "ana" not in admin.get("/opiniones").text
    mia = ana.get("/entradas/mias").json()[0]
    assert mia["vista"] and mia["puntos"] == 4


def test_la_cartelera_reemplaza_menos_lo_vendido(cine, admin, funcion):
    p, s = funcion["pelicula"], funcion["sala"]
    otra = admin.post("/peliculas", json=PELICULA | {"titulo": "Otra", "minutos": 90}).json()["id"]

    def guardar(*celdas, desde="2026-03-02", dias=2):
        return admin.put(
            "/cartelera", json={"desde": desde, "dias": dias, "celdas": [dict(zip(("pelicula", "sala", "hora"), c, strict=True)) for c in celdas]}
        )

    cine.persona().post(f"/funciones/{funcion['id']}/entradas", json=butacas((1, 1)))
    # La de hoy a las 18:00 ya vendió: queda, y lo que se le cruza se salta. La de las 08:00 de hoy ya pasó.
    assert guardar((otra, s, "08:00"), (otra, s, "17:00"), (otra, s, "20:00")).json() == {"creadas": 4, "saltadas": 1}
    assert [(f["inicio"], f["pelicula"]) for f in admin.get("/funciones").json()] == [
        ("2026-03-02T18:00:00", p), ("2026-03-02T20:00:00", otra), ("2026-03-03T08:00:00", otra), ("2026-03-03T17:00:00", otra),
        ("2026-03-03T20:00:00", otra),
    ]  # fmt: skip
    assert guardar((otra, s, "10:00"), (p, s, "11:29")).status_code == 409
    assert guardar((otra, s, "10:00"), (p, s, "11:30"), dias=1, desde="2026-03-09").status_code == 200
    assert guardar((p, s, "23:30"), (p, s, "00:20"), desde="2026-03-12").status_code == 409
    assert guardar((p, s, "10:00"), desde="2026-03-01").status_code == 422
    assert guardar((999, s, "10:00")).status_code == 409
    admin.put(f"/peliculas/{otra}", json=PELICULA | {"estado": "muy pronto"})
    assert guardar((otra, s, "10:00")).status_code == 409
    # Un rechazo no toca lo que había.
    assert len(admin.get("/funciones").json()) == 7


def test_eliminar_peliculas_y_salas(cine, admin, funcion):
    p, s = funcion["pelicula"], funcion["sala"]
    e = cine.persona().post(f"/funciones/{funcion['id']}/entradas", json=butacas((3, 4))).json()[0]["id"]
    assert admin.delete(f"/peliculas/{p}").status_code == 409
    assert admin.delete(f"/salas/{s}").status_code == 409
    sala = {"nombre": "Sala 1", "tipo": "3D", "filas": 3, "columnas": 3}
    assert admin.put(f"/salas/{s}", json=sala).status_code == 409
    assert admin.delete(f"/entradas/{e}").status_code == 204
    assert admin.put(f"/salas/{s}", json=sala).json()["columnas"] == 3
    assert admin.post("/salas", json=sala).status_code == 409
    admin.put(f"/peliculas/{p}/afiche", content=foto())
    assert admin.delete(f"/peliculas/{p}").status_code == 204
    assert admin.get("/funciones").json() == [] and not cine.base.todos("SELECT 1 FROM imagenes")
    assert admin.delete(f"/peliculas/{p}").status_code == 404
    assert admin.delete(f"/salas/{s}").status_code == 204


def test_cambiar_una_entrada(cine, admin, funcion):
    ana = cine.persona()
    una, dos = ana.post(f"/funciones/{funcion['id']}/entradas", json=butacas((1, 1), (1, 2))).json()
    assert admin.put(f"/entradas/{una['id']}", json={"fila": 1, "asiento": 2, "precio": 45}).status_code == 409
    assert admin.put(f"/entradas/{una['id']}", json={"fila": 9, "asiento": 2, "precio": 45}).status_code == 422
    assert admin.put(f"/entradas/{una['id']}", json={"fila": 3, "asiento": 1, "precio": 22.5}).status_code == 204
    assert [(e["cliente"], e["fila"], e["precio"]) for e in admin.get("/entradas").json()] == [
        ("ana@example.com", 1, 45),
        ("ana@example.com", 3, 22.5),
    ]
    assert admin.put("/entradas/999", json={"fila": 1, "asiento": 1, "precio": 1}).status_code == 404
    assert dos["id"] != una["id"]


def test_las_imagenes_se_achican(admin, funcion):
    import io

    from PIL import Image

    for cual, ancho in (("afiche", 600), ("fondo", 933)):
        ruta = admin.put(f"/peliculas/{funcion['pelicula']}/{cual}", content=foto(2000, 3000)).json()[cual]
        assert Image.open(io.BytesIO(admin.get(ruta).content)).size[0] == ancho
    assert admin.put("/peliculas/999/afiche", content=foto()).status_code == 404


@pytest.mark.parametrize("mal", [{"calificacion": 11}, {"titulo": " "}, {"generos": []}, {"minutos": 0}, {"estado": "otro"}, {"taquilla": -1}])
def test_una_pelicula_mal_llena_no_entra(admin, mal):
    r = admin.post("/peliculas", json=PELICULA | mal)
    assert r.status_code == 422 and next(iter(mal)) in r.json()["detail"]


def test_el_cine_de_ejemplo(cine):
    cine.base.cerrar()
    datos = json.loads((DATOS / "ejemplos.json").read_text())
    for _ in range(2):  # encender otra vez no repite los datos
        app = crear_app(DIRECCION, True, lambda: datetime(2026, 3, 2, 9, 0))
        cine.app, cine.base = app, app.state.base
        r = cine.cliente().post("/sesiones", json={"correo": "admin@example.com", "clave": datos["clave"]}).json()
        admin = cine.cliente(r["sesion"])
        assert len(admin.get("/peliculas").json()) == 8
        assert len(admin.get("/funciones").json()) == 7 * 24
        cine.base.cerrar()
    app = crear_app(DIRECCION, False, lambda: datetime(2026, 3, 2, 9, 0))
    cine.app, cine.base = app, app.state.base
    admin = cine.cliente(r["sesion"])
    panel = admin.get("/panel").json()
    assert len(panel["por_dia"]) == 14
    assert panel["bien"] + panel["mal"] == sum(d["n"] for d in panel["por_dia"]) == sum(h["n"] for h in panel["por_hora"])
    assert sum(v["n"] for v in panel["ventas"]) == sum(len(e[5]) for e in datos["entradas"])
    assert next(g for g in panel["generos"] if g["nombre"] == "Terror") == {"nombre": "Terror", "n": 2, "promedio": 7.8}
    # Las opiniones de ejemplo cumplen la misma regla que las demás.
    assert not cine.base.todos(
        """SELECT 1 FROM opiniones o WHERE NOT EXISTS (SELECT 1 FROM entradas e JOIN funciones f ON f.id = e.funcion
           WHERE e.cuenta = o.cuenta AND f.pelicula = o.pelicula AND f.fin <= o.cuando)"""
    )
    assert not cine.base.todos(
        "SELECT 1 FROM entradas e JOIN funciones f ON f.id = e.funcion JOIN salas s ON s.id = f.sala WHERE e.asiento > s.columnas OR e.fila > s.filas"
    )
