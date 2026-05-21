import { Routes, Route, Navigate } from "react-router-dom";
import AuthCallback from "./pages/AuthCallback";
import SetupPage from "./pages/SetupPage";
import AdminPage from "./pages/AdminPage";
import { useAuthStore } from "./store/authStore";

function PrivateRoute({ children }: { children: React.ReactNode }) {
  const token = useAuthStore((s) => s.token);
  return token ? <>{children}</> : <Navigate to="/auth/callback" replace />;
}

export default function App() {
  return (
    <Routes>
      <Route path="/auth/callback" element={<AuthCallback />} />
      <Route
        path="/setup"
        element={
          <PrivateRoute>
            <SetupPage />
          </PrivateRoute>
        }
      />
      <Route path="/admin" element={<PrivateRoute><AdminPage /></PrivateRoute>} />
      <Route path="*" element={<Navigate to="/setup" replace />} />
    </Routes>
  );
}
