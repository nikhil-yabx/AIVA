import { useState } from "react";
import { submitConversation } from "../api/conversations";

interface Props {
  conversationId: string;
  builtJson: Record<string, unknown> | null;
}

export default function JsonPreviewPanel({ conversationId, builtJson }: Props) {
  const [submitting, setSubmitting] = useState(false);
  const [result, setResult] = useState<{ success: boolean; message: string } | null>(null);

  const handleSubmit = async () => {
    if (!window.confirm("Submit this data to the LMS?")) return;
    setSubmitting(true);
    try {
      await submitConversation(conversationId);
      setResult({ success: true, message: "Successfully submitted to LMS." });
    } catch {
      setResult({ success: false, message: "Submission failed. Please try again." });
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-4">
      <h3 className="font-semibold text-gray-700">Collected JSON</h3>
      <pre className="bg-gray-50 border rounded-lg p-4 text-xs overflow-auto max-h-96">
        {builtJson ? JSON.stringify(builtJson, null, 2) : "No data collected yet."}
      </pre>
      {builtJson && (
        <button
          onClick={handleSubmit}
          disabled={submitting}
          className="w-full bg-green-600 text-white py-2 rounded-lg font-medium disabled:opacity-50"
        >
          {submitting ? "Submitting…" : "Submit to LMS"}
        </button>
      )}
      {result && (
        <div className={`p-3 rounded-lg text-sm ${result.success ? "bg-green-50 text-green-700" : "bg-red-50 text-red-700"}`}>
          {result.message}
        </div>
      )}
    </div>
  );
}
