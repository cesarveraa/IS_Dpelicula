"""Afiches, fondos y fotos de perfil."""

import io
import secrets
import warnings

from fastapi import HTTPException, Request
from PIL import Image, ImageOps, UnidentifiedImageError

MAX_BYTES, MAX_PIXELES = 6 * 1024 * 1024, 40_000_000


async def recibir(pedido: Request) -> bytes:
    """La imagen va tal cual en el cuerpo del pedido."""
    datos = bytearray()
    async for parte in pedido.stream():
        datos += parte
        if len(datos) > MAX_BYTES:
            raise HTTPException(413, "La imagen pesa demasiado. El máximo es 6 MB.")
    return bytes(datos)


def achicar(datos: bytes, lado: int) -> bytes:
    """Vuelve a guardar la imagen como JPEG. De paso se pierde la ubicación que ponen los teléfonos."""
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            foto = Image.open(io.BytesIO(datos), formats=("JPEG", "PNG", "WEBP"))
            if foto.width * foto.height > MAX_PIXELES:
                raise HTTPException(413, "La imagen es demasiado grande.")
            foto = ImageOps.exif_transpose(foto).convert("RGB")
            foto.thumbnail((lado, lado))
    except (UnidentifiedImageError, OSError, SyntaxError, ValueError, Image.DecompressionBombWarning):
        raise HTTPException(422, "No se pudo leer la imagen. Usa un archivo JPG, PNG o WebP.") from None
    salida = io.BytesIO()
    foto.save(salida, "JPEG", quality=84, optimize=True)
    return salida.getvalue()


def cambiar(c, tabla: str, columna: str, fila: int, jpeg: bytes) -> None:
    """Guarda la imagen nueva en su sitio y borra la anterior. `tabla` y `columna` las pone el código, nunca el pedido."""
    anterior = c.execute(f"SELECT {columna} AS id FROM {tabla} WHERE id = %s FOR UPDATE", (fila,)).fetchone()
    if not anterior:
        raise HTTPException(404, "Eso ya no existe.")
    nueva = secrets.token_hex(16)
    c.execute("INSERT INTO imagenes VALUES (%s, 'image/jpeg', %s)", (nueva, jpeg))
    c.execute(f"UPDATE {tabla} SET {columna} = %s WHERE id = %s", (nueva, fila))
    c.execute("DELETE FROM imagenes WHERE id = %s", (anterior["id"],))
