"""Los correos de la cuenta. Sin CORREO_SERVIDOR se escriben en el registro del servidor."""

import logging
import os
import smtplib
from email.message import EmailMessage

registro = logging.getLogger("uvicorn.error")


def enviar(para: str, asunto: str, texto: str) -> None:
    servidor = os.environ.get("CORREO_SERVIDOR", "")
    if not servidor:
        registro.info("Correo para %s: %s\n%s", para, asunto, texto)
        return
    m = EmailMessage()
    m["From"], m["To"], m["Subject"] = os.environ.get("CORREO_DE", "Dpelículas <cine@example.com>"), para, asunto
    m.set_content(texto)
    host, _, puerto = servidor.partition(":")
    try:
        with smtplib.SMTP(host, int(puerto or 25), timeout=10) as s:
            if usuario := os.environ.get("CORREO_USUARIO"):
                s.starttls()
                s.login(usuario, os.environ["CORREO_CLAVE"])
            s.send_message(m)
    except (OSError, smtplib.SMTPException):
        # La cuenta queda creada: la persona puede pedir otro código.
        registro.exception("No se pudo enviar el correo a %s", para)
