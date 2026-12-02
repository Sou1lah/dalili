import httpx

from app.storage import SupabaseStorage


class FakeTusClient:
    def __init__(self, *, apply_then_timeout=False, **kwargs):
        self.offset = 0
        self.apply_then_timeout = apply_then_timeout
        self.patch_calls = 0

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, traceback):
        return False

    def post(self, url, headers):
        return httpx.Response(
            201,
            headers={"Location": "https://project.example/upload/session"},
        )

    def patch(self, url, headers, content):
        self.patch_calls += 1
        assert int(headers["Upload-Offset"]) == self.offset
        self.offset += len(content)
        if self.apply_then_timeout and self.patch_calls == 1:
            raise httpx.ReadTimeout("response lost")
        return httpx.Response(
            204,
            headers={"Upload-Offset": str(self.offset)},
        )

    def head(self, url, headers):
        return httpx.Response(
            204,
            headers={"Upload-Offset": str(self.offset)},
        )


def test_upload_handles_a_lost_chunk_response(tmp_path, monkeypatch):
    document = tmp_path / "guide.pdf"
    document.write_bytes(b"small approved PDF")
    client = FakeTusClient(apply_then_timeout=True)
    monkeypatch.setattr("app.storage.httpx.Client", lambda **kwargs: client)
    storage = SupabaseStorage(
        "https://project.example",
        "service-key",
        "university-documents",
    )

    stored_path = storage.upload(document, "a" * 64)

    assert stored_path == f"university-documents/{'a' * 64}.pdf"
    assert client.offset == document.stat().st_size
    assert client.patch_calls == 1
