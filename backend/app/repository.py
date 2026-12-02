from collections.abc import Sequence

from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool


def _vector_literal(values: Sequence[float]) -> str:
    if not values or any(not isinstance(value, (float, int)) for value in values):
        raise ValueError("Embedding vector is empty or invalid.")
    return "[" + ",".join(str(float(value)) for value in values) + "]"


class RagRepository:
    def __init__(self, database_url: str):
        self._pool = ConnectionPool(
            conninfo=database_url,
            kwargs={"row_factory": dict_row},
            min_size=1,
            max_size=8,
            open=True,
        )

    def close(self) -> None:
        self._pool.close()

    def search(
        self,
        embedding: Sequence[float],
        query: str,
        institution: str,
        limit: int,
    ) -> list[dict]:
        with self._pool.connection() as connection:
            rows = connection.execute(
                """
                select * from public.search_chunks(
                    %s::vector(1536), %s, %s, %s
                )
                """,
                (_vector_literal(embedding), query, institution, limit),
            ).fetchall()
        return [dict(row) for row in rows]

    def consume_quota(
        self,
        actor_id: str,
        minute_limit: int,
        daily_limit: int,
    ) -> bool:
        with self._pool.connection() as connection:
            row = connection.execute(
                "select public.consume_api_quota(%s, %s, %s) as allowed",
                (actor_id, minute_limit, daily_limit),
            ).fetchone()
        return bool(row and row["allowed"])

