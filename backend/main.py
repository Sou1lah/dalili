import logging
import time
from typing import Literal

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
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
