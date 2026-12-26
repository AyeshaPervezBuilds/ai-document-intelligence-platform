"use client";

import { useState, useRef, useEffect, FormEvent, ReactNode } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import * as api from "@/lib/api";

interface Msg { role: "user" | "assistant"; content: string; citations?: api.Citation[]; }
interface Session { id: number; title: string; messages: Msg[]; }

function usedSources(msg: Msg) {
  const used: string[] = (msg.content.match(/[\[【]\s*\d[\d,\s]*/g) || []).join(" ").match(/\d+/g) || [];
  return (msg.citations || []).filter((c) => used.length === 0 || used.includes(String(c.index)));
}

export default function Chat({ email, onLogout, files, current, setCurrent, firstFile, onDeleted }: { email: string; onLogout: () => void; files: ReactNode; current: number; setCurrent: (id: number) => void; firstFile?: string; onDeleted: (id: number) => void }) {
  const key = `chats:${email}`;
  const [chats, setChats] = useState<Session[]>([]);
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

  const [menu, setMenu] = useState(false);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [source, setSource] = useState<api.Citation | null>(null);
  const end = useRef<HTMLDivElement>(null);
  const messages = chats.find((c) => c.id === current)?.messages || [];

  useEffect(() => { end.current?.scrollIntoView({ behavior: "smooth", block: "nearest" }); }, [messages.length]);

  useEffect(() => {
    if (firstFile) setChats((p) => p.some((c) => c.id === current) ? p : [{ id: current, title: firstFile.slice(0, 40), messages: [] }, ...p]);
  }, [current, firstFile]);

  const open = (id: number) => { setCurrent(id); setSource(null); setMenu(false); };
  const add = (id: number, msg: Msg) => setChats((p) =>
    p.some((c) => c.id === id) ? p.map((c) => c.id === id ? { ...c, messages: [...c.messages, msg] } : c)
    : msg.role === "user" ? [{ id, title: msg.content.slice(0, 40), messages: [msg] }, ...p] : p);

  const submit = async (e: FormEvent) => {
    e.preventDefault(); const q = input.trim(); if (!q || loading) return;
    const id = current; setInput(""); add(id, { role: "user", content: q });
    if (!firstFile) return add(id, { role: "assistant", content: "You haven't uploaded any file in this chat yet. Upload one and ask again." });
    setLoading(true);
    try { const res = await api.queryDocuments(q, 5, id); add(id, { role: "assistant", content: res.answer, citations: res.citations }); }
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
                <button aria-label="Delete chat" onClick={() => { if (confirm("Delete this chat AND its files?")) api.deleteChat(c.id).then(() => { setChats((p) => p.filter((x) => x.id !== c.id)); onDeleted(c.id); if (c.id === current) open(Date.now()); }).catch(() => alert("Delete failed")); }}>✕</button>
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
                {m.role === "user" ? m.content : <div className="md"><ReactMarkdown remarkPlugins={[remarkGfm]}>{m.content.replace(/【/g, "[").replace(/】/g, "]")}</ReactMarkdown></div>}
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
