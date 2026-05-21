import apiClient from "./client";

export interface Message {
  id: string;
  role: "user" | "assistant";
  content: string;
  created_at: string;
}

export interface Conversation {
  id: string;
  mode: "chat" | "upload";
  status: string;
  created_at: string;
  built_json: Record<string, unknown> | null;
  messages: Message[];
}

export const createConversation = (mode: "chat" | "upload") =>
  apiClient.post<{ conversation: Pick<Conversation, "id" | "mode" | "status" | "created_at"> }>("/conversations", { mode });

export const getConversation = (id: string) =>
  apiClient.get<{ conversation: Conversation }>(`/conversations/${id}`);

export const sendMessage = (conversationId: string, content: string) =>
  apiClient.post<{ message: { role: string; content: string; built_json: Record<string, unknown> | null } }>(
    `/conversations/${conversationId}/messages`,
    { content }
  );

export const getJsonPreview = (conversationId: string) =>
  apiClient.get<{ json: Record<string, unknown> }>(`/conversations/${conversationId}/json_preview`);

export const submitConversation = (conversationId: string) =>
  apiClient.post("/submissions", { conversation_id: conversationId });
