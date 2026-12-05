"""Question routing, hybrid retrieval and the streamed LLM answer."""

import json
import math
import os
import re
import time
from collections import Counter
from functools import lru_cache
from pathlib import Path

from router import reply, small_talk, tokens

HERE = Path(__file__).resolve().parent
KB_DIR = os.getenv("KB_DIR", str(HERE.parent / "knowledge_base" / "pages"))
DB_DIR = os.getenv("DB_DIR", str(HERE / "db"))
COLLECTION = "dalili"
# Changing the model means re-running ingest.py: never mix embedding models in one collection.
# Embeddings use the same OpenAI-compatible provider as the LLM, so no local model or torch is needed.
EMBED_MODEL = os.getenv("EMBED_MODEL", "gemini-embedding-001")
EMBED_DIM = int(os.getenv("EMBED_DIM", "768"))
# Cosine distance (0 = identical). gemini-embedding-001: same-language questions sit at 0.29-0.42,
# cross-language (English/Arabic vs French documents) at 0.43-0.52, overlapping off-topic ones (0.47+).
# The gate stays loose; the scope check and the model's NOT_FOUND do the refusing.
MAX_DISTANCE = float(os.getenv("MAX_DISTANCE", "0.55"))
TOP_K = 4
CANDIDATES = 8
LANGUAGES = {"fr": "French", "ar": "Arabic", "en": "English"}
NOT_FOUND = "NOT_FOUND"

PLAN_PROMPT = """You route questions for Dalili, an assistant about procedures at Algerian universities:
registration and re-registration, exams and grades, transcripts and certificates, appeals, discipline,
scholarships, student housing, master's thesis, internships, plagiarism, student clubs, e-learning platforms.
Messages may be in French, Arabic, English or Algerian Darija (Arabic or Latin letters).
Reply with JSON only: {"scope": "in" or "off", "query": "..."}
- scope "off": the message has nothing to do with university life or procedures.
- query: a short, standalone search query IN FRENCH for the official documents. Resolve follow-ups
  such as "and for master?" using the earlier turns. Keep article and decree numbers.
  Translate the student's words faithfully: do not narrow the topic or add details they did not mention."""

ANSWER_PROMPT = f"""You are Dalili, an assistant for students of Algerian universities.
Answer ONLY from the numbered SOURCES. Never use outside knowledge.
Never invent dates, fees, deadlines, phone numbers or rules.
If the SOURCES contain nothing relevant, reply with exactly {NOT_FOUND} and nothing else.
If they answer only part of the question, answer that part and say what is missing.
Otherwise give short numbered steps, one per line ("1. ..."), and end each step with the source
it comes from, like [S1] or [S2].
Write the whole answer in {{language}}, even when the SOURCES are in another language."""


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


def _chat(messages, **kwargs):
    # Some models (e.g. Gemini flash-lite) refuse too often unless allowed a little reasoning.
    extra = {"reasoning_effort": os.environ["LLM_REASONING_EFFORT"]} if os.getenv("LLM_REASONING_EFFORT") else {}
    return _llm().chat.completions.create(model=os.environ["LLM_MODEL"], messages=messages, **extra, **kwargs)


class Bm25:
    """Okapi BM25 over the indexed chunks, for exact terms (article numbers, acronyms) that vectors miss."""

    def __init__(self, docs, k1=1.5, b=0.75):
        self.docs = [Counter(tokens(d)) for d in docs]
        self.lengths = [sum(d.values()) for d in self.docs]
        self.avg = sum(self.lengths) / max(len(self.docs), 1)
        df = Counter(w for d in self.docs for w in d)
        n = len(self.docs)
        self.idf = {w: math.log(1 + (n - f + 0.5) / (f + 0.5)) for w, f in df.items()}
        self.k1, self.b = k1, b

    def scores(self, query):
        words = set(tokens(query))
        out = []
        for doc, length in zip(self.docs, self.lengths):
            s = 0.0
            for w in words & doc.keys():
                tf = doc[w]
                s += self.idf[w] * tf * (self.k1 + 1) / (tf + self.k1 * (1 - self.b + self.b * length / self.avg))
            out.append(s)
        return out


@lru_cache
def _corpus():
    data = _collection().get(include=["documents", "metadatas"])
    return data["ids"], data["documents"], data["metadatas"], Bm25(data["documents"])


def plan(question, history=()):
    """Return (scope, French search query). Falls back to searching the raw question."""
    turns = "\n".join(f"Student: {t['question']}\nDalili: {t['answer'][:300]}" for t in history[-2:])
    try:
        out = _chat(
            [
                {"role": "system", "content": PLAN_PROMPT},
                {"role": "user", "content": f"Earlier turns:\n{turns or '(none)'}\n\nMessage: {question}"},
            ],
            temperature=0,
            max_tokens=200,
        ).choices[0].message.content or ""
        data = json.loads(re.search(r"\{.*\}", out, re.S).group(0))
        scope = "off" if data.get("scope") == "off" else "in"
        return scope, (data.get("query") or question).strip()
    except Exception:
        return "in", question


def retrieve(query, question):
    """Hybrid search: vectors for the French query and the original question, plus BM25, merged by rank."""
    ids, docs, metas, bm25 = _corpus()
    index = {i: n for n, i in enumerate(ids)}
    queries = [query] if query == question else [query, question]
    dense = _collection().query(query_embeddings=embed(queries), n_results=CANDIDATES)
    rrf, best_distance = Counter(), {}
    for ranked_ids, distances in zip(dense["ids"], dense["distances"]):
        for rank, (cid, dist) in enumerate(zip(ranked_ids, distances)):
            rrf[cid] += 1 / (60 + rank)
            best_distance[cid] = min(dist, best_distance.get(cid, 2.0))
    scores = bm25.scores(f"{query} {question}")
    lexical = sorted((n for n, s in enumerate(scores) if s > 0), key=lambda n: -scores[n])[:CANDIDATES]
    for rank, n in enumerate(lexical):
        rrf[ids[n]] += 1 / (60 + rank)
    strong_lexical = {ids[n] for n in lexical[:2]}
    passages, seen = [], set()
    for cid, _ in rrf.most_common():
        # Keep a chunk only with real evidence: a close vector match or a top keyword match.
        if best_distance.get(cid, 2.0) > MAX_DISTANCE and cid not in strong_lexical:
            continue
        meta = metas[index[cid]]
        key = (meta["file"], int(meta["page"]))
        if key in seen:
            continue
        seen.add(key)
        passages.append((docs[index[cid]], meta))
        if len(passages) == TOP_K:
            break
    return passages


def _sources(passages):
    return [{"file": m["file"], "page": int(m["page"]), "title": m.get("title") or m["file"]} for _, m in passages]


def _clean(line, count):
    """Drop citation tags that point at no source, so [S9] never shows up."""
    return re.sub(r"\[S(\d+)\]", lambda t: t.group(0) if 1 <= int(t.group(1)) <= count else "", line).strip()


def respond(question, lang="fr", history=()):
    """Yield (event, payload) pairs: one "sources", then "token"s, then "complete"."""
    lang = lang if lang in LANGUAGES else "fr"

    def fixed(intent, kind=None):
        yield "sources", {"found": False, "intent": intent, "sources": []}
        yield "token", {"text": reply(kind or intent, lang)}
        yield "complete", {"found": False, "intent": intent}

    kind = small_talk(question)
    if kind:
        yield from fixed("greeting", kind)
        return
    scope, query = plan(question, history)
    if scope == "off":
        yield from fixed("off_topic")
        return
    passages = retrieve(query, question)
    if not passages:
        yield from fixed("not_found")
        return
    context = "\n\n".join(f"[S{n}] {m.get('title', '')} ({m['file']}, p.{m['page']})\n{d}" for n, (d, m) in enumerate(passages, 1))
    stream = _chat(
        [
            {"role": "system", "content": ANSWER_PROMPT.format(language=LANGUAGES[lang])},
            {"role": "user", "content": f"SOURCES:\n{context}\n\nQUESTION: {question}"},
        ],
        temperature=0.1,
        max_tokens=1500,
        stream=True,
    )
    # Stream whole lines: the app shows one step per line, and a line can be checked before it is sent.
    buffer, started = "", False
    for chunk in stream:
        if not chunk.choices:
            continue
        buffer += chunk.choices[0].delta.content or ""
        *lines, buffer = buffer.split("\n")
        for line in lines:
            line = _clean(line, len(passages))
            if not line:
                continue
            if not started:
                if NOT_FOUND in line:
                    yield from fixed("not_found")
                    return
                started = True
                yield "sources", {"found": True, "intent": "answer", "sources": _sources(passages)}
                yield "token", {"text": line}
            else:
                yield "token", {"text": "\n" + line}
    tail = _clean(buffer, len(passages))
    if not started and (not tail or NOT_FOUND in tail):
        yield from fixed("not_found")
        return
    if not started:
        yield "sources", {"found": True, "intent": "answer", "sources": _sources(passages)}
        yield "token", {"text": tail}
    elif tail:
        yield "token", {"text": "\n" + tail}
    yield "complete", {"found": True, "intent": "answer"}


def answer(question, lang="fr"):
    """Non-streamed form for the older /ask route: (text, sources), or (None, []) when not answered."""
    text, sources, found = "", [], False
    for event, payload in respond(question, lang):
        if event == "sources":
            found, sources = payload["found"], payload["sources"]
        elif event == "token":
            text += payload["text"]
    return (text, [{"file": s["file"], "page": s["page"]} for s in sources]) if found else (None, [])


def transcribe(wav, lang="fr"):
    """Speech to text with the same Gemini model; students often mix Darija, Arabic and French."""
    import base64

    out = _chat(
        [
            {
                "role": "user",
                "content": [
                    {
                        "type": "text",
                        "text": "Transcribe this recorded question exactly as spoken, in the language(s) spoken "
                        f"(the app is set to {LANGUAGES.get(lang, 'French')}; Algerian Darija may mix Arabic and "
                        "French). Output only the transcript, with no comments. If there is no speech, output nothing.",
                    },
                    {"type": "input_audio", "input_audio": {"data": base64.b64encode(wav).decode(), "format": "wav"}},
                ],
            }
        ],
        temperature=0,
        max_tokens=300,
    )
    return (out.choices[0].message.content or "").strip()
