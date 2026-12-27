import pytest

from .conftest import CLAVE, foto

ANA = "ana@example.com"


def entrar(c, correo=ANA, clave=CLAVE):
    return c.post("/sesiones", json={"correo": correo, "clave": clave})


@pytest.mark.parametrize("clave", ["Corta*1", "sinmayus*1", "SINMINUS*1", "SinNumero*", "SinEspecial1"])
def test_la_clave_cumple_las_reglas(cine, clave):
    assert cine.cliente().post("/cuentas", json={"correo": ANA, "clave": clave}).status_code == 422
    assert not cine.base.todos("SELECT 1 FROM cuentas")


def test_no_se_entra_sin_confirmar_el_correo(cine):
    c = cine.cliente()
    c.post("/cuentas", json={"correo": " Ana@Example.com ", "clave": CLAVE})
    assert entrar(c).status_code == 409
    codigo = cine.codigo(ANA)
    malo = "000000" if codigo != "000000" else "111111"
    assert c.post("/cuentas/verificar", json={"correo": ANA, "codigo": malo}).status_code == 422
    r = c.post("/cuentas/verificar", json={"correo": ANA, "codigo": codigo})
    assert r.json()["cuenta"]["rol"] == "cliente"
    assert c.post("/cuentas/verificar", json={"correo": ANA, "codigo": codigo}).status_code == 422
    assert entrar(c).status_code == 201
    assert CLAVE not in str(cine.base.todos("SELECT * FROM cuentas"))


def test_un_codigo_se_prueba_cinco_veces(cine):
    c = cine.cliente()
    c.post("/cuentas", json={"correo": ANA, "clave": CLAVE})
    codigo = cine.codigo(ANA)
    for n in range(5):
        c.post("/cuentas/verificar", json={"correo": ANA, "codigo": f"{(int(codigo) + n + 1) % 10**6:06d}"})
    assert c.post("/cuentas/verificar", json={"correo": ANA, "codigo": codigo}).status_code == 422
    # Pedir otro enseguida no manda más correos; pasado un minuto, sí.
    c.post("/cuentas/reenviar", json={"correo": ANA})
    assert len(cine.buzon) == 1
    cine.base.hacer("UPDATE codigos SET vence = vence - interval '61 seconds'")
    c.post("/cuentas/reenviar", json={"correo": ANA})
    assert c.post("/cuentas/verificar", json={"correo": ANA, "codigo": cine.codigo(ANA)}).status_code == 201


def test_un_codigo_vence(cine):
    c = cine.cliente()
    c.post("/cuentas", json={"correo": ANA, "clave": CLAVE})
    cine.base.hacer("UPDATE codigos SET vence = now()")
    assert c.post("/cuentas/verificar", json={"correo": ANA, "codigo": cine.codigo(ANA)}).status_code == 422


def test_tres_fallos_hacen_esperar_quince_minutos(cine):
    cine.persona()
    c = cine.cliente()
    for _ in range(3):
        cine.dormir(minutes=2)
        assert entrar(c, clave="otra").status_code == 403
    r = entrar(c)
    assert r.status_code == 429
    assert r.headers["retry-after"] == str(11 * 60)
    cine.dormir(minutes=10)
    assert entrar(c).headers["retry-after"] == "60"
    cine.dormir(minutes=1)
    assert entrar(c).status_code == 201


def test_entrar_bien_borra_la_cuenta_de_fallos(cine):
    cine.persona()
    c = cine.cliente()
    for _ in range(3):
        assert entrar(c, clave="otra").status_code == 403
        assert entrar(c, clave="otra").status_code == 403
        cine.dormir(seconds=1)
        assert entrar(c).status_code == 201
        cine.dormir(seconds=1)


def test_un_correo_que_no_existe_responde_igual(cine):
    cine.persona()
    c = cine.cliente()
    assert entrar(c, "nadie@example.com").json() == entrar(c, clave="otra").json()
    assert c.post("/clave/olvidada", json={"correo": "nadie@example.com"}).status_code == 202


def test_clave_olvidada_cierra_las_otras_sesiones(cine):
    vieja = cine.persona()
    c = cine.cliente()
    c.post("/clave/olvidada", json={"correo": ANA})
    pedido = {"correo": ANA, "codigo": cine.codigo(ANA), "clave": "floja"}
    assert c.post("/clave/nueva", json=pedido).status_code == 422
    # La clave floja no gasta el código.
    assert c.post("/clave/nueva", json=pedido | {"clave": "Nueva*123"}).status_code == 201
    assert vieja.get("/cuenta").status_code == 401
    assert entrar(c).status_code == 403
    assert entrar(c, clave="Nueva*123").status_code == 201


def test_el_codigo_de_verificar_no_cambia_la_clave(cine):
    c = cine.cliente()
    c.post("/cuentas", json={"correo": ANA, "clave": CLAVE})
    assert c.post("/clave/nueva", json={"correo": ANA, "codigo": cine.codigo(ANA), "clave": "Nueva*123"}).status_code == 422


def test_una_sesion_vence(cine):
    ana = cine.persona()
    cine.base.hacer("UPDATE sesiones SET vence = now()")
    assert ana.get("/cuenta").status_code == 401


def test_perfil_foto_y_salir(cine):
    ana = cine.persona()
    assert ana.put("/cuenta", json={"nombre": " Ana Rojas ", "telefono": "71500003", "direccion": ""}).json()["nombre"] == "Ana Rojas"
    una = ana.put("/cuenta/foto", content=foto()).json()["foto"]
    otra = ana.put("/cuenta/foto", content=foto()).json()["foto"]
    assert cine.cliente().get(una).status_code == 404
    assert cine.cliente().get(otra).headers["content-type"] == "image/jpeg"
    assert ana.put("/cuenta/foto", content=b"hola").status_code == 422
    assert ana.put("/cuenta/foto", content=b"x" * (6 * 1024 * 1024 + 1)).status_code == 413
    ana.delete("/sesiones")
    assert ana.get("/cuenta").status_code == 401


def test_el_personal_cambia_su_clave_al_entrar(cine, admin):
    nuevo = {"correo": "rub@example.com", "nombre": "Rubén", "ci": "6034417", "rol": "empleado"}
    assert admin.post("/empleados", json=nuevo).status_code == 201
    assert admin.post("/empleados", json=nuevo).status_code == 409
    temporal = cine.buzon[-1][2].split("temporal es ")[1].split()[0]
    r = entrar(cine.cliente(), nuevo["correo"], temporal).json()
    assert r["cuenta"]["cambiar_clave"]
    c = cine.cliente(r["sesion"])
    assert c.get("/entradas").status_code == 403
    assert c.put("/cuenta/clave", json={"actual": "otra", "nueva": "Propia*12"}).status_code == 403
    r = c.put("/cuenta/clave", json={"actual": temporal, "nueva": "Propia*12"}).json()
    assert cine.cliente(r["sesion"]).get("/entradas").status_code == 200


def test_siempre_queda_alguien_en_la_administracion(cine, admin):
    yo = admin.get("/cuenta").json()["id"]
    cambio = {"nombre": "Marta", "rol": "cliente"}
    assert admin.put(f"/cuentas/{yo}", json=cambio).status_code == 409
    assert admin.delete(f"/cuentas/{yo}").status_code == 409
    otra = cine.persona("otra@example.com").get("/cuenta").json()["id"]
    assert admin.put(f"/cuentas/{otra}", json=cambio | {"rol": "admin"}).status_code == 200
    assert admin.put(f"/cuentas/{yo}", json=cambio).status_code == 200
    assert admin.get("/cuentas").status_code == 403


def test_eliminar_una_cuenta(cine, admin, funcion):
    ana, luis = cine.persona(), cine.persona("luis@example.com")
    ana.post(f"/funciones/{funcion['id']}/entradas", json={"butacas": [{"fila": 1, "asiento": 1}]})
    luis.put("/cuenta/foto", content=foto())
    ids = {c["correo"]: c["id"] for c in admin.get("/cuentas").json()}
    assert admin.delete(f"/cuentas/{ids[ANA]}").status_code == 409
    assert admin.delete(f"/cuentas/{ids['luis@example.com']}").status_code == 204
    assert luis.get("/cuenta").status_code == 401
    assert not cine.base.todos("SELECT 1 FROM imagenes")
