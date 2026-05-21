import { useRef, useState } from "react";
import apiClient from "../api/client";

interface Props {
  conversationId: string;
  onComplete: (validation: unknown) => void;
}

export default function UploadZone({ conversationId, onComplete }: Props) {
  const [dragging, setDragging] = useState(false);
  const [status, setStatus] = useState<"idle" | "uploading" | "done" | "error">("idle");
  const [errorMsg, setErrorMsg] = useState("");
  const inputRef = useRef<HTMLInputElement>(null);

  const upload = async (file: File) => {
    setStatus("uploading");
    setErrorMsg("");
    try {
      const form = new FormData();
      form.append("file", file);
      form.append("conversation_id", conversationId);
      const res = await apiClient.post("/uploads", form, {
        headers: { "Content-Type": "multipart/form-data" },
      });
      setStatus("done");
      onComplete(res.data.upload.validation);
    } catch (e: unknown) {
      setStatus("error");
      const msg = (e as { response?: { data?: { error?: { message?: string } } } })?.response?.data?.error?.message ?? "Upload failed";
      setErrorMsg(msg);
    }
  };

  const onDrop = (e: React.DragEvent) => {
    e.preventDefault();
    setDragging(false);
    const file = e.dataTransfer.files[0];
    if (file) upload(file);
  };

  return (
    <div
      className={`border-2 border-dashed rounded-lg p-12 text-center cursor-pointer transition-colors ${dragging ? "border-blue-500 bg-blue-50" : "border-gray-300"}`}
      onDragOver={(e) => { e.preventDefault(); setDragging(true); }}
      onDragLeave={() => setDragging(false)}
      onDrop={onDrop}
      onClick={() => inputRef.current?.click()}
    >
      <input ref={inputRef} type="file" accept=".pdf,.docx" className="hidden" onChange={(e) => { const f = e.target.files?.[0]; if (f) upload(f); }} />
      {status === "idle" && <p className="text-gray-500">Drop a PDF or DOCX file here, or click to browse</p>}
      {status === "uploading" && <p className="text-blue-500 animate-pulse">Uploading and extracting…</p>}
      {status === "done" && <p className="text-green-600">✓ Upload complete</p>}
      {status === "error" && <p className="text-red-600">{errorMsg}</p>}
    </div>
  );
}
