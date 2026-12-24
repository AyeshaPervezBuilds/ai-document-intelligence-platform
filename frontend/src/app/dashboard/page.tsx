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
