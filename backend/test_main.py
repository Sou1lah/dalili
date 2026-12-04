"""Self-check for the /v1/ask event stream: python test_main.py"""
import json

from fastapi.testclient import TestClient

import main


def events(response):
    out = []
    for block in response.text.strip().split("\n\n"):
        name, data = block.split("\n")
        out.append((name.removeprefix("event: "), json.loads(data.removeprefix("data: "))))
    return out


main.ensure_index = lambda: None
client = TestClient(main.app)

main.rag.answer = lambda q, lang: ("1. Étape", [{"file": "a.pdf", "page": 3}])
r = client.post("/v1/ask", json={"question": "attestation", "language": "ar-DZ"})
assert r.status_code == 200 and r.headers["content-type"].startswith("text/event-stream")
assert events(r) == [
    ("sources", {"found": True, "sources": [{"file": "a.pdf", "page": 3}]}),
    ("token", {"text": "1. Étape"}),
    ("complete", {"found": True}),
]

main.rag.answer = lambda q, lang: (None, [])
ev = events(client.post("/v1/ask", json={"question": "météo", "language": "en"}))
assert ev[0] == ("sources", {"found": False, "sources": []}) and ev[2] == ("complete", {"found": False})
assert ev[1][1]["text"] == main.NOT_FOUND_TEXT["en"]


def boom(q, lang):
    raise RuntimeError


main.rag.answer = boom
assert client.post("/v1/ask", json={"question": "abc", "language": "fr"}).status_code == 503
print("ok")
