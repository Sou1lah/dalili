#!/usr/bin/env python3
"""
Dalili.dz document crawler.
Collects PDF/DOC/DOCX files from UBMA (univ-annaba.dz, all subdomains) and
national sources, deduplicates by hash, and writes manifest.csv for RAG.

Install:  pip install requests beautifulsoup4
Run:      python dalili_crawler.py
Output:   ./knowledge_base/*.md
"""
import hashlib, json, os, re, subprocess, time, zipfile
from collections import deque
from datetime import date
from urllib.parse import urljoin, urlparse, unquote
from urllib.robotparser import RobotFileParser
from xml.etree import ElementTree

import requests
from bs4 import BeautifulSoup

# ---- Configuration ---------------------------------------------------------
SEEDS = [
    "https://www.univ-annaba.dz",
    "https://elearning.univ-annaba.dz",
    "https://elearning-facsceg.univ-annaba.dz",
    "https://elearning-facll.univ-annaba.dz",
    "https://facschs.univ-annaba.dz",
    "https://facll.univ-annaba.dz",
    "https://www.mesrs.dz",
    "https://fac.umc.edu.dz/fse/fr/page~slug-texte-reg-g.php",
]
with open(SOURCE_REGISTRY, encoding="utf-8") as registry_file:
    ALLOWED_SUFFIXES = tuple(
        entry["domain"]
        for entry in json.load(registry_file)["approved_domains"]
    )
FILE_EXT = (".pdf", ".docx")
MAX_PAGES_PER_HOST = 60       # bounded first pass; raise only with permission
MAX_FILE_MB = 60
DELAY = 1.0                   # seconds between requests (be polite)
OUT = "knowledge_base"
DOWNLOADS = f"{OUT}/.downloads"
CRAWL_MANIFEST = f"{OUT}/crawl_manifest.jsonl"
SOURCE_REGISTRY = os.path.join(os.path.dirname(__file__), "source_registry.json")
HEADERS = {"User-Agent": "DaliliBot/0.1 (student hackathon project, Annaba)"}
FACULTIES = {
    "facschs": "Faculty of Humanities and Social Sciences",
    "facll": "Faculty of Letters and Languages",
    "facsceg": "Faculty of Economics, Commerce and Management Sciences",
    "factec": "Faculty of Technology",
    "facsct": "Faculty of Earth Sciences",
    "facdr": "Faculty of Law and Political Sciences",
    "facsc": "Faculty of Sciences",
    "facscm": "Faculty of Medicine",
}
# ---------------------------------------------------------------------------

os.makedirs(DOWNLOADS, exist_ok=True)
session = requests.Session()
session.headers.update(HEADERS)
robots = {}


def allowed(url):
    parsed = urlparse(url)
    host = (parsed.hostname or "").lower()
    try:
        port = parsed.port
    except ValueError:
        return False
    if parsed.scheme not in ("http", "https") or not any(
        host == suffix or host.endswith(f".{suffix}")
        for suffix in ALLOWED_SUFFIXES
    ) or parsed.username or parsed.password or port not in (None, 80, 443):
        return False
    base = f"{parsed.scheme}://{host}"
    if base not in robots:
        rp = RobotFileParser()
        rp.set_url(base + "/robots.txt")
        try:
            response = session.get(
                base + "/robots.txt", timeout=10, allow_redirects=False
            )
            if response.status_code == 404:
                rp.parse([])
            elif response.ok:
                rp.parse(response.text.splitlines())
            else:
                robots[base] = None
                return False
        except requests.RequestException:
            robots[base] = None
            return False
        robots[base] = rp
    rp = robots[base]
    return rp is not None and rp.can_fetch(HEADERS["User-Agent"], url)


def safe_get(url, **kwargs):
    current = url
    for _ in range(5):
        if not allowed(current):
            return None
        response = session.get(
            current, allow_redirects=False, **kwargs
        )
        if response.is_redirect:
            target = urljoin(current, response.headers.get("Location", ""))
            response.close()
            if not target or not allowed(target):
                return None
            current = target
            continue
        return response
    return None


def is_file_link(url):
    path = unquote(urlparse(url).path).lower()
    return path.endswith(FILE_EXT) or "mod/resource/view.php" in url or "pluginfile.php" in url


seen_pages, host_count = set(), {}
manifest = []
queue = deque(SEEDS)


def load_download_index():
    known_files = {}
    for path in sorted(os.scandir(DOWNLOADS), key=lambda entry: entry.name):
        if not path.is_file():
            continue
        digest = hashlib.sha256()
        with open(path.path, "rb") as source:
            for block in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(block)
        known_files[digest.hexdigest()] = path.path

    manifested_sources = {}
    if os.path.exists(CRAWL_MANIFEST):
        with open(CRAWL_MANIFEST, encoding="utf-8") as source:
            for line_number, line in enumerate(source, start=1):
                if not line.strip():
                    continue
                try:
                    record = json.loads(line)
                    digest = record["sha256"]
                    source_url = record["source_url"]
                except (json.JSONDecodeError, KeyError, TypeError) as error:
                    raise ValueError(
                        f"Invalid crawl manifest line {line_number}"
                    ) from error
                manifested_sources.setdefault(digest, set()).add(source_url)
    return known_files, manifested_sources


known_files, manifested_sources = load_download_index()


def save_manifest_record(record):
    with open(CRAWL_MANIFEST, "a", encoding="utf-8") as destination:
        destination.write(json.dumps(record, ensure_ascii=False) + "\n")


def save_file(url, referrer):
    try:
        r = safe_get(url, stream=True, timeout=60)
    except requests.RequestException as e:
        print("  ! download failed", url, e)
        return
    if r is None:
        print("  ! skipped redirect outside allowed sources", url)
        return
    ctype = r.headers.get("Content-Type", "").lower()
    if r.status_code != 200 or "text/html" in ctype:
        # Moodle resource pages may be HTML wrappers: let the crawler parse them
        if "text/html" in ctype and r.status_code == 200:
            queue.append(r.url)
        return
    limit = MAX_FILE_MB * 1024 * 1024
    try:
        if int(r.headers.get("Content-Length", "0")) > limit:
            return
    except ValueError:
        pass
    chunks = []
    size = 0
    for chunk in r.iter_content(chunk_size=1024 * 64):
        size += len(chunk)
        if size > limit:
            print("  ! skipped oversized file", r.url)
            return
        chunks.append(chunk)
    data = b"".join(chunks)
    is_pdf = data.startswith(b"%PDF-")
    is_docx = data.startswith(b"PK") and (
        urlparse(r.url).path.lower().endswith(".docx")
        or "wordprocessingml" in ctype
    )
    if not is_pdf and not is_docx:
        print("  ! skipped non-PDF/DOCX file", r.url)
        return
    h = hashlib.sha256(data).hexdigest()
    record = {
        "file": known_files.get(h),
        "source_url": r.url,
        "found_on": referrer,
        "host": urlparse(r.url).netloc,
        "sha256": h,
        "bytes": len(data),
        "downloaded": date.today().isoformat(),
        "kind": "PDF" if is_pdf else "DOCX",
    }
    if h in known_files:
        if r.url not in manifested_sources.get(h, set()):
            save_manifest_record(record)
            manifested_sources.setdefault(h, set()).add(r.url)
        return
    seen_hashes.add(h)
    name = os.path.basename(unquote(urlparse(r.url).path)) or h[:10]
    name = re.sub(r"[^A-Za-z0-9_.-]+", "_", name)[:120]
    if "." not in name:
        name += ".pdf" if is_pdf else ".docx"
    path = f"{DOWNLOADS}/{h[:8]}_{name}"
    with open(path, "wb") as f:
        f.write(data)
    record["file"] = path
    save_manifest_record(record)
    known_files[h] = path
    manifested_sources.setdefault(h, set()).add(r.url)
    manifest.append(record)
    print(f"  + {name} ({len(data)//1024} KB)")


def faculty_for(host):
    subdomain = host.split(".", 1)[0].replace("elearning-", "")
    if subdomain in FACULTIES:
        return FACULTIES[subdomain]
    if host.endswith("univ-annaba.dz"):
        return "University-wide / central service"
    return "National reference"


def detect_language(text):
    arabic = len(re.findall(r"[\u0600-\u06ff]", text))
    latin = len(re.findall(r"[A-Za-zÀ-ÖØ-öø-ÿ]", text))
    if arabic and latin:
        return "Arabic/French or mixed; verify"
    if arabic:
        return "Arabic"
    if latin:
        return "French/Latin-script; verify"
    return "Unknown (no extractable text)"


def extract_docx(path):
    ns = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
    with zipfile.ZipFile(path) as archive:
        root = ElementTree.fromstring(archive.read("word/document.xml"))
    paragraphs = []
    for paragraph in root.iter(f"{ns}p"):
        text = "".join(node.text or "" for node in paragraph.iter(f"{ns}t"))
        if text.strip():
            paragraphs.append(text.strip())
    return "\n\n".join(paragraphs)


def quote_yaml(value):
    return '"' + str(value).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def convert_file(item):
    path = item["file"]
    is_pdf = item["kind"] == "PDF"
    pages = []
    if is_pdf:
        info = subprocess.run(
            ["pdfinfo", path], capture_output=True, text=True, check=False
        ).stdout
        page_match = re.search(r"^Pages:\s+(\d+)", info, re.MULTILINE)
        page_count = page_match.group(1) if page_match else "unknown"
        result = subprocess.run(
            ["pdftotext", "-layout", path, "-"],
            capture_output=True, text=True, check=False,
        )
        raw_pages = result.stdout.split("\f")
        if raw_pages and not raw_pages[-1].strip():
            raw_pages.pop()
        pages = [page.strip() for page in raw_pages]
        text = "\n\n".join(
            f"## PDF page {number}\n\n{page}"
            for number, page in enumerate(pages, start=1)
            if page
        )
        if result.returncode != 0:
            status = "extraction_error"
            note = f"pdftotext exited with status {result.returncode}."
        elif not text.strip():
            status = "manual_ocr_required"
            note = "No text layer was extracted. OCR is required; review Arabic OCR output before indexing."
        else:
            status = "text_extracted_review"
            note = "Text layer extracted. Verify page layout and Arabic text before indexing."
    else:
        page_count = "not available for DOCX"
        try:
            text = extract_docx(path)
            status = "text_extracted_review" if text else "manual_review_required"
            note = "DOCX text extracted; page numbers are unavailable."
        except (OSError, zipfile.BadZipFile, ElementTree.ParseError) as error:
            text = ""
            status = "extraction_error"
            note = f"DOCX extraction failed: {error}"

    original_name = os.path.basename(path).split("_", 1)[-1]
    output = f"{OUT}/{item['sha256'][:8]}_{original_name.rsplit('.', 1)[0]}.md"
    language = detect_language(text)
    metadata = [
        ("source_url", item["source_url"]),
        ("source_page", item["found_on"]),
        ("faculty", faculty_for(item["host"])),
        ("language", language),
        ("publication_date", "Not identified; verify against the source"),
        ("retrieved_date", item["downloaded"]),
        ("source_sha256", item["sha256"]),
        ("source_bytes", item["bytes"]),
        ("source_pages", page_count),
        ("extraction_status", status),
    ]
    with open(output, "w", encoding="utf-8") as file:
        file.write("---\n")
        for key, value in metadata:
            file.write(f"{key}: {quote_yaml(value)}\n")
        file.write("---\n\n")
        file.write(f"# {original_name}\n\n")
        file.write(f"> {note}\n\n")
        file.write(text + "\n" if text else "")
    print(f"  -> {os.path.basename(output)} [{status}]")
    return os.path.basename(output), language, page_count, status, item


while queue:
    url = queue.popleft().split("#")[0]
    host = urlparse(url).netloc
    if url in seen_pages or not allowed(url):
        continue
    if host_count.get(host, 0) >= MAX_PAGES_PER_HOST:
        continue
    seen_pages.add(url)
    host_count[host] = host_count.get(host, 0) + 1
    time.sleep(DELAY)

    if is_file_link(url) and url.lower().endswith(FILE_EXT):
        save_file(url, "direct")
        continue
    try:
        r = safe_get(url, timeout=30)
    except requests.RequestException as e:
        print("! fetch failed", url, e)
        continue
    if r is None:
        print("! skipped redirect outside allowed sources", url)
        continue
    ctype = r.headers.get("Content-Type", "").lower()
    if "text/html" not in ctype:
        if "pdf" in ctype or "officedocument" in ctype or "msword" in ctype:
            save_file(url, "direct")
        continue
    print("page:", url)
    soup = BeautifulSoup(r.text, "html.parser")
    for a in soup.find_all("a", href=True):
        link = urljoin(url, a["href"]).split("#")[0]
        if not link.startswith("http") or not allowed(link):
            continue
        if is_file_link(link):
            if link not in seen_pages:
                seen_pages.add(link)
                time.sleep(DELAY)
                save_file(link, url)
        elif link not in seen_pages:
            queue.append(link)

converted = [convert_file(item) for item in manifest]
if converted:
    with open(f"{OUT}/INDEX.md", "w", encoding="utf-8") as index:
        index.write("# Dalili source corpus\n\n")
        index.write(
            f"Retrieved {date.today().isoformat()}. Each Markdown file records its source URL, "
            "faculty, detected language, extraction status, and page boundaries when available. "
            "Publication dates are left unverified rather than inferred.\n\n"
        )
        index.write("| Markdown file | Faculty | Language | Pages | Extraction | Source |\n")
        index.write("| --- | --- | --- | --- | --- | --- |\n")
        for filename, language, page_count, status, item in converted:
            faculty = faculty_for(item["host"])
            index.write(
                f"| [{filename}]({filename}) | {faculty} | {language} | {page_count} "
                f"| {status} | [source]({item['source_url']}) |\n"
            )
print(f"\nDone: {len(converted)} documents -> {OUT}/")
