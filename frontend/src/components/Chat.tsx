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
