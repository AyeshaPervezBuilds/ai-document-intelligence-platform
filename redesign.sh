#!/usr/bin/env bash
set -e
cd /workspaces/ai-document-intelligence-platform/frontend

cat > src/app/globals.css <<'EOF'
@import "tailwindcss";

body { margin: 0; font-family: var(--font-geist-sans), system-ui, sans-serif; }
.app { display: grid; grid-template-columns: 290px minmax(0,1fr); height: 100dvh; background: #f8fafc; color: #0f172a; }
.side { display: flex; flex-direction: column; gap: 14px; padding: 20px 16px; background: #0b1020; color: #e2e8f0; min-height: 0; }
.brand { display: flex; align-items: center; gap: 10px; font-weight: 700; }
.logo { width: 34px; height: 34px; border-radius: 10px; display: grid; place-items: center; background: linear-gradient(135deg,#6366f1,#8b5cf6); color: #fff; }
.drop { display: block; text-align: center; padding: 16px; border: 1px dashed #475569; border-radius: 12px; cursor: pointer; font-size: 14px; }
.drop:hover, .drop.over { border-color: #818cf8; background: #1e1b4b; }
.drop small, .muted { display: block; color: #94a3b8; font-size: 12px; }
.docs { flex: 1; overflow-y: auto; list-style: none; margin: 0; padding: 0; }
.docs li { display: flex; gap: 8px; align-items: center; padding: 10px; border-radius: 10px; font-size: 13px; }
.docs li:hover { background: #172036; }
.docs .name { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.docs button { margin-left: auto; color: #94a3b8; cursor: pointer; }
.docs button:hover { color: #f87171; }
.account { border-top: 1px solid #1e293b; padding-top: 12px; font-size: 12px; overflow-wrap: anywhere; }
.account button { width: 100%; margin-top: 10px; padding: 8px; border-radius: 8px; border: 1px solid #334155; cursor: pointer; }
.main { display: flex; flex-direction: column; min-height: 0; min-width: 0; }
.top { padding: 16px 28px; background: #fff; border-bottom: 1px solid #e2e8f0; font-weight: 600; }
.chat { flex: 1; display: flex; flex-direction: column; min-height: 0; width: 100%; max-width: 860px; margin: 0 auto; padding: 0 20px 18px; position: relative; }
.stream { flex: 1; overflow-y: auto; padding: 24px 0; }
.hero { text-align: center; margin-top: 10vh; }
.hero h2 { font-size: 28px; font-weight: 700; margin-bottom: 6px; }
.chips { display: flex; flex-wrap: wrap; justify-content: center; gap: 10px; margin-top: 24px; }
.chips button, .src { border: 1px solid #e2e8f0; background: #fff; border-radius: 10px; cursor: pointer; }
.chips button { padding: 10px 14px; font-size: 14px; }
.chips button:hover, .src:hover { border-color: #6366f1; color: #4338ca; }
.row { display: flex; margin-bottom: 16px; }
.row.user { justify-content: flex-end; }
.bubble { max-width: 90%; padding: 14px 18px; border-radius: 16px; font-size: 14px; line-height: 1.65; background: #fff; border: 1px solid #e2e8f0; box-shadow: 0 2px 8px rgba(15,23,42,.05); }
.user .bubble { background: #4f46e5; border-color: #4f46e5; color: #fff; }
.src { font-size: 12px; padding: 6px 10px; margin: 8px 8px 0 0; }
.composer { display: flex; gap: 8px; padding: 8px; background: #fff; border: 1px solid #cbd5e1; border-radius: 16px; box-shadow: 0 8px 24px rgba(15,23,42,.08); }
.composer input { flex: 1; min-width: 0; padding: 8px 12px; outline: none; }
.composer:focus-within { border-color: #6366f1; }
.composer button { padding: 8px 20px; border-radius: 10px; background: #4f46e5; color: #fff; cursor: pointer; }
.composer button:disabled { background: #c7d2fe; }
.modal { position: fixed; inset: 0; background: rgba(15,23,42,.6); display: grid; place-items: center; padding: 20px; z-index: 20; }
.modal > div { background: #fff; border-radius: 16px; max-width: 640px; width: 100%; max-height: 80vh; overflow-y: auto; padding: 22px; font-size: 14px; white-space: pre-wrap; }
.md p, .md ul, .md ol { margin: 6px 0; }
.md ul { list-style: disc; padding-left: 20px; }
.md ol { list-style: decimal; padding-left: 20px; }
.md h1, .md h2, .md h3 { font-weight: 700; margin: 10px 0 4px; }
.md table { display: block; overflow-x: auto; border-collapse: collapse; margin: 8px 0; }
.md th, .md td { border: 1px solid #e2e8f0; padding: 6px 10px; text-align: left; vertical-align: top; }
.md th { background: #f1f5f9; }
@media (max-width: 760px) { .app { grid-template-columns: 1fr; grid-template-rows: 42dvh minmax(0,1fr); } }
EOF

cat > src/components/Chat.tsx <<'EOF'
"use client";

import { useState, FormEvent, useRef, useEffect } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import * as api from "@/lib/api";

interface ChatMessage { role: "user" | "assistant"; content: string; citations?: api.Citation[]; }

const NO_INFO = /^(I couldn't find this|Your files don't seem|I searched your documents|That detail isn't|Your documents don't give|I don't have enough)/;
const SUGGESTIONS = ["Summarize my documents", "What are the questions in my assignment?", "List the key topics"];

function usedSources(msg: ChatMessage) {
  if (NO_INFO.test(msg.content)) return [];
  const used: string[] = (msg.content.match(/[\[【]\s*\d[\d,\s]*/g) || []).join(" ").match(/\d+/g) || [];
  return (msg.citations || []).filter((c) => used.length === 0 || used.includes(String(c.index)));
}

export default function Chat() {
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [active, setActive] = useState<api.Citation | null>(null);
  const end = useRef<HTMLDivElement>(null);

  useEffect(() => { end.current?.scrollIntoView({ behavior: "smooth" }); }, [messages, loading]);

  const ask = async (text: string) => {
    const q = text.trim(); if (!q || loading) return;
    setInput(""); setMessages((p) => [...p, { role: "user", content: q }]); setLoading(true);
    try { const res = await api.queryDocuments(q, 5); setMessages((p) => [...p, { role: "assistant", content: res.answer, citations: res.citations }]); }
    catch { setMessages((p) => [...p, { role: "assistant", content: "Error connecting to server." }]); }
    finally { setLoading(false); }
  };

  const submit = (e: FormEvent) => { e.preventDefault(); ask(input); };

  return (
    <div className="chat">
      <div className="stream">
        {messages.length === 0 && (
          <div className="hero">
            <h2>What would you like to know?</h2>
            <p>Answers come from your documents, with sources.</p>
            <div className="chips">{SUGGESTIONS.map((s) => <button key={s} onClick={() => ask(s)}>{s}</button>)}</div>
          </div>
        )}
        {messages.map((msg, i) => (
          <div key={i} className={`row ${msg.role}`}>
            <div className="bubble">
              {msg.role === "user" ? msg.content : <div className="md"><ReactMarkdown remarkPlugins={[remarkGfm]}>{msg.content}</ReactMarkdown></div>}
              {usedSources(msg).map((c) => <button key={c.index} className="src" onClick={() => setActive(c)}>[{c.index}] {c.document_filename}</button>)}
            </div>
          </div>
        ))}
        {loading && <div className="row"><div className="bubble">Searching your documents…</div></div>}
        <div ref={end} />
      </div>
      <form onSubmit={submit} className="composer">
        <input value={input} onChange={(e) => setInput(e.target.value)} placeholder="Ask about your documents…" disabled={loading} />
        <button type="submit" disabled={loading || !input.trim()}>Send</button>
      </form>
      {active && (
        <div className="modal" onClick={() => setActive(null)}>
          <div onClick={(e) => e.stopPropagation()}>
            <strong>Source [{active.index}] · {active.document_filename}</strong>
            {"\n\n"}{active.content}
          </div>
        </div>
      )}
    </div>
  );
}
EOF

cat > src/app/dashboard/page.tsx <<'EOF'
"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { useAuth } from "@/lib/auth-context";
import * as api from "@/lib/api";
import Chat from "@/components/Chat";

export default function DashboardPage() {
  const router = useRouter();
  const { user, loading, logout } = useAuth();
  const [documents, setDocuments] = useState<api.Document[]>([]);
  const [docsLoading, setDocsLoading] = useState(true);
  const [uploading, setUploading] = useState(false);
  const [dragging, setDragging] = useState(false);

  useEffect(() => { if (!loading && !user) router.replace("/login"); }, [user, loading, router]);
  useEffect(() => { if (user) loadDocuments(); }, [user]);

  const loadDocuments = async () => {
    try { setDocuments(await api.listDocuments()); }
    catch (err) { toast.error(err instanceof Error ? err.message : "Failed to load"); }
    finally { setDocsLoading(false); }
  };

  const upload = async (file?: File) => {
    if (!file || uploading) return;
    setUploading(true);
    try { await api.uploadDocument(file); toast.success(`"${file.name}" uploaded!`); await loadDocuments(); }
    catch (err) { toast.error(err instanceof Error ? err.message : "Upload failed"); }
    finally { setUploading(false); }
  };

  const remove = async (id: string) => {
    if (!confirm("Delete this document?")) return;
    try { await api.deleteDocument(id); setDocuments((d) => d.filter((x) => x.id !== id)); toast.success("Deleted."); }
    catch { toast.error("Delete failed"); }
  };

  if (loading || !user) return <div className="app" style={{ placeItems: "center" }}>Loading…</div>;

  return (
    <div className="app">
      <aside className="side">
        <div className="brand"><span className="logo">DI</span>Document Intelligence</div>
        <label className={`drop ${dragging ? "over" : ""}`}
          onDragOver={(e) => { e.preventDefault(); setDragging(true); }}
          onDragLeave={() => setDragging(false)}
          onDrop={(e) => { e.preventDefault(); setDragging(false); upload(e.dataTransfer.files?.[0]); }}>
          <input type="file" accept=".pdf,.txt,.docx" hidden disabled={uploading}
            onChange={(e) => { upload(e.target.files?.[0]); e.target.value = ""; }} />
          {uploading ? "Uploading…" : "+ Upload document"}
          <small>PDF, DOCX or TXT</small>
        </label>
        <span className="muted">YOUR DOCUMENTS ({documents.length})</span>
        <ul className="docs">
          {docsLoading && <li>Loading…</li>}
          {documents.map((doc) => (
            <li key={doc.id}>
              <div style={{ minWidth: 0 }}><div className="name" title={doc.filename}>{doc.filename}</div><span className="muted">{doc.status}</span></div>
              <button aria-label={`Delete ${doc.filename}`} onClick={() => remove(doc.id)}>✕</button>
            </li>
          ))}
        </ul>
        <div className="account">{user.email}<button onClick={logout}>Sign out</button></div>
      </aside>
      <main className="main">
        <div className="top">Chat with your documents</div>
        <Chat />
      </main>
    </div>
  );
}
EOF

echo "Redesign applied"
