import { useEffect, useState } from "react";
import { useAuthStore } from "../store/authStore";
import { useNavigate } from "react-router-dom";
import apiClient from "../api/client";

interface Tenant {
  id: number;
  host: string;
  display_name: string;
  created_at: string;
}

export default function AdminPage() {
  const isAdmin = useAuthStore((s) => s.isAdmin);
  const navigate = useNavigate();
  const [tenants, setTenants] = useState<Tenant[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  useEffect(() => {
    if (!isAdmin) { navigate("/setup", { replace: true }); return; }
    apiClient.get<{ lms_tenants: Tenant[] }>("/admin/lms_tenants")
      .then((res) => setTenants(res.data.lms_tenants))
      .catch(() => setError("Failed to load tenants"))
      .finally(() => setLoading(false));
  }, [isAdmin, navigate]);

  if (!isAdmin) return null;

  return (
    <div className="max-w-4xl mx-auto p-8">
      <h1 className="text-2xl font-bold mb-6">Admin — LMS Tenants</h1>
      {loading && <p className="text-gray-500">Loading…</p>}
      {error && <p className="text-red-600">{error}</p>}
      {!loading && !error && (
        <table className="w-full border-collapse border border-gray-200 text-sm">
          <thead>
            <tr className="bg-gray-50">
              <th className="border border-gray-200 px-4 py-2 text-left">ID</th>
              <th className="border border-gray-200 px-4 py-2 text-left">Host</th>
              <th className="border border-gray-200 px-4 py-2 text-left">Display Name</th>
              <th className="border border-gray-200 px-4 py-2 text-left">Created</th>
            </tr>
          </thead>
          <tbody>
            {tenants.map((t) => (
              <tr key={t.id} className="hover:bg-gray-50">
                <td className="border border-gray-200 px-4 py-2">{t.id}</td>
                <td className="border border-gray-200 px-4 py-2">{t.host}</td>
                <td className="border border-gray-200 px-4 py-2">{t.display_name}</td>
                <td className="border border-gray-200 px-4 py-2">{new Date(t.created_at).toLocaleDateString()}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  );
}
