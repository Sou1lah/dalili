"""Index knowledge_base/pages/*.pages.md into ChromaDB. Run once, and again whenever the corpus changes."""

import re
from pathlib import Path

from rag import COLLECTION, DB_DIR, KB_DIR, embed

FRONT_MATTER = re.compile(r"\A---\n(.*?)\n---\n", re.S)
PAGE_HEADING = re.compile(r"^## Source PDF page (\d+)\s*$", re.M)
SENTENCE_END = re.compile(r"(?<=[.!?؟۔:;])\s+")  # also splits after the Arabic question mark


def parse(text):
    """Return (front-matter dict, [(page, body)]) for one page-indexed Markdown file."""
    match = FRONT_MATTER.match(text)
    meta = {}
    if match:
        for line in match.group(1).splitlines():
            key, sep, value = line.partition(":")
            if sep:
                meta[key.strip()] = value.strip().strip('"')
    parts = PAGE_HEADING.split(text[match.end() if match else 0 :])
    pages = [(int(parts[i]), parts[i + 1]) for i in range(1, len(parts) - 1, 2)]
    return meta, pages


def chunks(text, max_chars=900, overlap_sents=1):
    sents = [s for s in SENTENCE_END.split(" ".join(text.split())) if s]
    out, cur = [], []
    for s in sents:
        if cur and sum(len(x) for x in cur) + len(s) > max_chars:
            out.append(" ".join(cur))
            cur = cur[-overlap_sents:]  # keep one sentence of overlap
        cur.append(s)
    if cur:
        out.append(" ".join(cur))
    return out


def main():
    import chromadb

    ids, docs, metas = [], [], []
    for path in sorted(Path(KB_DIR).glob("*.pages.md")):
        meta, pages = parse(path.read_text(encoding="utf-8"))
        # Scans without reviewed OCR would add noise, see knowledge_base/README.md.
        if meta.get("extraction_status") not in ("text_extracted_review", "gemini_ocr_review"):
            print(f"skip {path.name}: {meta.get('extraction_status')}")
            continue
        source = meta.get("original_file") or path.name
        title = meta.get("title", "")
        for page, body in pages:
            for i, chunk in enumerate(chunks(body)):
                if len(chunk) < 40:
                    continue
                ids.append(f"{meta.get('source_id', path.stem)}-p{page}-{i}")
                docs.append(f"{title}\n{chunk}")  # title keeps short chunks in context
                metas.append({"file": source, "page": page, "title": title})
        print(f"read {path.name}")
    if not docs:
        raise SystemExit(f"No indexable pages found in {KB_DIR}")

    vectors = embed(docs)  # before touching the old index, so a failed run keeps it
    client = chromadb.PersistentClient(path=DB_DIR)
    try:
        client.delete_collection(COLLECTION)
    except Exception:
        pass  # first run: nothing to delete
    col = client.create_collection(COLLECTION, metadata={"hnsw:space": "cosine"})
    for start in range(0, len(docs), 500):
        end = start + 500
        col.add(ids=ids[start:end], documents=docs[start:end], metadatas=metas[start:end], embeddings=vectors[start:end])
    print(f"indexed {len(docs)} chunks into {DB_DIR}")


if __name__ == "__main__":
    main()
