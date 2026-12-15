import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import type { ReactNode } from "react";

const mocks = vi.hoisted(() => ({
  navigate: vi.fn(),
  mode: "signin" as "signin" | "signup",
  signIn: vi.fn(), signUp: vi.fn(), getSession: vi.fn(),
}));
vi.mock("@tanstack/react-router", () => ({
  createFileRoute: () => (options: { component: () => ReactNode }) => ({
    options, useSearch: () => ({ mode: mocks.mode }),
  }),
  useNavigate: () => mocks.navigate,
  Link: ({ children }: { children: ReactNode }) => <span>{children}</span>,
}));
vi.mock("@/integrations/supabase/client", () => ({ supabase: { auth: {
  getSession: mocks.getSession, signInWithPassword: mocks.signIn, signUp: mocks.signUp,
}} }));
vi.mock("react-i18next", () => ({ useTranslation: () => ({ t: (key: string) => key }) }));
vi.mock("sonner", () => ({ toast: { success: vi.fn(), error: vi.fn() } }));
import { Route } from "@/routes/auth";
const AuthPage = Route.options.component as () => ReactNode;

beforeEach(() => {
  vi.clearAllMocks(); mocks.mode = "signin";
  mocks.getSession.mockResolvedValue({ data: { session: null } });
});
afterEach(cleanup);
function credentials() {
  fireEvent.change(screen.getByLabelText("e-mail"), { target: { value: "demo@example.com" } });
  fireEvent.change(screen.getByLabelText("mot_de_passe"), { target: { value: "Temporary-test-only-123!" } });
}
describe("Email account flow", () => {
  it("opens the dashboard only after successful email/password authentication", async () => {
    mocks.signIn.mockResolvedValue({ error: null }); render(<AuthPage />); credentials();
    fireEvent.click(screen.getByRole("button", { name: "se_connecter" }));
    await waitFor(() => expect(mocks.navigate).toHaveBeenCalledWith({ to: "/dashboard" }));
    expect(mocks.signIn).toHaveBeenCalledWith({ email: "demo@example.com", password: "Temporary-test-only-123!" });
  });
  it("keeps rejected credentials outside the dashboard", async () => {
    mocks.signIn.mockResolvedValue({ error: new Error("Invalid login credentials") }); render(<AuthPage />); credentials();
    fireEvent.click(screen.getByRole("button", { name: "se_connecter" }));
    await waitFor(() => expect(screen.getByRole("button", { name: "se_connecter" })).not.toBeDisabled());
    expect(mocks.signIn).toHaveBeenCalledTimes(1);
    expect(mocks.navigate).not.toHaveBeenCalled();
  });
  it("keeps new accounts signed out while email confirmation is pending", async () => {
    mocks.mode = "signup"; mocks.signUp.mockResolvedValue({ data: { session: null }, error: null });
    render(<AuthPage />); credentials();
    fireEvent.click(screen.getByRole("button", { name: "creer_mon_compte" }));
    await screen.findByRole("heading", { name: "verifiez_votre_boite_mail" });
    expect(mocks.navigate).not.toHaveBeenCalled();
  });
});
