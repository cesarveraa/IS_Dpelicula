"""Contraseñas, sesiones y códigos."""

import hashlib
import hmac
import secrets


def cifrar(clave: str, sal: bytes | None = None) -> str:
    sal = sal or secrets.token_bytes(16)
    return f"{sal.hex()}:{hashlib.scrypt(clave.encode(), salt=sal, n=2**14, r=8, p=1).hex()}"


def coincide(clave: str, guardada: str) -> bool:
    return hmac.compare_digest(cifrar(clave, bytes.fromhex(guardada.split(":")[0])), guardada)


# Para tardar lo mismo cuando el correo no existe.
NADIE = cifrar(secrets.token_hex(8))


def huella(llave: str) -> str:
    return hashlib.sha256(llave.encode()).hexdigest()


def codigo() -> str:
    return f"{secrets.randbelow(10**6):06d}"


def falta_en_clave(clave: str) -> str | None:
    """Las mismas reglas que la app, en lib/cine.dart."""
    if len(clave) < 8:
        return "La contraseña debe tener al menos 8 caracteres."
    if not any(c.isupper() for c in clave):
        return "La contraseña debe tener una letra mayúscula."
    if not any(c.islower() for c in clave):
        return "La contraseña debe tener una letra minúscula."
    if not any(c.isdigit() for c in clave):
        return "La contraseña debe tener un número."
    if not any(c in "!@#$&*~" for c in clave):
        return "La contraseña debe tener un carácter especial (!@#$&*~)."
    return None
