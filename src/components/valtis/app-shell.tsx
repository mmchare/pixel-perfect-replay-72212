import { useTranslation } from "react-i18next";
import { Link } from "@tanstack/react-router";
import { useEffect, useState, type ReactNode } from "react";
import { LayoutDashboard, Wallet, CreditCard, Landmark, ShieldCheck } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { ValtisLogo } from "./logo";

const NAV = [
  { to: "/dashboard", label: "Vue d’ensemble", short: "Accueil", icon: LayoutDashboard },
  { to: "/wallets", label: "Comptes", short: "Comptes", icon: Wallet },
  { to: "/cards", label: "Cartes", short: "Cartes", icon: CreditCard },
  { to: "/settings", label: "Moyens de paiement", short: "Paiement", icon: Landmark },
] as const;

function useIsAdmin(userId: string) {
  const [isAdmin, setIsAdmin] = useState(false);
  useEffect(() => {
    supabase
      .from("user_roles")
      .select("role")
      .eq("user_id", userId)
      .then(({ data }) => setIsAdmin(!!data?.some((r) => r.role === "admin")));
  }, [userId]);
  return isAdmin;
}

export function AppShell({ userId, children }: { userId: string; children: ReactNode }) {
  const { t } = useTranslation();
  const isAdmin = useIsAdmin(userId);
  const items = isAdmin
    ? [...NAV, { to: "/admin", label: "Administration", short: "Admin", icon: ShieldCheck } as const]
    : NAV;

  return (
    <div className="app-shell min-h-screen lg:pl-64">
      <aside className="fixed inset-y-0 left-0 z-50 hidden w-64 flex-col bg-sidebar text-sidebar-foreground lg:flex">
        <div className="flex h-16 items-center border-b border-sidebar-border px-6">
          <Link to="/dashboard"><ValtisLogo inverted /></Link>
        </div>
        <nav aria-label={t("navigation_principale")} className="flex-1 space-y-1 p-3">
          {items.map(({ to, label, icon: Icon }) => (
            <Link
              key={to}
              to={to}
              className="flex items-center gap-3 rounded-md px-3 py-2.5 text-sm font-semibold text-sidebar-foreground/85 transition-colors hover:bg-sidebar-accent hover:text-sidebar-accent-foreground"
              activeProps={{ className: "bg-sidebar-primary text-sidebar-primary-foreground hover:bg-sidebar-primary" }}
            >
              <Icon className="size-4 shrink-0" aria-hidden="true" />
              {t(label)}
            </Link>
          ))}
        </nav>
        <p className="border-t border-sidebar-border px-6 py-4 text-xs text-sidebar-foreground/60">
          {t("environnement_demonstration")}
        </p>
      </aside>

      <div className="pb-20 lg:pb-0">{children}</div>

      <nav
        aria-label={t("navigation_principale")}
        className="fixed inset-x-0 bottom-0 z-50 grid border-t border-border bg-card lg:hidden pb-[env(safe-area-inset-bottom)]"
        style={{ gridTemplateColumns: `repeat(${items.length}, minmax(0, 1fr))` }}
      >
        {items.map(({ to, short, icon: Icon }) => (
          <Link
            key={to}
            to={to}
            className="flex min-w-0 flex-col items-center gap-1 py-2.5 text-[11px] font-semibold text-muted-foreground"
            activeProps={{ className: "text-primary" }}
          >
            <Icon className="size-5" aria-hidden="true" />
            <span className="truncate">{t(short)}</span>
          </Link>
        ))}
      </nav>
    </div>
  );
}
