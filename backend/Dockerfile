# Build from the repository root: docker build -f backend/Dockerfile .
FROM python:3.12-slim

RUN useradd -m -u 1000 app
USER app
ENV PATH=/home/app/.local/bin:$PATH \
    KB_DIR=/home/app/knowledge_base/pages \
    DB_DIR=/home/app/backend/db
WORKDIR /home/app/backend

COPY --chown=app backend/requirements.txt .
RUN pip install --no-cache-dir --user -r requirements.txt

COPY --chown=app knowledge_base/pages /home/app/knowledge_base/pages
COPY --chown=app backend/ ./
RUN python test_ingest.py

# backend/db is the prebuilt index (run ingest.py locally and commit it). If it is missing,
# main.py builds it at startup, which needs the API key.
# Render sets PORT; 8000 is the local default.
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT:-8000}"]
