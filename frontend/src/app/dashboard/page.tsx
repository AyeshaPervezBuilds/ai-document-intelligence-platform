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
  const [current, setCurrent] = useState(-1);
  useEffect(() => { setCurrent(Date.now()); }, []);

  useEffect(() => { if (!loading && !user) router.replace("/login"); }, [user, loading, router]);
  useEffect(() => { if (user) loadDocuments(); }, [user]);

  useEffect(() => {
    if (!documents.some((d) => d.status !== "ready" && d.status !== "failed")) return;
    const timer = setTimeout(loadDocuments, 4000);
    return () => clearTimeout(timer);
  }, [documents]);

  const loadDocuments = async () => {
    try { setDocuments(await api.listDocuments()); }
    catch (err) { toast.error(err instanceof Error ? err.message : "Failed to load"); }
    finally { setDocsLoading(false); }
  };

  const upload = async (file?: File) => {
    if (!file || uploading) return;
    setUploading(true);
    try { await api.uploadDocument(file, current); toast.success(`"${file.name}" uploaded!`); await loadDocuments(); }
    catch (err) { toast.error(err instanceof Error ? err.message : "Upload failed"); }
    finally { setUploading(false); }
  };

  const remove = async (id: string) => {
    if (!confirm("Delete this document?")) return;
    try { await api.deleteDocument(id); setDocuments((d) => d.filter((x) => x.id !== id)); toast.success("Deleted."); }
    catch { toast.error("Delete failed"); }
  };

  if (loading || !user) return <div className="d">Loading…</div>;

  const shown = documents.filter((d) => d.chat_id === current);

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
        {shown.map((doc) => (
          <li key={doc.id} className="chip">
            <div>📄 {doc.filename}<small>{doc.status}</small></div>
            <button aria-label={`Delete ${doc.filename}`} onClick={() => remove(doc.id)}>✕</button>
          </li>
        ))}
      </ul>
    </div>
  );

  return <Chat email={user.email} onLogout={logout} files={files} current={current} setCurrent={setCurrent} firstFile={shown[0]?.filename}
    onDeleted={(id) => setDocuments((d) => d.filter((x) => x.chat_id !== id))} />;
}
