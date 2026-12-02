import argparse
import csv
import functools
import hashlib
import json
import math
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from dataclasses import dataclass
from datetime import date, datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit
from xml.etree import ElementTree

import psycopg
from google.genai.errors import APIError
from psycopg.rows import dict_row

from .gemini import GeminiProvider
from .normalization import normalize_search_text
from .settings import Settings
from .storage import StorageUploadError, SupabaseStorage

DOCUMENT_TYPES = {
    "regulation",
    "calendar",
    "form",
    "guide",
    "decree",
    "arrete",
    "circular",
    "notice",
    "course_material",
    "other",
}
LANGUAGES = {"ar", "ar-DZ", "fr", "en", "mixed", "unknown"}
ARTICLE_PATTERN = re.compile(
    r"(?im)^\s*(?:article|art\.|المادة)\s+([0-9٠-٩]+(?:[-/][0-9٠-٩]+)?)"
)


@dataclass(frozen=True)
class ReviewedDocument:
    file_id: str
    path: Path
    source_url: str
    title: str
    issuer: str
    institution_code: str | None
    language: str
    document_type: str
    publication_date: date | None
    valid_from: date | None
    valid_to: date | None
    source_type: str
    root_domain: str
    trust_level: str = "trusted"


@dataclass(frozen=True)
class TextPage:
    page_number: int | None
    text: str


@dataclass(frozen=True)
class Chunk:
    index: int
    content: str
    section_ref: str | None
    article_ref: str | None
    page_start: int | None
    page_end: int | None
    token_count: int


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def _root_domain(host: str, domains: list[dict]) -> dict | None:
    for entry in domains:
        domain = entry["domain"].lower()
        if host == domain or host.endswith(f".{domain}"):
            return entry
    return None


def load_reviewed_documents(
    manifest_path: Path,
    root: Path,
    registry_path: Path,
    include_unverified: bool = False,
) -> tuple[list[ReviewedDocument], int]:
    registry = json.loads(registry_path.read_text(encoding="utf-8"))
    domains = registry["approved_domains"]
    path_by_hash = {
        _sha256(path): path
        for path in root.iterdir()
        if path.is_file() and path.suffix.lower() in {".pdf", ".docx"}
    }

    approved = []
    pending_count = 0
    approved_hashes = set()
    with manifest_path.open(newline="", encoding="utf-8") as source:
        for row_number, row in enumerate(csv.DictReader(source), start=2):
            status = (row.get("review_status") or "").strip().lower()
            if status != "approved":
                pending_count += 1
                if include_unverified and status == "pending":
                    unverified = _unverified_document(row, path_by_hash)
                    if unverified is not None:
                        approved.append(unverified)
                continue
            file_id = (row.get("file_id") or "").strip().lower()
            path = path_by_hash.get(file_id)
            if path is None or not re.fullmatch(r"[0-9a-f]{64}", file_id):
                raise ValueError(f"Approved row {row_number} has no matching local file hash.")
            if (row.get("provenance") or "").strip().lower() != "verified":
                raise ValueError(f"Approved row {row_number} must have verified provenance.")
            if file_id in approved_hashes:
                raise ValueError(f"Approved row {row_number} duplicates an approved file hash.")
            approved_hashes.add(file_id)

            source_url = (row.get("source_url") or "").strip()
            parsed = urlsplit(source_url)
            if (
                parsed.scheme != "https"
                or not parsed.hostname
                or parsed.username
                or parsed.password
                or parsed.port not in (None, 443)
            ):
                raise ValueError(f"Approved row {row_number} must have a valid HTTPS source URL.")
            registered = _root_domain(parsed.hostname.lower(), domains)
            if registered is None:
                raise ValueError(f"Approved row {row_number} uses an unapproved source domain.")

            title = (row.get("title") or "").strip()
            issuer = (row.get("issuer") or registered["issuer"]).strip()
            language = (row.get("language") or "").strip()
            document_type = (row.get("document_type") or "").strip()
            if not title or not issuer:
                raise ValueError(f"Approved row {row_number} needs a title and issuer.")
            if language not in LANGUAGES or document_type not in DOCUMENT_TYPES:
                raise ValueError(
                    f"Approved row {row_number} has an unsupported language or document type."
                )
            institution = (
                (row.get("institution_code") or "").strip()
                or registered.get("institution_code")
                or None
            )
            if institution == "national":
                institution = None
            elif institution and institution != registered.get("institution_code"):
                raise ValueError(
                    f"Approved row {row_number} has an institution not allowed for its source."
                )

            def optional_date(field: str) -> date | None:
                value = (row.get(field) or "").strip()
                return date.fromisoformat(value) if value else None

            approved.append(
                ReviewedDocument(
                    file_id=file_id,
                    path=path,
                    source_url=source_url,
                    title=title,
                    issuer=issuer,
                    institution_code=institution,
                    language=language,
                    document_type=document_type,
                    publication_date=optional_date("publication_date"),
                    valid_from=optional_date("valid_from"),
                    valid_to=optional_date("valid_to"),
                    source_type=registered["source_type"],
                    root_domain=registered["domain"],
                )
            )
    return approved, pending_count


def _unverified_document(row: dict, path_by_hash: dict) -> ReviewedDocument | None:
    """Index a not-yet-reviewed file as untrusted so RAG works before provenance review."""
    file_id = (row.get("file_id") or "").strip().lower()
    path = path_by_hash.get(file_id)
    if path is None:
        return None
    text_chars = int(row.get("sample_text_chars") or 0)
    arabic_chars = int(row.get("sample_arabic_chars") or 0)
    language = (row.get("language") or "").strip()
    if language not in LANGUAGES:
        language = "ar" if text_chars and arabic_chars * 2 > text_chars else "fr"
    document_type = (row.get("document_type") or "").strip()
    return ReviewedDocument(
        file_id=file_id,
        path=path,
        source_url=f"local:{path.name}",
        title=(row.get("title") or "").strip() or path.stem.replace("_", " ")[:200],
        issuer=(row.get("issuer") or "").strip() or "Unverified source",
        institution_code=None,
        language=language,
        document_type=document_type if document_type in DOCUMENT_TYPES else "other",
        publication_date=None,
        valid_from=None,
        valid_to=None,
        source_type="other_official",
        root_domain="unverified.local",
        trust_level="untrusted",
    )


def _run(command: list[str], timeout: int = 120) -> str:
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"Timed out running {command[0]}.") from error
    if result.returncode:
        raise RuntimeError(f"{command[0]} failed with status {result.returncode}.")
    return result.stdout


@functools.cache
def _missing_ocr_languages() -> frozenset[str]:
    available = set(_run(["tesseract", "--list-langs"]).splitlines()[1:])
    return frozenset({"ara", "eng", "fra"} - available)


def _ocr_page(path: Path, page_number: int) -> str:
    required_tools = ("pdftoppm", "tesseract")
    if any(shutil.which(tool) is None for tool in required_tools):
        raise RuntimeError("Scanned page needs pdftoppm and Tesseract OCR.")
    missing = _missing_ocr_languages()
    if missing:
        raise RuntimeError(
            "Scanned Arabic/French page needs Tesseract language packs: "
            + ", ".join(sorted(missing))
        )
    with tempfile.TemporaryDirectory(prefix="dalili-ocr-") as directory:
        prefix = str(Path(directory) / "page")
        _run(
            [
                "pdftoppm",
                "-f",
                str(page_number),
                "-l",
                str(page_number),
                "-singlefile",
                "-png",
                "-r",
                "220",
                str(path),
                prefix,
            ],
            timeout=180,
        )
        return _run(
            ["tesseract", f"{prefix}.png", "stdout", "-l", "ara+fra+eng"],
            timeout=180,
        )


_CJK = re.compile(r"[\u3000-\u9fff\uff00-\uffef]")


def _needs_ocr(text: str) -> bool:
    """Empty pages and broken embedded OCR (no word spacing, stray CJK glyphs)."""
    stripped = text.strip()
    if len(stripped) < 50:
        return True
    letters = sum(char.isalpha() for char in stripped)
    spaces = stripped.count(" ")
    cjk = len(_CJK.findall(stripped))
    return cjk > 5 or (letters > 200 and spaces < letters / 25)


def extract_pdf_pages(path: Path) -> tuple[list[TextPage], bool, int]:
    if shutil.which("pdfinfo") is None or shutil.which("pdftotext") is None:
        raise RuntimeError("Install poppler-utils (pdfinfo and pdftotext) first.")
    info = _run(["pdfinfo", str(path)])
    page_match = re.search(r"^Pages:\s+(\d+)\s*$", info, re.MULTILINE)
    if page_match is None:
        raise RuntimeError("Could not read the PDF page count.")
    page_count = int(page_match.group(1))
    extracted = _run(["pdftotext", "-layout", "-enc", "UTF-8", str(path), "-"], timeout=180)
    text_pages = extracted.split("\f")
    if text_pages and not text_pages[-1].strip():
        text_pages.pop()
    text_pages += [""] * max(0, page_count - len(text_pages))

    pages = []
    ocr_used = False
    ocr_error: RuntimeError | None = None
    for page_number, text in enumerate(text_pages[:page_count], start=1):
        if _needs_ocr(text):
            try:
                text = _ocr_page(path, page_number)
                ocr_used = True
            except RuntimeError as error:
                ocr_error = error
                # Keep a short real page; drop a garbled text layer rather than index noise.
                if len(text.strip()) >= 50:
                    text = ""
        if text.strip():
            pages.append(TextPage(page_number, text))
    if not pages:
        if ocr_error is not None:
            raise ocr_error
        raise RuntimeError("No readable text could be extracted from the PDF.")
    return pages, ocr_used, page_count


def extract_docx_pages(path: Path) -> list[TextPage]:
    namespace = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    with zipfile.ZipFile(path) as archive:
        root = ElementTree.fromstring(archive.read("word/document.xml"))
    paragraphs = []
    for paragraph in root.iter(f"{namespace}p"):
        text = "".join(node.text or "" for node in paragraph.iter(f"{namespace}t"))
        if text.strip():
            paragraphs.append(text.strip())
    if not paragraphs:
        raise RuntimeError("No readable text could be extracted from the DOCX.")
    return [TextPage(None, "\n\n".join(paragraphs))]


def _split_long_text(text: str, max_chars: int, overlap_chars: int) -> list[str]:
    parts = []
    remaining = text.strip()
    while len(remaining) > max_chars:
        split_at = remaining.rfind(" ", 0, max_chars)
        if split_at < max_chars // 2:
            split_at = max_chars
        parts.append(remaining[:split_at].strip())
        remaining = remaining[max(0, split_at - overlap_chars) :].strip()
    if remaining:
        parts.append(remaining)
    return parts


def chunk_pages(
    pages: list[TextPage],
    max_chars: int = 3200,
    overlap_chars: int = 280,
) -> list[Chunk]:
    chunks = []
    active_section = None
    current_article = None
    for page in pages:
        pending = []
        pending_length = 0

        def flush() -> str:
            nonlocal pending, pending_length
            content = "\n\n".join(pending).strip()
            if content:
                chunks.append(
                    Chunk(
                        index=len(chunks),
                        content=content,
                        section_ref=active_section,
                        article_ref=current_article,
                        page_start=page.page_number,
                        page_end=page.page_number,
                        token_count=max(1, math.ceil(len(content) / 4)),
                    )
                )
            pending = []
            pending_length = 0
            return content

        page_text = page.text.replace("\r\n", "\n").replace("\r", "\n")
        paragraphs = [part.strip() for part in re.split(r"\n\s*\n", page_text) if part.strip()]
        for paragraph in paragraphs:
            heading = re.match(r"^\s*#{1,4}\s+(.+)$", paragraph)
            if heading:
                flush()
                active_section = heading.group(1).strip()[:300]
                continue
            article_match = ARTICLE_PATTERN.match(paragraph)
            if article_match and article_match.group(1) != current_article:
                flush()
                current_article = article_match.group(1)
            for piece in _split_long_text(paragraph, max_chars, overlap_chars):
                if pending and pending_length + len(piece) + 2 > max_chars:
                    content = flush()
                    carry = content[-overlap_chars:].strip()
                    pending = [carry] if carry else []
                    pending_length = len(carry)
                pending.append(piece)
                pending_length += len(piece) + 2
        flush()
    return chunks


def _embedding_text(document: ReviewedDocument, chunk: Chunk) -> str:
    section = chunk.section_ref or "none"
    return normalize_search_text(
        f"Title: {document.title}\n"
        f"Section: {section}\n"
        f"Article: {chunk.article_ref or 'none'}\n"
        f"Text:\n{chunk.content}"
    )


def _error_code(error: Exception) -> str:
    if isinstance(error, APIError):
        return "google_api_failed"
    if isinstance(error, StorageUploadError):
        return "storage_upload_failed"
    if isinstance(error, psycopg.Error):
        return "database_failed"
    if isinstance(error, (zipfile.BadZipFile, ElementTree.ParseError)):
        return "invalid_docx"
    if isinstance(error, ValueError):
        return "invalid_document_metadata"
    if isinstance(error, OSError):
        return "file_io_failed"
    if isinstance(error, RuntimeError):
        message = str(error)
        if "Tesseract language packs" in message:
            return "ocr_languages_missing"
        if "pdftoppm and Tesseract" in message:
            return "ocr_tools_missing"
        if "PDF" in message or "DOCX" in message:
            return "document_extraction_failed"
        return "ingestion_step_failed"
    return "unexpected_ingestion_error"


def _with_text_title(document: ReviewedDocument, pages: list[TextPage]) -> ReviewedDocument:
    from dataclasses import replace

    for line in pages[0].text.splitlines():
        line = " ".join(line.split())
        if sum(char.isalpha() for char in line) >= 12:
            return replace(document, title=line[:160])
    return document


# shortcut: fixed free-tier pacing (~25k tokens/min); raise or remove on a paid Gemini tier.
_TOKENS_PER_MINUTE = 25_000


def _embed_with_retry(provider: GeminiProvider, texts: list[str]) -> list[list[float]]:
    for attempt in range(8):
        try:
            return provider.embed_documents(texts)
        except APIError as error:
            if error.code not in (429, 500, 503) or attempt == 7:
                raise
            reason = f"rate-limited ({error.code})"
        except Exception as error:
            # Network drops (DNS, connection reset) surface as the HTTP client's own
            # exception types; wait them out instead of stopping the whole run.
            if not type(error).__module__.startswith(("httpx", "httpcore", "ssl", "socket")) or attempt == 7:
                raise
            reason = f"network error ({type(error).__name__})"
        delay = min(120, 5 * 2**attempt)
        print(f"Embedding {reason}; retrying in {delay}s.", file=sys.stderr)
        time.sleep(delay)
    raise RuntimeError("unreachable")


def _vector_literal(values: list[float]) -> str:
    return "[" + ",".join(str(float(value)) for value in values) + "]"


def _index_document(
    connection: psycopg.Connection,
    document: ReviewedDocument,
    storage: SupabaseStorage | None,
    provider: GeminiProvider,
    settings: Settings,
) -> bool:
    exists = connection.execute(
        """
        select d.id,
          (select c.embedding_model from public.chunks c
           where c.document_id = d.id order by c.chunk_index limit 1) as embedding_model
        from public.documents d
        where d.file_hash = %s
        """,
        (document.file_id,),
    ).fetchone()
    if exists:
        if exists["embedding_model"] != settings.gemini_embedding_model:
            raise RuntimeError(
                "Embedding model changed; run a dedicated re-embedding migration."
            )
        return False

    if document.path.suffix.lower() == ".pdf":
        pages, ocr_used, page_count = extract_pdf_pages(document.path)
    elif document.path.suffix.lower() == ".docx":
        pages, ocr_used = extract_docx_pages(document.path), False
        page_count = None
    else:
        raise ValueError("Only PDF and DOCX files can be indexed.")
    if document.trust_level == "untrusted" and re.fullmatch(r"[0-9a-f]{8,}.*", document.title):
        document = _with_text_title(document, pages)
    chunks = chunk_pages(pages)
    if not chunks:
        raise RuntimeError("Document produced no searchable chunks.")

    embedding_inputs = [_embedding_text(document, chunk) for chunk in chunks]
    embeddings = []
    for start in range(0, len(embedding_inputs), 16):
        batch = embedding_inputs[start : start + 16]
        started = time.monotonic()
        embeddings.extend(_embed_with_retry(provider, batch))
        # Rough token estimate (Arabic tokenizes densely): stay under the per-minute quota.
        budget = sum(len(text) for text in batch) / 3 / _TOKENS_PER_MINUTE * 60
        time.sleep(max(0.1, budget - (time.monotonic() - started)))
    if len(embeddings) != len(chunks):
        raise RuntimeError("Embedding count does not match the document chunks.")

    if storage is not None:
        storage_path = storage.upload(document.path, document.file_id)
    else:
        storage_path = f"local:{document.path.name}"
    if document.trust_level == "untrusted":
        host = document.root_domain
    else:
        host = urlsplit(document.source_url).hostname
    if host is None:
        raise ValueError("The reviewed source URL has no host.")
    base_url = f"https://{host}"
    source_row = connection.execute(
        """
        insert into public.sources (name, host, base_url, source_type, is_approved)
        values (%s, %s, %s, %s, true)
        on conflict (host) do update
        set is_approved = true
        returning id
        """,
        (document.issuer, host, base_url, document.source_type),
    ).fetchone()
    source_id = source_row["id"]
    inserted = connection.execute(
        """
        insert into public.documents (
          source_id, source_url, title, issuer, institution_code, language,
          document_type, file_hash, storage_path, publication_date, valid_from,
          valid_to, document_status, review_status, page_count, ocr_used,
          extraction_model, trust_level
        )
        values (
          %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
          'active', 'approved', %s, %s, %s, %s
        )
        on conflict (file_hash) do nothing
        returning id
        """,
        (
            source_id,
            document.source_url,
            document.title,
            document.issuer,
            document.institution_code,
            document.language,
            document.document_type,
            document.file_id,
            storage_path,
            document.publication_date,
            document.valid_from,
            document.valid_to,
            page_count,
            ocr_used,
            "pdftotext+tesseract" if ocr_used else "pdftotext/docx-xml",
            document.trust_level,
        ),
    ).fetchone()
    if inserted is None:
        return False

    document_id = inserted["id"]
    connection.execute(
        """
        update public.documents
        set document_status = 'superseded', superseded_by = %s
        where source_id = %s and source_url = %s
          and id <> %s and document_status = 'active'
        """,
        (document_id, source_id, document.source_url, document_id),
    )
    for chunk, embedding in zip(chunks, embeddings, strict=True):
        connection.execute(
            """
            insert into public.chunks (
              document_id, chunk_index, content, section_ref, article_ref,
              page_start, page_end, language, token_count, embedding, embedding_model
            )
            values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s::vector(1536), %s)
            """,
            (
                document_id,
                chunk.index,
                chunk.content,
                chunk.section_ref,
                chunk.article_ref,
                chunk.page_start,
                chunk.page_end,
                document.language,
                chunk.token_count,
                _vector_literal(embedding),
                settings.gemini_embedding_model,
            ),
        )
    return True


def run_ingestion(
    manifest_path: Path,
    root: Path,
    registry_path: Path,
    settings: Settings,
    dry_run: bool,
    include_unverified: bool = False,
) -> int:
    reviewed, pending = load_reviewed_documents(
        manifest_path, root, registry_path, include_unverified
    )
    # Trusted documents first, so a daily embedding quota is spent on them first.
    reviewed.sort(key=lambda document: document.trust_level != "trusted")
    untrusted = sum(document.trust_level == "untrusted" for document in reviewed)
    print(
        f"Review manifest: {len(reviewed) - untrusted} trusted, {untrusted} untrusted, "
        f"{pending} pending/rejected. Source documents remain untouched."
    )
    if dry_run or not reviewed:
        if not reviewed:
            print("No approved documents; no embedding, upload, or database changes made.")
        return 0

    if not settings.database_dsn or not settings.gemini_key:
        raise RuntimeError("Indexing needs DATABASE_URL and GEMINI_API_KEY in the backend environment.")

    provider = GeminiProvider(settings)
    # Without Supabase (local development) originals stay on disk and are not uploaded.
    storage = None
    if settings.supabase_service_role_key is not None and settings.supabase_url:
        storage = SupabaseStorage(
            project_url=settings.supabase_url,
            api_key=settings.supabase_service_role_key.get_secret_value(),
            bucket=settings.supabase_storage_bucket,
            storage_url=settings.supabase_storage_url,
        )
    indexed = 0
    failed = 0
    try:
        with psycopg.connect(settings.database_dsn, row_factory=dict_row) as connection:
            run = connection.execute(
                """
                insert into public.ingestion_runs (files_seen, files_approved)
                values (%s, %s) returning id
                """,
                (len(reviewed) + pending, len(reviewed)),
            ).fetchone()
            run_id = run["id"]
            connection.commit()
            for document in reviewed:
                outcome = "skipped"
                error_code = None
                try:
                    with connection.transaction():
                        was_indexed = _index_document(
                            connection, document, storage, provider, settings
                        )
                    if was_indexed:
                        indexed += 1
                        outcome = "indexed"
                except (
                    APIError,
                    OSError,
                    RuntimeError,
                    ValueError,
                    psycopg.Error,
                    StorageUploadError,
                    zipfile.BadZipFile,
                    ElementTree.ParseError,
                ) as error:
                    failed += 1
                    outcome = "failed"
                    error_code = _error_code(error)
                    print(
                        f"Indexing failed for {document.file_id[:12]}: {error_code}",
                        file=sys.stderr,
                    )

                with connection.transaction():
                    connection.execute(
                        """
                        insert into public.ingestion_file_results
                          (run_id, file_hash, outcome, error_code)
                        values (%s, %s, %s, %s)
                        """,
                        (run_id, document.file_id, outcome, error_code),
                    )
            connection.execute(
                """
                update public.ingestion_runs
                set finished_at = %s, files_indexed = %s, files_failed = %s
                where id = %s
                """,
                (datetime.now(timezone.utc), indexed, failed, run_id),
            )
    finally:
        provider.close()
    print(f"Ingestion finished: {indexed} indexed, {failed} failed.")
    return 1 if failed else 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Index manually approved university documents.")
    parser.add_argument("--manifest", type=Path, default=Path("knowledge_base/corpus_audit.csv"))
    parser.add_argument("--root", type=Path, default=Path("knowledge_base/.downloads"))
    parser.add_argument("--registry", type=Path, default=Path("scripts/source_registry.json"))
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument(
        "--include-unverified",
        action="store_true",
        help="Also index pending files as untrusted (development).",
    )
    args = parser.parse_args()
    try:
        return run_ingestion(
            args.manifest,
            args.root,
            args.registry,
            Settings(),
            args.dry_run,
            args.include_unverified,
        )
    except (
        OSError,
        RuntimeError,
        ValueError,
    ) as error:
        print(f"Ingestion stopped safely: {error}", file=sys.stderr)
        return 1
    except psycopg.Error:
        print("Ingestion stopped safely: database_error", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
