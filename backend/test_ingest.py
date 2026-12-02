"""Run with: python test_ingest.py (no model or database needed)."""

from ingest import chunks, parse

SAMPLE = """---
title: "Order 362"
original_file: "arrete-362.pdf"
extraction_status: "text_extracted_review"
---

# Order 362 — page-indexed text

## Source PDF page 1

Article 1. Premier texte.

## Source PDF page 2

Article 2. Deuxième texte ؟ Suite.
"""

meta, pages = parse(SAMPLE)
assert meta["original_file"] == "arrete-362.pdf", meta
assert meta["extraction_status"] == "text_extracted_review"
assert [p for p, _ in pages] == [1, 2], pages
assert "Premier" in pages[0][1] and "Deuxième" in pages[1][1]

long = " ".join(f"Phrase numéro {i}." for i in range(200))
parts = chunks(long, max_chars=300)
assert len(parts) > 1
assert all(len(p) <= 320 for p in parts), max(map(len, parts))
assert parts[0].split()[-3:] == parts[1].split()[:3], "one sentence of overlap"
assert chunks("Une ؟ Deux") == ["Une ؟ Deux"]  # single chunk under the limit

print("ok")
