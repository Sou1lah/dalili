import csv
import hashlib
import importlib.util
import json
import zipfile
from pathlib import Path

import pytest

from app.ingestion import TextPage, chunk_pages, load_reviewed_documents
from app.normalization import normalize_search_text

AUDIT_SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "audit_corpus.py"
AUDIT_SPEC = importlib.util.spec_from_file_location("dalili_audit_corpus", AUDIT_SCRIPT)
audit_corpus = importlib.util.module_from_spec(AUDIT_SPEC)
AUDIT_SPEC.loader.exec_module(audit_corpus)


def _manifest(path, file_id, **overrides):
    row = {
        "file_id": file_id,
        "provenance": "verified",
        "source_url": "https://www.univ-annaba.dz/reglement.pdf",
        "title": "Règlement des études",
        "issuer": "Université Badji Mokhtar",
        "institution_code": "UBMA",
        "language": "fr",
        "document_type": "regulation",
        "publication_date": "",
        "valid_from": "",
        "valid_to": "",
        "review_status": "approved",
    }
    row.update(overrides)
    with path.open("w", newline="", encoding="utf-8") as manifest:
        writer = csv.DictWriter(manifest, fieldnames=row)
        writer.writeheader()
        writer.writerow(row)


def test_reviewed_corpus_accepts_only_registry_domains(tmp_path):
    root = tmp_path / "downloads"
    root.mkdir()
    document = root / "rules.pdf"
    document.write_bytes(b"approved source document")
    file_id = hashlib.sha256(document.read_bytes()).hexdigest()
    manifest = tmp_path / "audit.csv"
    _manifest(manifest, file_id)
    registry = tmp_path / "sources.json"
    registry.write_text(
        json.dumps(
            {
                "approved_domains": [
                    {
                        "domain": "univ-annaba.dz",
                        "issuer": "UBMA",
                        "institution_code": "UBMA",
                        "source_type": "university",
                    }
                ]
            }
        ),
        encoding="utf-8",
    )

    documents, pending = load_reviewed_documents(manifest, root, registry)

    assert pending == 0
    assert len(documents) == 1
    assert documents[0].path == document
    assert documents[0].institution_code == "UBMA"

    _manifest(manifest, file_id, source_url="https://unofficial.example/reglement.pdf")
    with pytest.raises(ValueError, match="unapproved source domain"):
        load_reviewed_documents(manifest, root, registry)


def test_chunk_pages_keeps_article_and_page_citations():
    chunks = chunk_pages(
        [
            TextPage(2, "Article 12\n\nL'étudiant doit déposer le dossier."),
            TextPage(3, "Le service traite ensuite la demande."),
        ]
    )

    assert len(chunks) == 2
    assert chunks[0].article_ref == "12"
    assert chunks[0].page_start == chunks[0].page_end == 2
    assert chunks[1].page_start == chunks[1].page_end == 3


def test_chunk_pages_does_not_mix_adjacent_articles():
    chunks = chunk_pages(
        [
            TextPage(
                1,
                "Article 12\n\nFirst article text.\n\n"
                "Article 13\n\nSecond article text.",
            )
        ]
    )

    assert [chunk.article_ref for chunk in chunks] == ["12", "13"]
    assert "Second article" not in chunks[0].content


def test_search_normalization_handles_arabic_diacritics_and_variants():
    assert normalize_search_text("إِعَادَةُ تَسْجِيلْ") == "اعاده تسجيل"


def test_corpus_audit_preserves_unchanged_review_metadata(tmp_path, monkeypatch):
    root = tmp_path / "downloads"
    root.mkdir()
    document = root / "guide.docx"
    with zipfile.ZipFile(document, "w") as archive:
        archive.writestr(
            "word/document.xml",
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            "<w:body><w:p><w:r><w:t>Document officiel</w:t></w:r></w:p></w:body>"
            "</w:document>",
        )
    output = tmp_path / "corpus_audit.csv"
    monkeypatch.setattr(audit_corpus.shutil, "which", lambda _: "available")

    audit_corpus.inventory(root, output)
    with output.open(newline="", encoding="utf-8") as source:
        rows = list(csv.DictReader(source))
    rows[0].update(
        provenance="verified",
        source_url="https://univ-annaba.dz/guide.docx",
        title="Guide étudiant",
        issuer="UBMA",
        institution_code="UBMA",
        language="fr",
        document_type="guide",
        review_status="approved",
    )
    with output.open("w", newline="", encoding="utf-8") as destination:
        writer = csv.DictWriter(destination, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)

    audit_corpus.inventory(root, output)

    with output.open(newline="", encoding="utf-8") as source:
        refreshed = next(csv.DictReader(source))
    assert refreshed["review_status"] == "approved"
    assert refreshed["provenance"] == "verified"
    assert refreshed["source_url"] == "https://univ-annaba.dz/guide.docx"


def test_garbled_text_layer_is_sent_to_ocr():
    from app.ingestion import _needs_ocr

    assert _needs_ocr("")
    assert _needs_ocr("objectifdumemoiredemasterestdedevelopperchezlecandidat" * 6)
    assert _needs_ocr("Art・3；Les themes des memoires 面 doivent 柄 etre definis pour 日 repondre 江 aux 　 objectifs" * 2)
    assert not _needs_ocr(
        "Article 3 : Les thèmes des mémoires de master doivent être définis pour répondre "
        "aux objectifs pédagogiques de la formation et aux objectifs de recherche." * 2
    )


def test_embedding_retries_through_network_drops(monkeypatch):
    import httpx

    from app import ingestion

    monkeypatch.setattr(ingestion.time, "sleep", lambda _: None)
    calls = []

    class FlakyProvider:
        def embed_documents(self, texts):
            calls.append(1)
            if len(calls) < 3:
                raise httpx.ConnectError("Temporary failure in name resolution")
            return [[0.0]] * len(texts)

    assert ingestion._embed_with_retry(FlakyProvider(), ["a"]) == [[0.0]]
    assert len(calls) == 3
