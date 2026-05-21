import { create } from "zustand";
import { persist } from "zustand/middleware";

interface AuthState {
  token: string | null;
  lmsHost: string | null;
  isAdmin: boolean;
  setAuth: (token: string, lmsHost: string, isAdmin: boolean) => void;
  clearAuth: () => void;
}

export const useAuthStore = create<AuthState>()(
  persist(
    (set) => ({
      token: null,
      lmsHost: null,
      isAdmin: false,
      setAuth: (token, lmsHost, isAdmin) => set({ token, lmsHost, isAdmin }),
      clearAuth: () => set({ token: null, lmsHost: null, isAdmin: false }),
    }),
    { name: "aiva-auth" }
  )
);
