"""La base de datos: PostgreSQL."""

from pathlib import Path

from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

ESQUEMA = (Path(__file__).parent / "esquema.sql").read_text(encoding="utf-8")


class Base:
    def __init__(self, direccion: str) -> None:
        self._pool = ConnectionPool(direccion, min_size=1, max_size=10, open=True, kwargs={"row_factory": dict_row})
        with self.juntos() as c:
            # Dos servidores que encienden a la vez no crean las tablas al mismo tiempo.
            c.execute("SELECT pg_advisory_xact_lock(20240614)")
            c.execute(ESQUEMA)

    def juntos(self):
        """Una transacción: todo o nada."""
        return self._pool.connection()

    def todos(self, sql: str, *v) -> list[dict]:
        with self.juntos() as c:
            return c.execute(sql, v).fetchall()

    def uno(self, sql: str, *v) -> dict | None:
        with self.juntos() as c:
            return c.execute(sql, v).fetchone()

    def hacer(self, sql: str, *v) -> int:
        """Devuelve cuántas filas cambiaron."""
        with self.juntos() as c:
            return c.execute(sql, v).rowcount

    def cerrar(self) -> None:
        self._pool.close()
