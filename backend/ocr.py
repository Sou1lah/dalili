"""Re-extract scanned or badly extracted PDFs with Gemini, page by page.

Usage (from backend/, with .env loaded):  python ocr.py algeria-order-371-2014-discipline [more ids...]
Downloads the official PDF from the page file's source_url, checks its SHA-256, transcribes 4 pages per
request, and rewrites knowledge_base/pages/<id>.pages.md with extraction_status "gemini_ocr_review".
Review a sample page against the PDF before indexing (python ingest.py).
"""

import base64
import hashlib
import os
import re
import sys
import time
from pathlib import Path

import httpx

from rag import KB_DIR

API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
MODELS = [os.getenv("OCR_MODEL", "gemini-3.5-flash"), os.getenv("LLM_MODEL", "gemini-3.5-flash-lite")]
BATCH = int(os.getenv("OCR_BATCH", "4"))  # 1 page per request avoids most RECITATION blocks
PROMPT = """Transcribe pages {first} to {last} of this official Algerian document exactly, in its original
language (Arabic or French). Keep article numbers, dates and lists. Do not translate, summarize or comment.
Skip page headers and stamps that repeat on every page. Start each page with a line
"## Source PDF page N" (N = page number in the PDF), even for blank pages."""


def field(text, name):
    match = re.search(rf'^{name}: "?(.*?)"?$', text, re.M)
    return match.group(1) if match else ""


def gemini(pdf, first, last):
    body = {
        "contents": [{"parts": [
            {"inline_data": {"mime_type": "application/pdf", "data": base64.b64encode(pdf).decode()}},
            {"text": PROMPT.format(first=first, last=last)},
        ]}],
        "generationConfig": {"temperature": 0, "maxOutputTokens": 32768},
    }
    for attempt in range(6):
        model = MODELS[min(attempt // 3, 1)]  # fall back to the lighter model if the main one keeps failing
        try:
            r = httpx.post(API.format(model=model), json=body, timeout=180,
                           headers={"x-goog-api-key": os.environ["LLM_API_KEY"]})
            if r.status_code == 200:
                candidate = (r.json().get("candidates") or [{}])[0]
                parts = candidate.get("content", {}).get("parts")
                if parts:
                    return "".join(p.get("text", "") for p in parts)
                # e.g. RECITATION on official legal texts: retry, then try the other model.
                print(f"  {model} pages {first}-{last}: no text ({candidate.get('finishReason')})")
            else:
                print(f"  {model} pages {first}-{last}: HTTP {r.status_code}")
        except httpx.HTTPError as error:
            print(f"  {model} pages {first}-{last}: {type(error).__name__}")
        time.sleep(15)
    raise SystemExit(f"giving up on pages {first}-{last}")


def run(source_id):
    path = Path(KB_DIR) / f"{source_id}.pages.md"
    text = path.read_text(encoding="utf-8")
    front = text[: text.index("\n---\n", 4) + 5]
    pdf = httpx.get(field(front, "source_url"), timeout=120, follow_redirects=True).content
    expected = field(front, "source_sha256")
    digest = hashlib.sha256(pdf).hexdigest()
    if expected and digest != expected:
        if os.getenv("ACCEPT_NEW_PDF") != "1":
            raise SystemExit(f"{source_id}: PDF at source_url changed (set ACCEPT_NEW_PDF=1 to use the new version)")
        print(f"  {source_id}: using the updated PDF published at source_url")
        front = front.replace(expected, digest)
        front = re.sub(r'^source_bytes: .*$', f'source_bytes: "{len(pdf)}"', front, flags=re.M)
    pages = int(field(front, "source_pages") or 1)
    body = ""
    for first in range(1, pages + 1, BATCH):
        last = min(first + BATCH - 1, pages)
        body += gemini(pdf, first, last).strip() + "\n\n"
        print(f"  {source_id}: pages {first}-{last} done")
    found = sorted({int(n) for n in re.findall(r"^## Source PDF page (\d+)", body, re.M)})
    if found != list(range(1, pages + 1)):
        print(f"  warning: page headings found {found}, expected 1-{pages}")
    front = re.sub(r'^extraction_status: .*$', 'extraction_status: "gemini_ocr_review"', front, flags=re.M)
    front = re.sub(r'^extracted_text_chars: .*$', f'extracted_text_chars: "{len(body)}"', front, flags=re.M)
    title = field(front, "title")
    path.write_text(f"{front}\n# {title} — page-indexed text (Gemini OCR, review before trusting)\n\n{body}", encoding="utf-8")
    print(f"{source_id}: {len(body)} chars")


if __name__ == "__main__":
    for source_id in sys.argv[1:]:
        run(source_id)
