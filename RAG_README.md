# How RAG Systems Are Built

Retrieval-Augmented Generation (RAG) lets an LLM answer from your own documents instead of relying only on its training data. The model receives the most relevant passages with each question and answers from them.

Original paper: https://arxiv.org/abs/2005.11401

## 1. Architecture

Two pipelines:

- **Ingestion (offline, run once or on update):** documents -> text -> chunks -> embeddings -> vector store
- **Query (online, per question):** question -> embedding -> retrieve top-k chunks -> prompt LLM with chunks -> formatted answer with sources

```
[PDF/DOCX] -> extract -> clean -> chunk -> embed -> [vector store]
                                                        |
[user question] -> embed -> similarity search ----------+
                                |
                     top-k chunks + question
                                |
                         LLM (system prompt) -> answer + citations
```

## 2. Ingestion steps

1. **Extraction**
   - Text PDFs: `pdf-parse`, `pdfjs-dist` (Node) or `PyMuPDF` (Python)
   - DOCX: `mammoth` (Node) or `python-docx`
   - Scanned PDFs (no text layer): OCR with Tesseract (`ara`, `fra` language packs), OCRmyPDF, or Gemini document understanding
2. **Cleaning**: remove headers/footers, page numbers, broken line wraps, repeated whitespace; normalize Arabic (diacritics, tatweel) and Unicode.
3. **Chunking**
   - 500-1000 tokens per chunk, 10-15% overlap
   - Split on structure first (articles, headings, paragraphs), then by size
   - Legal texts: keep one "Article N" together where possible
4. **Metadata** per chunk: source file, human-readable title, page number, language, document type, date. Needed for citations and filtering.
5. **Embedding**: convert each chunk to a vector. Use a multilingual model (French + Arabic content).
6. **Storage**: vector store with metadata (see options below).

## 3. Query steps

1. Embed the user question with the same model (query task type).
2. Retrieve top-k (k = 10-20) by cosine similarity.
3. Optional but recommended:
   - **Hybrid search**: combine vector search with keyword search (BM25) for exact terms such as decree numbers.
   - **Reranking**: reorder candidates, keep best 4-6.
   - **Query rewriting**: rewrite follow-ups into standalone questions using chat history.
4. Build the prompt: system rules + retrieved chunks with source labels + question.
5. Generate the answer, formatted, with citations.
6. If retrieval is weak, answer "not found in the documents" rather than guess.

## 4. Prompt template (generation)

```
You are an assistant for <organization>. Answer ONLY from the context below.
If the answer is not in the context, say so and suggest contacting the administration.
Reply in the user's language (French, Arabic or English).
Format: short answer first, then bullet points; cite sources as [title, p.X].

Context:
[1] <title, page> ...chunk text...
[2] ...

Question: ...
```

## 5. Component options

| Component | Options |
|---|---|
| Embeddings | Gemini `gemini-embedding-001` (multilingual), OpenAI, `multilingual-e5` (local) |
| Vector store | SQLite + sqlite-vec, pgvector, Chroma, LanceDB, Qdrant |
| LLM | Gemini Flash family (fast, cheap), others |
| Orchestration | Plain code (recommended for small projects), LangChain, LlamaIndex |

## 6. Quality checklist

- Build a test set of 30-50 real questions with expected source documents.
- Measure retrieval hit rate (is the right chunk in top-k?) before tuning the prompt.
- Tune chunk size, overlap, k, and reranking against that test set.
- Always show sources to the user.
- Re-ingest only changed files (hash each file).

## 7. Common pitfalls

- Scanned PDFs producing empty text: detect and OCR them.
- Arabic text extracted in reversed or disconnected order: validate extraction on samples.
- Chunks too small (lose context) or too large (dilute relevance).
- Different embedding models for documents and queries.
- Answering when retrieval is irrelevant: add a similarity threshold.

## 8. Resources

- Gemini embeddings: https://ai.google.dev/gemini-api/docs/embeddings
- Gemini text generation: https://ai.google.dev/gemini-api/docs/text-generation
- Gemini document processing (PDF understanding): https://ai.google.dev/gemini-api/docs/document-processing
- Contextual retrieval (Anthropic): https://www.anthropic.com/news/contextual-retrieval
- pgvector: https://github.com/pgvector/pgvector
- sqlite-vec: https://github.com/asg017/sqlite-vec
- Chroma: https://docs.trychroma.com
- Tesseract OCR: https://github.com/tesseract-ocr/tesseract
- OCRmyPDF: https://ocrmypdf.readthedocs.io
- RAG evaluation (Ragas): https://docs.ragas.io
