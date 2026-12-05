"""Self-check for routing, BM25 and the /v1/ask event stream, without network calls: python test_main.py"""
import json

from fastapi.testclient import TestClient

import main
import rag
from router import small_talk


def events(response):
    out = []
    for block in response.text.strip().split("\n\n"):
        name, data = block.split("\n")
        out.append((name.removeprefix("event: "), json.loads(data.removeprefix("data: "))))
    return out


# Router: short social messages only; real questions that start with a greeting go to the RAG.
assert small_talk("hey") == "greeting"
assert small_talk("Salam alaykum") == "greeting"
assert small_talk("السلام عليكم") == "greeting"
assert small_talk("merci beaucoup") == "thanks"
assert small_talk("شكرا") == "thanks"
assert small_talk("chkoun nta?") == "about"
assert small_talk("Qui es-tu ?") == "about"
assert small_talk("bonjour, comment se réinscrire ?") is None
assert small_talk("salam kifach nʿawed tasjil") is None
assert small_talk("How do I submit an appeal?") is None

# BM25 ranks the chunk that holds the exact term first.
bm = rag.Bm25(["recours devant le conseil de discipline article 9", "plateforme e-learning connexion", "bourse"])
scores = bm.scores("article 9 recours")
assert scores.index(max(scores)) == 0 and scores[2] == 0

# Citation tags that point at no source are removed.
assert rag._clean("1. Déposer le recours. [S2] [S7]", 3) == "1. Déposer le recours. [S2]"

main.ensure_index = lambda: None
client = TestClient(main.app)

# Greeting: answered without planning or retrieval.
rag.plan = lambda q, h=(): (_ for _ in ()).throw(AssertionError("greeting must not call the LLM"))
ev = events(client.post("/v1/ask", json={"question": "hi", "language": "en"}))
assert ev[0] == ("sources", {"found": False, "intent": "greeting", "sources": []})
assert "Dalili" in ev[1][1]["text"] and ev[2] == ("complete", {"found": False, "intent": "greeting"})

# Off-topic: refused after the scope check.
rag.plan = lambda q, h=(): ("off", q)
ev = events(client.post("/v1/ask", json={"question": "Who won the World Cup?", "language": "en"}))
assert ev[0][1]["intent"] == "off_topic" and ev[1][1]["text"] == rag.reply("off_topic", "en")


class Chunk:
    def __init__(self, text):
        self.choices = [type("C", (), {"delta": type("D", (), {"content": text})()})()]


# Answer: streamed line by line, with sources first and bad citations dropped.
rag.plan = lambda q, h=(): ("in", "comment déposer un recours")
rag.retrieve = lambda query, question: [("texte", {"file": "a.pdf", "page": 3, "title": "Arrêté 371"})]
rag._chat = lambda messages, **kw: iter([Chunk("1. Déposer "), Chunk("le recours. [S1]\n2. Attendre [S5]"), Chunk(".")])
ev = events(client.post("/v1/ask", json={"question": "Comment faire un recours ?", "language": "ar-DZ"}))
assert ev[0] == ("sources", {"found": True, "intent": "answer", "sources": [{"file": "a.pdf", "page": 3, "title": "Arrêté 371"}]})
assert "".join(p["text"] for n, p in ev if n == "token") == "1. Déposer le recours. [S1]\n2. Attendre ."
assert ev[-1] == ("complete", {"found": True, "intent": "answer"})

# Model says NOT_FOUND: no sources are shown.
rag._chat = lambda messages, **kw: iter([Chunk("NOT_FOUND")])
ev = events(client.post("/v1/ask", json={"question": "Frais de la résidence ?", "language": "fr"}))
assert ev[0][1]["intent"] == "not_found" and ev[0][1]["sources"] == []

# Follow-up history is accepted and passed through.
seen = {}
rag.plan = lambda q, h=(): (seen.setdefault("h", h), ("off", q))[1]
client.post("/v1/ask", json={"question": "et pour le master ?", "history": [{"question": "recours ?", "answer": "1. ..."}]})
assert seen["h"] == [{"question": "recours ?", "answer": "1. ..."}]

# Failure before streaming: clean 503.
rag.plan = lambda q, h=(): (_ for _ in ()).throw(RuntimeError())
assert client.post("/v1/ask", json={"question": "abc", "language": "fr"}).status_code == 503

# Transcription: WAV only, never stored.
rag.transcribe = lambda wav, lang: "kifach ndir recours"
wav = b"RIFF\x00\x00\x00\x00WAVE" + b"\x00" * 100
assert client.post("/v1/transcribe?language=fr", content=wav).json() == {"text": "kifach ndir recours"}
assert client.post("/v1/transcribe", content=b"not audio").status_code == 415

# Rate limit per client.
main.RATE_LIMIT = 2
main._recent.clear()
codes = [client.post("/v1/transcribe", content=wav).status_code for _ in range(3)]
assert codes == [200, 200, 429]
print("ok")
