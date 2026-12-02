#!/usr/bin/env python3
"""Create a non-destructive, content-minimizing inventory of local documents."""

import argparse
import csv
import hashlib
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree


ARABIC_RANGE = re.compile(r"[\u0600-\u06ff]")
PDF_EXTENSIONS = {".pdf"}
DOCX_EXTENSIONS = {".docx"}


def _run(command: list[str], *, timeout: int = 45) -> str:
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"Timed out running {command[0]}") from error
    if result.returncode:
        raise RuntimeError(
            f"{command[0]} exited with status {result.returncode}: "
            f"{result.stderr.strip()[:300]}"
        )
    return result.stdout


def _hash_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _pdf_metadata(path: Path) -> tuple[str, int, int]:
    info = _run(["pdfinfo", str(path)])
    page_match = re.search(r"^Pages:\s+(\d+)\s*$", info, re.MULTILINE)
    if page_match is None:
        raise RuntimeError("pdfinfo did not report a page count")

    sample = _run(["pdftotext", "-f", "1", "-l", "3", "-layout", str(path), "-"])
    sample = sample[:100_000]
    return (
        page_match.group(1),
        len(sample.strip()),
        len(ARABIC_RANGE.findall(sample)),
    )


def _docx_metadata(path: Path) -> tuple[str, int, int]:
    document_namespace = (
        "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    )
    with zipfile.ZipFile(path) as archive:
        root = ElementTree.fromstring(archive.read("word/document.xml"))
    text = "".join(
        node.text or ""
        for node in root.iter(f"{document_namespace}t")
    )
    sample = text[:100_000]
    return "unknown", len(sample.strip()), len(ARABIC_RANGE.findall(sample))


def inventory(root: Path, output: Path) -> tuple[int, int, int]:
    if not root.is_dir():
        raise ValueError(f"Document directory does not exist: {root}")
    if shutil.which("pdfinfo") is None or shutil.which("pdftotext") is None:
        raise RuntimeError("Install poppler-utils (pdfinfo and pdftotext) first.")

    files = sorted(path for path in root.iterdir() if path.is_file())
    output.parent.mkdir(parents=True, exist_ok=True)
    totals = {"pdf": 0, "docx": 0, "other": 0}
    total_bytes = 0
    review_fields = (
        "provenance",
        "source_url",
        "title",
        "issuer",
        "institution_code",
        "language",
        "document_type",
        "publication_date",
        "valid_from",
        "valid_to",
        "review_status",
    )
    previous_reviews = {}
    if output.is_file():
        with output.open(newline="", encoding="utf-8") as previous:
            for prior_row in csv.DictReader(previous):
                file_id = prior_row.get("file_id")
                if file_id:
                    previous_reviews[file_id] = prior_row

    with output.open("w", newline="", encoding="utf-8") as destination:
        writer = csv.DictWriter(
            destination,
            fieldnames=[
                "file_id",
                "kind",
                "bytes",
                "pages",
                "sample_text_chars",
                "sample_arabic_chars",
                "text_review",
                "provenance",
                "source_url",
                "title",
                "issuer",
                "institution_code",
                "language",
                "document_type",
                "publication_date",
                "valid_from",
                "valid_to",
                "review_status",
            ],
        )
        writer.writeheader()
        for path in files:
            extension = path.suffix.lower()
            size = path.stat().st_size
            total_bytes += size
            file_id = _hash_file(path)
            row = {
                "file_id": file_id,
                "bytes": size,
                "pages": "unknown",
                "sample_text_chars": 0,
                "sample_arabic_chars": 0,
                "text_review": "not_reviewed",
                "provenance": "unverified",
                "source_url": "",
                "title": "",
                "issuer": "",
                "institution_code": "",
                "language": "",
                "document_type": "",
                "publication_date": "",
                "valid_from": "",
                "valid_to": "",
                "review_status": "pending",
            }

            try:
                if extension in PDF_EXTENSIONS:
                    totals["pdf"] += 1
                    pages, text_chars, arabic_chars = _pdf_metadata(path)
                    row.update(
                        kind="pdf",
                        pages=pages,
                        sample_text_chars=text_chars,
                        sample_arabic_chars=arabic_chars,
                        text_review=(
                            "extracted_text_present"
                            if text_chars >= 80
                            else "ocr_or_manual_text_review_required"
                        ),
                    )
                elif extension in DOCX_EXTENSIONS:
                    totals["docx"] += 1
                    pages, text_chars, arabic_chars = _docx_metadata(path)
                    row.update(
                        kind="docx",
                        pages=pages,
                        sample_text_chars=text_chars,
                        sample_arabic_chars=arabic_chars,
                        text_review=(
                            "extracted_text_present"
                            if text_chars >= 80
                            else "manual_text_review_required"
                        ),
                    )
                else:
                    totals["other"] += 1
                    row.update(kind="unsupported", text_review="unsupported_type")
            except (
                OSError,
                RuntimeError,
                zipfile.BadZipFile,
                ElementTree.ParseError,
            ) as error:
                row.update(
                    kind="pdf" if extension in PDF_EXTENSIONS else "docx",
                    text_review=f"metadata_error:{type(error).__name__}",
                )
            previous = previous_reviews.get(file_id, {})
            row.update(
                {
                    field: previous[field]
                    for field in review_fields
                    if field in previous and field != "review_status"
                }
            )
            previous_status = previous.get("review_status")
            row["review_status"] = (
                previous_status
                if previous_status in {"approved", "rejected"}
                else "pending"
            )
            writer.writerow(row)

    return totals["pdf"], totals["docx"], total_bytes


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        type=Path,
        default=Path("knowledge_base/.downloads"),
        help="Directory containing original PDF/DOCX files.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("knowledge_base/corpus_audit.csv"),
        help="Path for the metadata-only audit CSV.",
    )
    args = parser.parse_args()

    try:
        pdf_count, docx_count, total_bytes = inventory(args.root, args.output)
    except (OSError, RuntimeError, ValueError) as error:
        print(f"Corpus audit failed: {error}", file=sys.stderr)
        return 1

    print(
        f"Audited {pdf_count} PDFs and {docx_count} DOCX files "
        f"({total_bytes:,} bytes). Provenance remains unverified; "
        f"no source files were changed. Inventory: {args.output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
