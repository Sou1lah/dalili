import json
import logging
from contextlib import asynccontextmanager
from datetime import date
from typing import Literal

import httpx
import psycopg
from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.responses import StreamingResponse
from google.genai.errors import APIError
from pydantic import BaseModel, Field

from .gemini import GeminiProvider
from .repository import RagRepository
from .settings import Settings
from .templates import NOT_FOUND_MARKER, found_footer, not_found_text

logger = logging.getLogger("dalili.rag")


class AskRequest(BaseModel):
    question: str = Field(min_length=2, max_length=2000)
    language: Literal["ar", "ar-DZ", "fr", "en"]
    institution: str | None = Field(default=None, max_length=80)


def _event(name: str, payload: dict) -> str:
    return f"event: {name}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"


def _authenticate(
    authorization: str | None,
    settings: Settings,
) -> str:
    if settings.app_env == "development" and settings.allow_unauthenticated_local:
        return "local-development"
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="A valid sign-in is required.")
    if not settings.supabase_url or not settings.supabase_anon_key:
        raise HTTPException(
            status_code=503,
            detail="Supabase authentication is not configured on the backend.",
        )

    token = authorization.removeprefix("Bearer ").strip()
    if not token:
        raise HTTPException(status_code=401, detail="A valid sign-in is required.")
    try:
        response = httpx.get(
            f"{settings.supabase_url.rstrip('/')}/auth/v1/user",
            headers={
                "apikey": settings.supabase_anon_key.get_secret_value(),
                "Authorization": f"Bearer {token}",
            },
            timeout=5,
        )
    except httpx.HTTPError as error:
        logger.warning("Supabase authentication check failed: %s", type(error).__name__)
        raise HTTPException(
            status_code=503,
            detail="Sign-in verification is temporarily unavailable.",
        ) from error
    if response.status_code != 200:
        raise HTTPException(status_code=401, detail="A valid sign-in is required.")
    try:
        actor_id = response.json()["id"]
    except (ValueError, KeyError, TypeError) as error:
        raise HTTPException(status_code=401, detail="A valid sign-in is required.") from error
    if not isinstance(actor_id, str) or not actor_id:
        raise HTTPException(status_code=401, detail="A valid sign-in is required.")
    return actor_id


def _source_payload(item: dict) -> dict:
    publication_date = item.get("publication_date")
    if isinstance(publication_date, date):
        publication_date = publication_date.isoformat()
    url = item["source_url"]
    return {
        "title": item["title"],
        "issuer": item["issuer"],
        # Unreviewed local files have no public URL yet.
        "url": None if url.startswith("local:") else url,
        "trusted": item.get("trust_level", "trusted") == "trusted",
        "page_start": item.get("page_start"),
        "page_end": item.get("page_end"),
        "article_ref": item.get("article_ref"),
        "section_ref": item.get("section_ref"),
        "publication_date": publication_date,
    }


def create_app(
    settings: Settings | None = None,
    *,
    repository: RagRepository | None = None,
    provider: GeminiProvider | None = None,
) -> FastAPI:
    config = settings or Settings()
    injected_repository = repository is not None
    injected_provider = provider is not None

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        active_repository = repository
        active_provider = provider
        if active_repository is None and config.database_dsn:
            try:
                active_repository = RagRepository(config.database_dsn)
            except psycopg.Error as error:
                raise RuntimeError("Could not connect to the configured database.") from error
        if active_provider is None and config.gemini_key:
            active_provider = GeminiProvider(config)
        app.state.repository = active_repository
        app.state.provider = active_provider
        yield
        if not injected_repository and active_repository is not None:
            active_repository.close()
        if not injected_provider and active_provider is not None:
            active_provider.close()

    app = FastAPI(title="Dalili RAG API", version="0.1.0", lifespan=lifespan)

    @app.get("/health")
    def health(request: Request):
        missing = []
        if request.app.state.repository is None:
            missing.append("database")
        if request.app.state.provider is None:
            missing.append("gemini")
        return {"ready": not missing, "missing": missing}

    @app.post("/v1/ask")
    def ask(
        body: AskRequest,
        request: Request,
        authorization: str | None = Header(default=None),
    ):
        active_repository = request.app.state.repository
        active_provider = request.app.state.provider
        if active_repository is None or active_provider is None:
            raise HTTPException(
                status_code=503,
                detail="The RAG service is not configured yet.",
            )

        actor_id = _authenticate(authorization, config)
        try:
            if not active_repository.consume_quota(
                actor_id,
                config.max_requests_per_minute,
                config.max_requests_per_day,
            ):
                raise HTTPException(
                    status_code=429,
                    detail="Question limit reached. Try again later.",
                )
            embedding = active_provider.embed_query(body.question)
            matches = active_repository.search(
                embedding=embedding,
                query=body.question,
                institution=body.institution or config.default_institution,
                limit=8,
            )
        except APIError as error:
            logger.warning("Google AI retrieval request failed: %s", error.code)
            raise HTTPException(
                status_code=502,
                detail="The answer service is temporarily unavailable.",
            ) from error
        except psycopg.Error as error:
            logger.error("RAG database operation failed: %s", type(error).__name__)
            raise HTTPException(
                status_code=503,
                detail="The document search service is temporarily unavailable.",
            ) from error

        evidence = [
            item
            for item in matches
            if (
                item.get("vector_similarity") is not None
                and float(item["vector_similarity"]) >= config.min_retrieval_similarity
            )
            or (
                item.get("lexical_rank") is not None
                and int(item["lexical_rank"]) <= 2
            )
        ][:5]
        sources = [_source_payload(item) for item in evidence]

        has_unverified = any(not source["trusted"] for source in sources)

        def not_found():
            yield _event("sources", {"found": False, "sources": []})
            yield _event("token", {"text": not_found_text(body.language)})
            yield _event("complete", {"found": False, "template": "not_found"})

        def stream():
            if not evidence:
                yield from not_found()
                return
            # Hold back the start of the reply until we know it is not the refusal marker.
            buffered = ""
            started = False
            try:
                for text in active_provider.stream_answer(
                    body.question,
                    body.language,
                    evidence,
                ):
                    if not text:
                        continue
                    if started:
                        yield _event("token", {"text": text})
                        continue
                    buffered += text
                    if len(buffered.strip()) < len(NOT_FOUND_MARKER):
                        continue
                    if buffered.strip().startswith(NOT_FOUND_MARKER):
                        yield from not_found()
                        return
                    started = True
                    yield _event("sources", {"found": True, "sources": sources})
                    yield _event("token", {"text": buffered})
            except APIError as error:
                logger.warning("Google AI generation request failed: %s", error.code)
                yield _event("error", {"code": "generation_unavailable"})
                return
            if not started:
                if buffered.strip().startswith(NOT_FOUND_MARKER):
                    yield from not_found()
                    return
                if not buffered.strip():
                    yield _event("error", {"code": "empty_generation"})
                    return
                yield _event("sources", {"found": True, "sources": sources})
                yield _event("token", {"text": buffered})
            yield _event("token", {"text": found_footer(body.language, has_unverified)})
            yield _event("complete", {"found": True, "template": "found"})

        return StreamingResponse(
            stream(),
            media_type="text/event-stream",
            headers={
                "Cache-Control": "no-cache, no-transform",
                "X-Accel-Buffering": "no",
            },
        )

    return app


app = create_app()
