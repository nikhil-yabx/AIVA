import { useEffect, useState } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { useAuthStore } from "../store/authStore";

type Status = "loading" | "error";

export default function AuthCallback() {
  const [params] = useSearchParams();
  const setAuth = useAuthStore((s) => s.setAuth);
  const navigate = useNavigate();
  const [status, setStatus] = useState<Status>("loading");
  const [errorMessage, setErrorMessage] = useState<string>("");

  useEffect(() => {
    const token = params.get("token");
    const lmsHost = params.get("lms_host");
    const isAdmin = params.get("is_admin") === "true";

    if (!token) {
      setStatus("error");
      setErrorMessage("No authentication token provided.");
      return;
    }

    if (!lmsHost) {
      setStatus("error");
      setErrorMessage("No LMS host provided.");
      return;
    }

    setAuth(token, lmsHost, isAdmin);
    navigate("/setup", { replace: true });
  }, [params, setAuth, navigate]);

  if (status === "error") {
    return (
      <div className="flex items-center justify-center h-screen">
        <div className="max-w-md p-6 bg-red-50 border border-red-200 rounded text-red-800">
          {errorMessage}
        </div>
      </div>
    );
  }

  return <div className="flex items-center justify-center h-screen">Authenticating…</div>;
}
