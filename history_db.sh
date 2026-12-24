#!/usr/bin/env bash
set -e
cd /workspaces/ai-document-intelligence-platform
python3 - <<'PY'
import ast, pathlib

def read(p): return pathlib.Path(p).read_text(encoding="utf-8")
def write(p, s): pathlib.Path(p).write_text(s, encoding="utf-8")

chat_p, api_p, main_p = "frontend/src/components/Chat.tsx", "frontend/src/lib/api.ts", "backend/app/main.py"
chat, apits, main = read(chat_p), read(api_p), read(main_p)
if "listChats" in chat:
    raise SystemExit("Already applied")

start = chat.find("  const [chats, setChats]")
end = chat.find("  const [current, setCurrent]")
save_start = chat.find("  useEffect(() => { try { localStorage.setItem(key")
delete = "setChats((p) => p.filter((x) => x.id !== c.id));"
include = "app.include_router(query.router)"
if min(start, end, save_start) < 0 or delete not in chat or include not in main:
    raise SystemExit("STOP: code did not match, nothing changed")

# ---- check everything above first, then write ----
docs = read("backend/app/routers/documents.py")
imports = [ast.unparse(n) for n in ast.parse(docs).body if isinstance(n, ast.ImportFrom)
           and {a.name for a in n.names} & {"get_db", "get_current_user", "User"}]

write("backend/app/models/chat.py", '''from datetime import datetime

from sqlalchemy import BigInteger, Column, DateTime, ForeignKey, String
from sqlalchemy.dialects.postgresql import JSONB, UUID

from app.db.session import Base


class ChatSession(Base):
    __tablename__ = "chat_sessions"

    user_id = Column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    id = Column(BigInteger, primary_key=True)
    title = Column(String(100), nullable=False)
    messages = Column(JSONB, nullable=False)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)
''')

write("backend/app/routers/chats.py", "\n".join(imports) + '''
from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.models.chat import ChatSession

router = APIRouter(prefix="/chats", tags=["chats"])


class ChatIn(BaseModel):
    title: str
    messages: list[dict]


@router.get("")
def list_chats(db: Session = Depends(get_db), user: User = Depends(get_current_user)):
    rows = (db.query(ChatSession).filter(ChatSession.user_id == user.id)
            .order_by(ChatSession.updated_at.desc()).all())
    return [{"id": r.id, "title": r.title, "messages": r.messages} for r in rows]


@router.put("/{chat_id}", status_code=204)
def save_chat(chat_id: int, body: ChatIn, db: Session = Depends(get_db),
              user: User = Depends(get_current_user)):
    row = db.get(ChatSession, (user.id, chat_id))
    if row is None:
        row = ChatSession(user_id=user.id, id=chat_id)
        db.add(row)
    row.title = body.title[:100]
    row.messages = body.messages
    db.commit()


@router.delete("/{chat_id}", status_code=204)
def delete_chat(chat_id: int, db: Session = Depends(get_db),
                user: User = Depends(get_current_user)):
    row = db.get(ChatSession, (user.id, chat_id))
    if row:
        db.delete(row)
        db.commit()
''')

write("backend/alembic/versions/a1c4d9e7f210_add_chat_sessions.py", '''"""add chat sessions"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = "a1c4d9e7f210"
down_revision = "fc3285a8eee1"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "chat_sessions",
        sa.Column("user_id", postgresql.UUID(as_uuid=True),
                  sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("id", sa.BigInteger(), primary_key=True, autoincrement=False),
        sa.Column("title", sa.String(100), nullable=False),
        sa.Column("messages", postgresql.JSONB(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
    )


def downgrade():
    op.drop_table("chat_sessions")
''')

with open("backend/app/models/__init__.py", "a") as f:
    f.write("\nfrom app.models.chat import ChatSession\n")
write(main_p, main.replace(include, include + "\nfrom app.routers import chats\napp.include_router(chats.router)"))

write(api_p, apits.rstrip() + '''

// ---- Chats ----
export async function listChats<T>(): Promise<T[]> {
  return apiFetch<T[]>("/chats");
}

export async function saveChat(chat: { id: number; title: string; messages: unknown[] }): Promise<void> {
  return apiFetch<void>(`/chats/${chat.id}`, { method: "PUT", body: JSON.stringify(chat) });
}

export async function deleteChat(id: number): Promise<void> {
  return apiFetch<void>(`/chats/${id}`, { method: "DELETE" });
}
''')

load = '''  const [chats, setChats] = useState<Session[]>([]);
  const saved = useRef(new Map<number, Session>());

  useEffect(() => {
    (async () => {
      try {
        const remote = await api.listChats<Session>();
        let local: Session[] = [];
        try { local = JSON.parse(localStorage.getItem(key) || "[]"); } catch {}
        const extra = local.filter((c) => !remote.some((r) => r.id === c.id));
        for (const c of extra) await api.saveChat(c);
        localStorage.removeItem(key);
        const all = [...remote, ...extra];
        all.forEach((c) => saved.current.set(c.id, c));
        setChats((now) => [...now, ...all.filter((c) => !now.some((n) => n.id === c.id))]);
      } catch (err) { console.error("Could not load chats", err); }
    })();
  }, [key]);

  useEffect(() => {
    chats.forEach((c) => {
      if (saved.current.get(c.id) === c) return;
      saved.current.set(c.id, c);
      api.saveChat(c).catch((err) => console.error("Could not save chat", err));
    });
  }, [chats]);

'''
chat = chat[:start] + load + chat[end:]
chat = "\n".join(l for l in chat.split("\n") if "localStorage.setItem(key" not in l)
chat = chat.replace(delete, "api.deleteChat(c.id).then(() => " + delete.rstrip(";") + ").catch(() => alert(\"Delete failed\"));")
write(chat_p, chat)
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
