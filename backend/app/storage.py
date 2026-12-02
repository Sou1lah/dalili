import base64
import mimetypes
import time
from pathlib import Path
from urllib.parse import urljoin, urlsplit

import httpx


class StorageUploadError(RuntimeError):
    pass


class SupabaseStorage:
    _chunk_size = 6 * 1024 * 1024

    def __init__(
        self,
        project_url: str,
        api_key: str,
        bucket: str,
        storage_url: str | None = None,
    ):
        self._base_url = (storage_url or project_url).rstrip("/")
        self._api_key = api_key
        self._bucket = bucket

    def upload(self, path: Path, file_hash: str) -> str:
        extension = path.suffix.lower()
        object_name = f"{file_hash}{extension}"
        content_type = mimetypes.guess_type(path.name)[0] or "application/octet-stream"
        endpoint = f"{self._base_url}/storage/v1/upload/resumable"
        metadata = {
            "bucketName": self._bucket,
            "objectName": object_name,
            "contentType": content_type,
            "cacheControl": "3600",
        }
        encoded_metadata = ",".join(
            f"{key} {base64.b64encode(value.encode()).decode()}"
            for key, value in metadata.items()
        )
        headers = {
            "Authorization": f"Bearer {self._api_key}",
            "apikey": self._api_key,
            "Tus-Resumable": "1.0.0",
            "Upload-Length": str(path.stat().st_size),
            "Upload-Metadata": encoded_metadata,
            "x-upsert": "true",
        }

        with httpx.Client(
            timeout=httpx.Timeout(connect=10, read=90, write=90, pool=10)
        ) as client:
            try:
                response = client.post(endpoint, headers=headers)
            except httpx.HTTPError as error:
                raise StorageUploadError("Storage could not start upload.") from error
            if response.status_code not in (201, 202):
                raise StorageUploadError(
                    f"Storage could not start upload (HTTP {response.status_code})."
                )
            location = response.headers.get("Location")
            if not location:
                raise StorageUploadError("Storage returned no resumable upload URL.")
            upload_url = urljoin(endpoint + "/", location)
            parsed_upload_url = urlsplit(upload_url)
            parsed_base_url = urlsplit(self._base_url)
            if (
                parsed_upload_url.scheme != "https"
                or parsed_base_url.scheme != "https"
                or parsed_upload_url.hostname != parsed_base_url.hostname
            ):
                raise StorageUploadError("Storage returned an unexpected upload host.")

            offset = 0
            with path.open("rb") as source:
                while offset < path.stat().st_size:
                    source.seek(offset)
                    block = source.read(self._chunk_size)
                    if not block:
                        raise StorageUploadError("Source file ended before upload completed.")
                    patch_headers = {
                        "Authorization": f"Bearer {self._api_key}",
                        "apikey": self._api_key,
                        "Tus-Resumable": "1.0.0",
                        "Upload-Offset": str(offset),
                        "Content-Type": "application/offset+octet-stream",
                    }
                    for attempt in range(3):
                        try:
                            patched = client.patch(
                                upload_url,
                                headers=patch_headers,
                                content=block,
                            )
                        except httpx.HTTPError as error:
                            if attempt == 2:
                                raise StorageUploadError(
                                    "Storage upload failed after retries."
                                ) from error
                            remote_offset = self._get_offset(client, upload_url)
                            if remote_offset > offset:
                                if remote_offset > offset + len(block):
                                    raise StorageUploadError(
                                        "Storage returned an unexpected upload offset."
                                    )
                                offset = remote_offset
                                break
                            time.sleep(2**attempt)
                            continue

                        if patched.status_code == 409:
                            remote_offset = self._get_offset(client, upload_url)
                            if offset < remote_offset <= offset + len(block):
                                offset = remote_offset
                                break
                            raise StorageUploadError(
                                f"Storage chunk upload failed (HTTP {patched.status_code})."
                            )
                        if patched.status_code != 204:
                            raise StorageUploadError(
                                f"Storage chunk upload failed (HTTP {patched.status_code})."
                            )
                        try:
                            new_offset = int(patched.headers.get("Upload-Offset", "-1"))
                        except ValueError as error:
                            raise StorageUploadError(
                                "Storage returned an invalid upload offset."
                            ) from error
                        if new_offset != offset + len(block):
                            raise StorageUploadError("Storage returned an invalid upload offset.")
                        offset = new_offset
                        break

        return f"{self._bucket}/{object_name}"

    def _get_offset(self, client: httpx.Client, upload_url: str) -> int:
        try:
            response = client.head(
                upload_url,
                headers={
                    "Authorization": f"Bearer {self._api_key}",
                    "apikey": self._api_key,
                    "Tus-Resumable": "1.0.0",
                },
            )
        except httpx.HTTPError as error:
            raise StorageUploadError("Storage could not resume upload.") from error
        if response.status_code not in (200, 204):
            raise StorageUploadError(
                f"Storage could not resume upload (HTTP {response.status_code})."
            )
        try:
            offset = int(response.headers.get("Upload-Offset", "-1"))
        except ValueError as error:
            raise StorageUploadError("Storage returned an invalid upload offset.") from error
        if offset < 0:
            raise StorageUploadError("Storage returned an invalid upload offset.")
        return offset
