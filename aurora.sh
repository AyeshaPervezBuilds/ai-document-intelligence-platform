#!/usr/bin/env bash
set -e
cd /workspaces/ai-document-intelligence-platform/frontend
mkdir -p /tmp/ui-backup
[ -f /tmp/ui-backup/Chat.tsx ] || cp src/app/globals.css src/components/Chat.tsx src/app/dashboard/page.tsx /tmp/ui-backup/

cat > src/app/globals.css <<'EOF'
@import "tailwindcss";

body { margin: 0; background: #080c16; font-family: var(--font-geist-sans), system-ui, sans-serif; }
.d, .min-h-screen { background: radial-gradient(circle at 0 0,#115e59 0,transparent 45%), radial-gradient(circle at 100% 10%,#6b21a8 0,transparent 45%), #080c16 !important; color: #f8fafc; }
.d { height: 100dvh; display: flex; flex-direction: column; gap: 14px; padding: 18px max(18px, calc((100% - 1180px) / 2)); }
.d > * { animation: up .5s both; }
@keyframes up { from { opacity: 0; transform: translateY(10px); } }
.bar, .row, .files, .docs { display: flex; gap: 10px; align-items: center; }
.bar { justify-content: space-between; flex-wrap: wrap; position: relative; z-index: 5; }
.brand { font-weight: 700; font-size: 18px; }
.d h1 { font-size: clamp(24px, 3.5vw, 36px); font-weight: 700; margin: 0; }
.d h1 span { color: #5eead4; }
.d button, .drop { cursor: pointer; transition: transform .2s, border-color .2s; }
.d button:hover:not(:disabled), .drop:hover, .chip:hover { transform: translateY(-2px); border-color: #5eead4; }
.d button:disabled { opacity: .45; cursor: default; }
.btn, .src { background: #ffffff12; border: 1px solid #ffffff33; border-radius: 99px; padding: 7px 15px; font-size: 13px; }
.go { background: linear-gradient(90deg,#14b8a6,#9333ea); border: 1px solid transparent; border-radius: 99px; padding: 8px 18px; }
.glass, .chip, .menu { background: #ffffff10; border: 1px solid #ffffff24; border-radius: 16px; }
.files { min-width: 0; }
.docs { list-style: none; margin: 0; padding: 4px 0; overflow-x: auto; min-width: 0; }
.chip { display: flex; gap: 10px; align-items: center; padding: 8px 14px; flex-shrink: 0; font-size: 13px; transition: transform .2s, border-color .2s; }
.chip small { display: block; color: #5eead4; }
.drop { flex-shrink: 0; border: 1px dashed #5eead4; color: #5eead4; border-radius: 16px; padding: 16px 20px; font-size: 14px; }
.drop.over { background: #5eead422; }
.desk { flex: 1; min-height: 0; display: grid; grid-template-columns: minmax(0,2fr) minmax(0,1fr); gap: 14px; }
.panel { display: flex; flex-direction: column; min-height: 0; padding: 16px; }
.stream, .source { flex: 1; overflow-y: auto; }
.msg { margin-bottom: 18px; font-size: 14px; line-height: 1.7; animation: up .3s both; }
.msg.user { margin-left: auto; width: fit-content; max-width: 85%; background: #0f766e; border-radius: 16px; padding: 8px 14px; }
.src { margin: 8px 8px 0 0; }
.ask { display: flex; gap: 8px; border: 1px solid #ffffff40; border-radius: 99px; padding: 6px 6px 6px 18px; }
.ask:focus-within { border-color: #5eead4; box-shadow: 0 0 0 3px #5eead433; }
.ask input { flex: 1; min-width: 0; outline: none; background: transparent; }
.source { white-space: pre-wrap; font-size: 13px; line-height: 1.7; color: #cbd5e1; }
.source b { display: block; color: #f9a8d4; margin-bottom: 8px; }
.menu { position: absolute; right: 0; top: 46px; width: min(320px, 100%); max-height: 60vh; overflow-y: auto; background: #111827; padding: 8px; }
.menu .row { justify-content: space-between; padding: 8px; font-size: 13px; }
.menu p { padding: 8px; }
.md p, .md ul, .md ol { margin: 6px 0; }
.md ul { list-style: disc; padding-left: 20px; }
.md ol { list-style: decimal; padding-left: 20px; }
.md table { display: block; overflow-x: auto; border-collapse: collapse; }
.md th, .md td { border: 1px solid #ffffff30; padding: 6px 10px; text-align: left; vertical-align: top; }
@media (max-width: 800px) {
  .d { height: auto; min-height: 100dvh; }
  .desk { grid-template-columns: minmax(0,1fr); }
  .panel.chatbox { height: 65dvh; }
  .source { max-height: 40dvh; }
}
EOF

cat > src/components/Chat.tsx <<'EOF'
"use client";

import { useState, useRef, useEffect, FormEvent, ReactNode } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import * as api from "@/lib/api";

interface Msg { role: "user" | "assistant"; content: string; citations?: api.Citation[]; }
interface Session { id: number; title: string; messages: Msg[]; }

const NO_INFO = /^(I couldn't find this|Your files don't seem|I searched your documents|That detail isn't|Your documents don't give|I don't have enough)/;

function usedSources(msg: Msg) {
  if (NO_INFO.test(msg.content)) return [];
  const used: string[] = (msg.content.match(/[\[【]\s*\d[\d,\s]*/g) || []).join(" ").match(/\d+/g) || [];
  return (msg.citations || []).filter((c) => used.length === 0 || used.includes(String(c.index)));
}

export default function Chat({ email, onLogout, files }: { email: string; onLogout: () => void; files: ReactNode }) {
  const key = `chats:${email}`;
  const [chats, setChats] = useState<Session[]>(() => {
    try { return JSON.parse(localStorage.getItem(key) || "[]"); } catch { return []; }
  });
  const [current, setCurrent] = useState(() => Date.now());
  const [menu, setMenu] = useState(false);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [source, setSource] = useState<api.Citation | null>(null);
  const end = useRef<HTMLDivElement>(null);
  const messages = chats.find((c) => c.id === current)?.messages || [];

  useEffect(() => { try { localStorage.setItem(key, JSON.stringify(chats)); } catch {} }, [key, chats]);
  useEffect(() => { end.current?.scrollIntoView({ behavior: "smooth", block: "nearest" }); }, [messages.length]);

  const open = (id: number) => { setCurrent(id); setSource(null); setMenu(false); };
  const add = (id: number, msg: Msg) => setChats((p) =>
    p.some((c) => c.id === id) ? p.map((c) => c.id === id ? { ...c, messages: [...c.messages, msg] } : c)
    : msg.role === "user" ? [{ id, title: msg.content.slice(0, 40), messages: [msg] }, ...p] : p);

  const submit = async (e: FormEvent) => {
    e.preventDefault(); const q = input.trim(); if (!q || loading) return;
    const id = current; setInput(""); add(id, { role: "user", content: q }); setLoading(true);
    try { const res = await api.queryDocuments(q, 5); add(id, { role: "assistant", content: res.answer, citations: res.citations }); }
    catch { add(id, { role: "assistant", content: "Error connecting to server." }); }
    finally { setLoading(false); }
  };

  return (
    <div className="d">
      <header className="bar">
        <span className="brand">⚡ DocuMind</span>
        <div className="row">
          <button className="btn" onClick={() => setMenu(!menu)}>History</button>
          <button className="go" onClick={() => open(Date.now())}>+ New chat</button>
          <button className="btn" onClick={onLogout} title={email}>Sign out</button>
        </div>
        {menu && (
          <div className="menu">
            {chats.length === 0 && <p>No chats yet.</p>}
            {chats.map((c) => (
              <div key={c.id} className="row">
                <button onClick={() => open(c.id)}>{c.title}</button>
                <button aria-label="Delete chat" onClick={() => { if (confirm("Delete this chat?")) setChats((p) => p.filter((x) => x.id !== c.id)); }}>✕</button>
              </div>
            ))}
          </div>
        )}
      </header>
      <h1>Your notes, <span>answered.</span></h1>
      {files}
      <div className="desk">
        <section className="glass panel chatbox">
          <div className="stream">
            {messages.length === 0 && <p>Ask a question about your documents. Every answer comes with its source.</p>}
            {messages.map((m, i) => (
              <div key={i} className={`msg ${m.role}`}>
                {m.role === "user" ? m.content : <div className="md"><ReactMarkdown remarkPlugins={[remarkGfm]}>{m.content}</ReactMarkdown></div>}
                {usedSources(m).map((c) => <button key={c.index} className="src" onClick={() => setSource(c)}>[{c.index}] {c.document_filename}</button>)}
              </div>
            ))}
            {loading && <div className="msg">Searching your documents…</div>}
            <div ref={end} />
          </div>
          <form onSubmit={submit} className="ask">
            <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="Ask a question…" disabled={loading} />
            <button className="go" type="submit" disabled={loading || !input.trim()}>Send</button>
          </form>
        </section>
        <aside className="glass panel">
          <div className="source">
            {source ? <><b>[{source.index}] {source.document_filename}</b>{source.content}</> : <><b>Source</b>Click a source under an answer to read the exact lines here.</>}
          </div>
        </aside>
      </div>
    </div>
  );
}
EOF

python3 - <<'EOF'
p = "src/app/dashboard/page.tsx"
s = open(p, encoding="utf-8").read()
head = s[:s.index("  if (loading || !user) return")]
view = '''  if (loading || !user) return <div className="d">Loading…</div>;

  const files = (
    <div className="files">
      <label className={`drop ${dragging ? "over" : ""}`}
        onDragOver={(e) => { e.preventDefault(); setDragging(true); }}
        onDragLeave={() => setDragging(false)}
        onDrop={(e) => { e.preventDefault(); setDragging(false); upload(e.dataTransfer.files?.[0]); }}>
        <input type="file" accept=".pdf,.txt,.docx" hidden disabled={uploading}
          onChange={(e) => { upload(e.target.files?.[0]); e.target.value = ""; }} />
        {uploading ? "Uploading…" : "+ Upload"}
      </label>
      <ul className="docs">
        {docsLoading && <li>Loading…</li>}
        {documents.map((doc) => (
          <li key={doc.id} className="chip">
            <div>📄 {doc.filename}<small>{doc.status}</small></div>
            <button aria-label={`Delete ${doc.filename}`} onClick={() => remove(doc.id)}>✕</button>
          </li>
        ))}
      </ul>
    </div>
  );

  return <Chat email={user.email} onLogout={logout} files={files} />;
}
'''
if "const upload =" not in head or "setDragging" not in head:
    raise SystemExit("STOP: dashboard code did not match")
open(p, "w", encoding="utf-8").write(head + view)
EOF
echo "Aurora applied"
