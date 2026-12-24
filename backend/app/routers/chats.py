from app.db.session import get_db
from app.models.user import User
from app.routers.auth import get_current_user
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
