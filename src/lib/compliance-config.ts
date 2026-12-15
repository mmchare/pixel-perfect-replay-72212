import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";

export type PurposeDoc = { code: string; label: string };

export type TransferPurpose = {
  id: string;
  code: string;
  label_fr: string;
  label_en: string | null;
  requires_detail: boolean;
  sort_order: number;
  active: boolean;
};

export type ComplianceRule = {
  id: string;
  name: string;
  side: "sender" | "recipient";
  condition_kind: "purpose" | "amount_threshold" | "kyc_not_approved" | "recipient_unrecognized";
  purpose_code: string | null;
  min_amount_cad: number | null;
  block_percentage: number;
  reason: string;
  required_documents: PurposeDoc[];
  unlock_mode: "documents" | "compliance_code" | "admin_review";
  priority: number;
  active: boolean;
};

export const CONDITION_LABELS: Record<ComplianceRule["condition_kind"], string> = {
  purpose: "Motif du virement",
  amount_threshold: "Montant supérieur ou égal à",
  kyc_not_approved: "KYC non approuvé",
  recipient_unrecognized: "Bénéficiaire non reconnu",
};

export const UNLOCK_LABELS: Record<ComplianceRule["unlock_mode"], string> = {
  documents: "Dépôt de documents",
  compliance_code: "Code de déblocage conformité",
  admin_review: "Revue par un administrateur",
};

export function useTransferPurposes(onlyActive = true) {
  return useQuery({
    queryKey: ["transfer-purposes", onlyActive],
    queryFn: async () => {
      let q = supabase
        .from("transfer_purposes")
        .select("id, code, label_fr, label_en, requires_detail, sort_order, active")
        .order("sort_order", { ascending: true });
      if (onlyActive) q = q.eq("active", true);
      const { data, error } = await q;
      if (error) throw error;
      return (data ?? []) as unknown as TransferPurpose[];
    },
  });
}

export function useComplianceRules(onlyActive = true) {
  return useQuery({
    queryKey: ["compliance-rules", onlyActive],
    queryFn: async () => {
      let q = supabase
        .from("compliance_rules")
        .select(
          "id, name, side, condition_kind, purpose_code, min_amount_cad, block_percentage, reason, required_documents, unlock_mode, priority, active",
        )
        .order("priority", { ascending: true });
      if (onlyActive) q = q.eq("active", true);
      const { data, error } = await q;
      if (error) throw error;
      return (data ?? []) as unknown as ComplianceRule[];
    },
  });
}

/** Première règle émetteur bloquante (hors documents) pour ce virement. */
export function matchSenderBlockingRule(
  rules: ComplianceRule[],
  args: { amount: number; recipient: string; kyc: string; purpose: string },
): ComplianceRule | null {
  const r = args.recipient.trim();
  const isTag = r.startsWith("@") && r.length >= 3;
  const isIban = /^[A-Z]{2}\d{2}[A-Z0-9]{10,30}$/i.test(r.replace(/\s+/g, ""));
  const kycOk = args.kyc === "approved" || args.kyc === "verified";
  const candidates = rules
    .filter((rule) => rule.side === "sender" && rule.active && rule.condition_kind !== "purpose")
    .sort((a, b) => a.priority - b.priority);
  for (const rule of candidates) {
    if (rule.condition_kind === "kyc_not_approved" && !kycOk) return rule;
    if (rule.condition_kind === "recipient_unrecognized" && !isTag && !isIban) return rule;
    if (
      rule.condition_kind === "amount_threshold" &&
      args.amount >= Number(rule.min_amount_cad ?? 0) &&
      (!rule.purpose_code || rule.purpose_code === args.purpose)
    ) {
      // Un motif géré exclusivement côté destinataire ne bloque pas l'émetteur.
      const recipientOnly = rules.some(
        (x) => x.active && x.side === "recipient" && x.condition_kind === "purpose" && x.purpose_code === args.purpose,
      );
      if (recipientOnly) continue;
      return rule;
    }
  }
  return null;
}

/** Règle émetteur exigeant des justificatifs pour ce motif. */
export function matchSenderDocumentRule(rules: ComplianceRule[], purpose: string): ComplianceRule | null {
  return (
    rules
      .filter(
        (rule) =>
          rule.side === "sender" &&
          rule.active &&
          rule.condition_kind === "purpose" &&
          rule.purpose_code === purpose &&
          (rule.required_documents ?? []).length > 0,
      )
      .sort((a, b) => a.priority - b.priority)[0] ?? null
  );
}
