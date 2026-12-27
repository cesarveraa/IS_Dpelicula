FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app/servidor
COPY servidor/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY datos /app/datos
COPY servidor/dpelicula dpelicula
RUN useradd --system dpelicula
USER dpelicula
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=4s --start-period=30s \
  CMD python -c "import urllib.request as u; u.urlopen('http://127.0.0.1:8000/salud', timeout=3)"
CMD ["uvicorn", "--factory", "dpelicula.app:crear_app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]
