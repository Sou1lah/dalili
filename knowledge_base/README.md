# Dalili RAG corpus

`CATALOG.md` lists the curated university and national source documents.
Converted documents live under `documents/`; `pages/` contains page-indexed
Markdown companions with source page headings for citation-aware retrieval.
Each file has YAML front matter containing its original URL, faculty/scope,
language, publication and retrieval dates, SHA-256, source page count, and
extraction status.

Prefer Badji Mokhtar University documents for Annaba-specific answers.
National rules are labeled as national references; other universities' rules
are comparison examples only and are not binding at Annaba. Verify answers
against the linked original source.

For RAG ingestion with page citations, ingest only `pages/*.pages.md` and do
not also ingest the corresponding full-document Markdown. Arabic scans with
little extracted text are marked `manual_ocr_required`; review OCR output
before using it. Moodle resources requiring login and course syllabi that
include instructor contact information are intentionally excluded.

The curated downloader is `scripts/dalili_crawler.py`. It follows
`robots.txt`, restricts requests to the listed university domains, rate-limits
requests, and uses temporary downloads so source binaries are not committed.
Refresh the corpus with Python, Poppler (`pdfinfo`/`pdftotext`), the pinned
crawler dependency, and the MarkItDown/PyMuPDF converter from the
`convert-pdf-to-md` skill:

```sh
python3 -m pip install -r scripts/requirements-crawler.txt
python3 scripts/dalili_crawler.py \
  --pdf-converter /path/to/convert_pdf_to_md.py \
  --converter-python /path/to/python-with-markitdown
```
