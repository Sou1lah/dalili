import json
import logging
import time
from typing import Literal

from fastapi import FastAPI, HTTPException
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


class AskV1In(BaseModel):
    question: str = Field(min_length=3, max_length=500)
    language: Literal["ar", "ar-DZ", "fr", "en"] = "fr"


NOT_FOUND_TEXT = {
    "fr": "Je n'ai pas trouvé cette information dans les documents officiels.",
    "ar": "لم أجد هذه المعلومة في الوثائق الرسمية.",
    "en": "I could not find this in the official documents.",
}


def _event(name, payload):
    return f"event: {name}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"


@app.post("/v1/ask")
def ask_v1(body: AskV1In):
    """Server-sent events format used by the redesigned app; the answer arrives in one token event."""
    lang = body.language[:2]
    started = time.monotonic()
    try:
        text, sources = rag.answer(body.question, lang)
    except Exception as error:
        log.error("ask failed: %s", type(error).__name__)
        raise HTTPException(status_code=503, detail="answer service unavailable") from error
    log.info("ask/v1 lang=%s found=%s %.1fs", lang, text is not None, time.monotonic() - started)
    found = text is not None
    events = [
        _event("sources", {"found": found, "sources": sources if found else []}),
        _event("token", {"text": text if found else NOT_FOUND_TEXT[lang]}),
        _event("complete", {"found": found}),
    ]
    return StreamingResponse(iter(events), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})
