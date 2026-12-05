import json
import logging
import os
import time
from collections import defaultdict, deque
from typing import Literal

from fastapi import FastAPI, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

import rag

log = logging.getLogger("uvicorn.error")
app = FastAPI(title="Dalili.dz API")
# The Android app does not need CORS; this only allows the web demo. Restrict before a public launch.
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["GET", "POST"], allow_headers=["*"])


class Source(BaseModel):
    file: str
    page: int


class AskIn(BaseModel):
    question: str = Field(min_length=3, max_length=500)
    lang: Literal["fr", "ar", "en"] = "fr"


class AskOut(BaseModel):
    found: bool
    answer: str = ""
    sources: list[Source] = []


@app.on_event("startup")
def ensure_index():
    # Free hosts wipe the disk on restart, so build the index when it is missing (a few seconds).
    try:
        rag._collection()
    except Exception:
        import ingest

        try:
            ingest.main()
        except Exception as error:
            # Keep serving /health; /ask returns 502 until the index exists.
            log.error("index build failed: %s", type(error).__name__)


@app.get("/health")
def health():
    return {"ok": True}


@app.post("/ask", response_model=AskOut)
def ask(body: AskIn):
    started = time.monotonic()
    try:
        text, sources = rag.answer(body.question, body.lang)
    except Exception as error:
        # Log the error type only, never the student's question.
        log.error("ask failed: %s", type(error).__name__)
        raise HTTPException(status_code=502, detail="answer service unavailable") from error
    log.info("ask lang=%s found=%s %.1fs", body.lang, text is not None, time.monotonic() - started)
    if text is None:
        return AskOut(found=False)
    return AskOut(found=True, answer=text, sources=sources)


class Turn(BaseModel):
    question: str = Field(max_length=500)
    answer: str = Field(max_length=4000)


class AskV1In(BaseModel):
    question: str = Field(min_length=1, max_length=500)
    language: Literal["ar", "ar-DZ", "fr", "en"] = "fr"
    # Earlier turns, used only to understand follow-up questions, never as a source of facts.
    history: list[Turn] = Field(default=[], max_length=4)


def _event(name, payload):
    return f"event: {name}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"


# shortcut: per-process memory, resets on restart and is not shared between instances; fine for one free instance.
_recent = defaultdict(deque)
RATE_LIMIT = int(os.getenv("RATE_LIMIT_PER_MINUTE", "20"))


def _check_rate(request: Request):
    # Render sits behind a proxy, so the client address is the first X-Forwarded-For entry.
    client = (request.headers.get("x-forwarded-for") or request.client.host or "?").split(",")[0].strip()
    now, hits = time.monotonic(), _recent[client]
    while hits and now - hits[0] > 60:
        hits.popleft()
    if len(hits) >= RATE_LIMIT:
        raise HTTPException(status_code=429, detail="too many requests")
    hits.append(now)


@app.post("/v1/ask")
def ask_v1(body: AskV1In, request: Request):
    """Server-sent events: one "sources" event, the answer as "token" events, then "complete"."""
    _check_rate(request)
    lang = body.language[:2]
    started = time.monotonic()
    events = rag.respond(body.question.strip(), lang, [t.model_dump() for t in body.history])
    try:
        # Routing and retrieval run before the first event, so their failures still get a clean 503.
        first = next(events)
    except Exception as error:
        log.error("ask failed: %s", type(error).__name__)
        raise HTTPException(status_code=503, detail="answer service unavailable") from error

    def stream():
        yield _event(*first)
        try:
            for name, payload in events:
                if name == "complete":
                    log.info("ask/v1 lang=%s intent=%s %.1fs", lang, payload.get("intent"), time.monotonic() - started)
                yield _event(name, payload)
        except Exception as error:
            log.error("ask stream failed: %s", type(error).__name__)
            yield _event("error", {"code": "generation_unavailable"})

    return StreamingResponse(stream(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})


MAX_AUDIO_BYTES = 2_500_000  # about 75 s of 16 kHz mono WAV


@app.post("/v1/transcribe")
async def transcribe(request: Request, language: Literal["ar", "fr", "en"] = "fr"):
    """Turn a recorded WAV question into text. The audio is never stored or logged."""
    _check_rate(request)
    audio = await request.body()
    if not audio or len(audio) > MAX_AUDIO_BYTES:
        raise HTTPException(status_code=413 if audio else 400, detail="send a WAV clip under 60 seconds")
    if audio[:4] != b"RIFF" or audio[8:12] != b"WAVE":
        raise HTTPException(status_code=415, detail="audio must be WAV")
    try:
        text = await run_in_threadpool(rag.transcribe, audio, language)
    except Exception as error:
        log.error("transcribe failed: %s", type(error).__name__)
        raise HTTPException(status_code=503, detail="transcription unavailable") from error
    return {"text": text}
