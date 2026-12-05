"""Retrieval, refusal gate and LLM call."""

import os
import time
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
KB_DIR = os.getenv("KB_DIR", str(HERE.parent / "knowledge_base" / "pages"))
DB_DIR = os.getenv("DB_DIR", str(HERE / "db"))
COLLECTION = "dalili"
# Changing the model means re-running ingest.py: never mix embedding models in one collection.
# Embeddings use the same OpenAI-compatible provider as the LLM, so no local model or torch is needed.
EMBED_MODEL = os.getenv("EMBED_MODEL", "gemini-embedding-001")
EMBED_DIM = int(os.getenv("EMBED_DIM", "768"))
# Cosine distance (0 = identical). Tune on the 30-question sheet.
# gemini-embedding-001: same-language questions sit at 0.29-0.42, cross-language (English/Arabic vs French
# documents) at 0.43-0.52, overlapping off-topic ones (0.47+). Keep the gate loose; the LLM refuses off-topic.
MAX_DISTANCE = float(os.getenv("MAX_DISTANCE", "0.55"))
TOP_K = 4
LANGUAGES = {"fr": "French", "ar": "Arabic", "en": "English"}
NOT_FOUND = "NOT_FOUND"

SYSTEM_PROMPT = f"""You are Dalili, an assistant for students of Algerian universities.
Answer ONLY from the CONTEXT passages. Never use outside knowledge.
Never invent dates, fees, deadlines, phone numbers or rules.
If the CONTEXT does not contain the answer, reply with exactly {NOT_FOUND} and nothing else.
Otherwise give short numbered steps, one per line ("1. ...").
Do not write source labels; the app shows sources itself.
Write the whole answer in {{language}}, even when the CONTEXT is in another language."""


def embed(texts):
    from openai import RateLimitError

    vectors = []
    for start in range(0, len(texts), 20):
        for attempt in range(6):
            try:
                batch = _llm().embeddings.create(
                    model=EMBED_MODEL, input=texts[start : start + 20], dimensions=EMBED_DIM
                )
                break
            except RateLimitError:
                if attempt == 5:
                    raise
                time.sleep(20)  # free tiers limit embeddings per minute
        vectors += [item.embedding for item in batch.data]
    return vectors


@lru_cache
def _collection():
    import chromadb

    return chromadb.PersistentClient(path=DB_DIR).get_collection(COLLECTION)


@lru_cache
def _llm():
    from openai import OpenAI

    return OpenAI(base_url=os.environ["LLM_BASE_URL"], api_key=os.environ["LLM_API_KEY"], timeout=30)


def retrieve(question):
    r = _collection().query(query_embeddings=embed([question]), n_results=TOP_K)
    return [
        (dist, doc, meta)
        for dist, doc, meta in zip(r["distances"][0], r["documents"][0], r["metadatas"][0])
        if dist <= MAX_DISTANCE
    ]


def answer(question, lang="fr"):
    """Return (text, sources), or (None, []) when the documents do not answer the question."""
    passages = retrieve(question)
    if not passages:
        return None, []
    context = "\n\n".join(f"[{m['file']} p.{m['page']}]\n{d}" for _, d, m in passages)
    # Some models (e.g. Gemini flash-lite) refuse too often unless allowed a little reasoning.
    extra = {"reasoning_effort": os.environ["LLM_REASONING_EFFORT"]} if os.getenv("LLM_REASONING_EFFORT") else {}
    reply = _llm().chat.completions.create(
        **extra,
        model=os.environ["LLM_MODEL"],
        temperature=0.1,
        max_tokens=1500,
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT.format(language=LANGUAGES.get(lang, "French"))},
            {
                "role": "user",
                "content": f"CONTEXT:\n{context}\n\nQUESTION: {question}",
            },
        ],
    )
    # The app renders one step per line, so drop blank lines.
    text = "\n".join(line.strip() for line in (reply.choices[0].message.content or "").splitlines() if line.strip())
    if not text or NOT_FOUND in text:
        return None, []
    # Sources come from retrieval metadata, never from the LLM text.
    sources = []
    for _, _, m in passages:
        ref = {"file": m["file"], "page": int(m["page"])}
        if ref not in sources:
            sources.append(ref)
    return text, sources[:3]
