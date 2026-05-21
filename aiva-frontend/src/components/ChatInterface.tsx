import { useState, useRef, useEffect } from "react";
import { sendMessage, Message } from "../api/conversations";

interface Props {
  conversationId: string;
  initialMessages: Message[];
  onBuiltJsonUpdate: (json: Record<string, unknown> | null) => void;
}

export default function ChatInterface({ conversationId, initialMessages, onBuiltJsonUpdate }: Props) {
  const [messages, setMessages] = useState<Message[]>(initialMessages);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const bottomRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages]);

  const handleSend = async () => {
    if (!input.trim() || loading) return;
    const userMsg: Message = { id: crypto.randomUUID(), role: "user", content: input.trim(), created_at: new Date().toISOString() };
    setMessages((m) => [...m, userMsg]);
    setInput("");
    setLoading(true);
    try {
      const res = await sendMessage(conversationId, userMsg.content);
      const assistantMsg: Message = {
        id: crypto.randomUUID(),
        role: "assistant",
        content: res.data.message.content,
        created_at: new Date().toISOString(),
      };
      setMessages((m) => [...m, assistantMsg]);
      onBuiltJsonUpdate(res.data.message.built_json);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex flex-col h-full">
      <div className="flex-1 overflow-y-auto p-4 space-y-3">
        {messages.map((m) => (
          <div key={m.id} className={`flex ${m.role === "user" ? "justify-end" : "justify-start"}`}>
            <div className={`max-w-lg px-4 py-2 rounded-lg text-sm ${m.role === "user" ? "bg-blue-600 text-white" : "bg-gray-100 text-gray-900"}`}>
              {m.content}
            </div>
          </div>
        ))}
        {loading && <div className="text-gray-400 text-sm animate-pulse">Assistant is typing…</div>}
        <div ref={bottomRef} />
      </div>
      <div className="border-t p-4 flex gap-2">
        <input
          className="flex-1 border rounded-lg px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-blue-500"
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === "Enter" && !e.shiftKey && handleSend()}
          placeholder="Type a message…"
          disabled={loading}
        />
        <button onClick={handleSend} disabled={loading || !input.trim()} className="bg-blue-600 text-white px-4 py-2 rounded-lg text-sm disabled:opacity-50">
          Send
        </button>
      </div>
    </div>
  );
}
