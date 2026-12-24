#!/usr/bin/env bash
set -e
cd /workspaces/ai-document-intelligence-platform
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "STOP: commit your current changes first"; exit 1
fi
python3 - <<'PY'
import pathlib
files = {}

def edit(p, old, new, count=1):
    s = files.get(p) or pathlib.Path(p).read_text(encoding="utf-8")
    if old not in s:
        raise SystemExit(f"STOP: no match in {p}: {old[:50]}  (nothing changed)")
    files[p] = s.replace(old, new) if count == 0 else s.replace(old, new, count)

m = "backend/app/models/document.py"
edit(m, "import Column, String,", "import BigInteger, Column, String,")
edit(m, '    filename = Column(', '    chat_id = Column(BigInteger, nullable=True, index=True)\n    filename = Column(')

edit("backend/app/schemas/document.py", "    status: str\n", "    status: str\n    chat_id: int | None = None\n")
edit("backend/app/schemas/query.py", "class QueryRequest(BaseModel):\n", "class QueryRequest(BaseModel):\n    chat_id: int | None = None\n")

d = "backend/app/routers/documents.py"
edit(d, "    file: UploadFile = File(...),\n", "    file: UploadFile = File(...),\n    chat_id: int | None = None,\n")
edit(d, '        status="uploaded",\n', '        status="uploaded",\n        chat_id=chat_id,\n')

r = "backend/app/services/retrieval.py"
edit(r, "from sqlalchemy import select", "from sqlalchemy import select, true")
edit(r, "user_id, top_k: int = 20\n", "user_id, top_k: int = 20, chat_id=None\n", 0)
edit(r, ".where(Document.user_id == user_id)\n",
     ".where(Document.user_id == user_id)\n        .where(Document.chat_id == chat_id if chat_id is not None else true())\n", 0)
edit(r, "user_id, top_k=top_k)", "user_id, top_k=top_k, chat_id=chat_id)", 0)
edit("backend/app/routers/query.py", "current_user.id, top_k=20)", "current_user.id, top_k=20, chat_id=request.chat_id)")

h = "backend/app/routers/chats.py"
edit(h, "from app.models.chat import ChatSession", "import os\n\nfrom app.models.chat import ChatSession\nfrom app.models.document import Document")
edit(h, "    row = db.get(ChatSession, (user.id, chat_id))\n    if row:\n",
'''    for doc in db.query(Document).filter(Document.user_id == user.id, Document.chat_id == chat_id):
        if os.path.exists(doc.file_path):
            os.remove(doc.file_path)
        db.delete(doc)
    db.commit()
    row = db.get(ChatSession, (user.id, chat_id))
    if row:
''')

a = "frontend/src/lib/api.ts"
edit(a, "  filename: string;\n", "  filename: string;\n  chat_id: number | null;\n")
edit(a, "uploadDocument(file: File)", "uploadDocument(file: File, chatId: number)")
edit(a, '"/documents/upload"', "`/documents/upload?chat_id=${chatId}`")
edit(a, "  top_k: number = 5,\n", "  top_k: number = 5,\n  chat_id?: number,\n")
edit(a, "JSON.stringify({ question, top_k })", "JSON.stringify({ question, top_k, chat_id })")

c = "frontend/src/components/Chat.tsx"
edit(c, "email, onLogout, files }: { email: string; onLogout: () => void; files: ReactNode }",
     "email, onLogout, files, current, setCurrent, firstFile, onDeleted }: { email: string; onLogout: () => void; files: ReactNode; current: number; setCurrent: (id: number) => void; firstFile?: string; onDeleted: (id: number) => void }")
edit(c, "  const [current, setCurrent] = useState(() => Date.now());\n", "")
edit(c, "  const open = (id: number)", '''  useEffect(() => {
    if (firstFile) setChats((p) => p.some((c) => c.id === current) ? p : [{ id: current, title: firstFile.slice(0, 40), messages: [] }, ...p]);
  }, [current, firstFile]);

  const open = (id: number)''')
edit(c, "api.queryDocuments(q, 5)", "api.queryDocuments(q, 5, id)")
edit(c, 'confirm("Delete this chat?")', 'confirm("Delete this chat AND its files?")')
edit(c, "setChats((p) => p.filter((x) => x.id !== c.id))",
     "{ setChats((p) => p.filter((x) => x.id !== c.id)); onDeleted(c.id); if (c.id === current) open(Date.now()); }")

p = "frontend/src/app/dashboard/page.tsx"
edit(p, "  const [dragging, setDragging] = useState(false);\n",
     "  const [dragging, setDragging] = useState(false);\n  const [current, setCurrent] = useState(() => Date.now());\n")
edit(p, "api.uploadDocument(file)", "api.uploadDocument(file, current)")
edit(p, "  const files = (\n", "  const shown = documents.filter((d) => d.chat_id === current);\n\n  const files = (\n")
edit(p, "{documents.map(", "{shown.map(")
edit(p, "files={files} />", "files={files} current={current} setCurrent={setCurrent} firstFile={shown[0]?.filename}\n    onDeleted={(id) => setDocuments((d) => d.filter((x) => x.chat_id !== id))} />")

# old files go into a chat called "Old files"
files["backend/alembic/versions/b7e2f0c13a55_add_document_chat_id.py"] = '''"""give each chat its own documents"""
from alembic import op
import sqlalchemy as sa

revision = "b7e2f0c13a55"
down_revision = "a1c4d9e7f210"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("documents", sa.Column("chat_id", sa.BigInteger(), nullable=True))
    op.create_index("ix_documents_chat_id", "documents", ["chat_id"])
    op.execute("INSERT INTO chat_sessions (user_id, id, title, messages, updated_at) "
               "SELECT DISTINCT user_id, 0, 'Old files', '[]'::jsonb, now() FROM documents")
    op.execute("UPDATE documents SET chat_id = 0")


def downgrade():
    op.drop_index("ix_documents_chat_id", "documents")
    op.drop_column("documents", "chat_id")
    op.execute("DELETE FROM chat_sessions WHERE id = 0")
'''
for path, text in files.items():
    pathlib.Path(path).write_text(text, encoding="utf-8")
print("Files updated")
PY

cd backend
source venv/bin/activate
alembic upgrade head
pkill -f "uvicorn app.main" || true
sleep 2
nohup uvicorn app.main:app --host 0.0.0.0 --port 8000 > /tmp/backend.log 2>&1 &
sleep 20
curl -s -o /dev/null -w "backend: %{http_code}\n" http://localhost:8000/docs
