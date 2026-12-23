[![Backend Tests](https://github.com/AyeshaPervezBuilds/ai-document-intelligence-platform/actions/workflows/backend-tests.yml/badge.svg)](https://github.com/AyeshaPervezBuilds/ai-document-intelligence-platform/actions/workflows/backend-tests.yml)

# AI Document Intelligence Platform

A RAG (Retrieval-Augmented Generation) web app. Upload PDF or Word documents, ask questions, and get answers with citations from your own files.

## Features
- User accounts and login
- PDF and DOCX upload, including document management
- Hybrid retrieval (vector search and BM25) with reranking
- Answers with clickable sources
- Says so when the answer is not in your documents

## Tech Stack
- **Frontend:** Next.js, TypeScript
- **Backend:** FastAPI, SQLAlchemy, Alembic
- **Database:** PostgreSQL with pgvector
- **AI:** Sentence Transformers, Groq LLM

## How It Works
1. Text is extracted from each document and split into chunks.
2. Each chunk is converted into an embedding and stored.
3. A question retrieves the most relevant chunks.
4. The LLM answers using only those chunks and cites them.

## Run Locally
Create `backend/.env` using `.env.example` as a guide.

Database:
```bash
docker compose up -d
```

Backend:
```bash
cd backend
python -m venv venv
source venv/bin/activate
pip install -r requirements.txt
alembic upgrade head
uvicorn app.main:app --port 8000
```

Frontend (in a new terminal):
```bash
cd frontend
npm install
npm run dev
```
