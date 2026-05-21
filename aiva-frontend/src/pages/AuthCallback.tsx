import { useEffect } from "react";
import { useNavigate, useSearchParams } from "react-router-dom";
import { useAuthStore } from "../store/authStore";

export default function AuthCallback() {
  const [params] = useSearchParams();
  const { setAuth } = useAuthStore();
  const navigate = useNavigate();

  useEffect(() => {
    const token = params.get("token");
    const lmsHost = params.get("lms_host");
    const isAdmin = params.get("is_admin") === "true";
    if (token && lmsHost) {
      setAuth(token, lmsHost, isAdmin);
      navigate("/setup", { replace: true });
    }
  }, [params, setAuth, navigate]);

  return <div className="flex items-center justify-center h-screen">Authenticating…</div>;
}
