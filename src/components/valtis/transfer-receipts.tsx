import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { useTranslation } from "react-i18next";
import { FileText, Download, Loader2 } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { RECEIPT_FIELDS, createTransferReceipt, deliverReceipt, receiptOutcome, receiptRecipientStatus, type ReceiptTransfer } from "@/lib/transfer-receipt";

function ReceiptButton({ transfer, userId, en }: { transfer: ReceiptTransfer; userId: string; en: boolean }) {
  const { t } = useTranslation();
  const [busy, setBusy] = useState(false);
  const [ready, setReady] = useState<{ blob: Blob; filename: string; version: string } | null>(null);
  const current = ready?.version === transfer.updated_at ? ready : null;
  async function prepare() {
    setBusy(true); setReady(null);
    try {
      // Re-read as the signed-in recipient: RLS and the explicit recipient filter both apply.
      const { data, error } = await supabase.from("transfer_receipt_records").select(RECEIPT_FIELDS).eq("id", transfer.id).eq("recipient_user_id", userId).single();
      if (error) throw error;
      const latest = data as unknown as ReceiptTransfer;
      const purpose = latest.purpose ? t(`motif_${latest.purpose}`, { defaultValue: latest.purpose }) : "";
      const result = await createTransferReceipt(latest, userId, purpose, en);
      setReady({ ...result, version: transfer.updated_at });
    } catch { toast.error(en ? "Unable to prepare this receipt. Please try again." : "Impossible de préparer ce justificatif. Réessayez."); }
    finally { setBusy(false); }
  }
  return current ? <Button size="sm" variant="outline" onClick={() => { void deliverReceipt(current.blob, current.filename).catch(() => toast.error(en ? "Download failed" : "Téléchargement impossible")); }}><Download className="h-4 w-4" />{en ? "Download PDF" : "Télécharger le PDF"}</Button>
    : <Button size="sm" variant="outline" disabled={busy} onClick={() => void prepare()}>{busy ? <Loader2 className="h-4 w-4 animate-spin" /> : <FileText className="h-4 w-4" />}{busy ? (en ? "Preparing…" : "Préparation…") : (en ? "Prepare PDF" : "Préparer le PDF")}</Button>;
}

export function TransferReceipts({ userId }: { userId: string | null }) {
  const { i18n } = useTranslation();
  const en = i18n.resolvedLanguage === "en";
  const [page, setPage] = useState(0);
  const query = useQuery({
    queryKey: ["transfer-receipts", userId, page], enabled: !!userId, refetchInterval: 30_000,
    queryFn: async () => {
      const { data, error, count } = await supabase.from("transfer_receipt_records").select(RECEIPT_FIELDS, { count: "exact" }).eq("recipient_user_id", userId!).order("created_at", { ascending: false }).order("id", { ascending: false }).range(page * 10, page * 10 + 9);
      if (error) throw error;
      return { transfers: (data ?? []) as unknown as ReceiptTransfer[], count: count ?? 0 };
    },
  });
  if (!userId) return null;
  return <section aria-label={en ? "Transfer receipts" : "Justificatifs de virement"} className="space-y-4">
    <div><h2 className="font-display text-xl flex items-center gap-2"><FileText className="h-5 w-5 text-primary" />{en ? "Transfer receipts" : "Justificatifs de virement"}</h2><p className="text-sm text-muted-foreground mt-1">{en ? "Received transfers, for every recorded status. Private demonstration documents." : "Virements reçus, quel que soit leur statut enregistré. Documents privés de démonstration."}</p></div>
    {query.isPending ? <p role="status">{en ? "Loading…" : "Chargement…"}</p> : query.isError ? <div role="alert"><p>{en ? "Receipts could not be loaded." : "Impossible de charger les justificatifs."}</p><Button variant="outline" onClick={() => void query.refetch()}>{en ? "Retry" : "Réessayer"}</Button></div> : query.data.transfers.length === 0 ? <p className="rounded-xl border border-border bg-card p-5 text-sm text-muted-foreground">{en ? "No recorded incoming transfers." : "Aucun virement entrant enregistré."}</p> : <div className="rounded-xl border border-border bg-card divide-y divide-border">
      {query.data.transfers.map(transfer => <article key={transfer.id} aria-label={`Virement ${transfer.id}`} className="p-4 grid gap-3 sm:grid-cols-[minmax(0,1fr)_auto] sm:items-center">
        <div className="min-w-0"><div className="flex flex-wrap items-center gap-2"><p className="font-semibold">{transfer.amount === null ? (en ? "Invalid amount" : "Montant invalide") : Number(transfer.amount).toLocaleString(en ? "en-GB" : "fr-FR", { minimumFractionDigits: 2 })} {transfer.currency}</p><span className="rounded-full bg-secondary px-2 py-1 text-xs">{receiptOutcome(transfer, en).label}</span></div><p className="text-xs text-muted-foreground mt-1">{receiptRecipientStatus(transfer.recipient_status, en)}</p><p className="text-xs text-muted-foreground break-all">CB-{transfer.id.toUpperCase()}</p><p className="text-xs text-muted-foreground">{new Date(transfer.created_at).toLocaleString(en ? "en-GB" : "fr-FR")}</p></div>
        <ReceiptButton transfer={transfer} userId={userId} en={en} />
      </article>)}
    </div>}
    {!!query.data?.count && query.data.count > 10 && <div className="flex items-center justify-between gap-2"><Button variant="outline" disabled={page === 0} onClick={() => setPage(value => value - 1)}>{en ? "Previous" : "Précédent"}</Button><span className="text-xs">Page {page + 1} / {Math.ceil(query.data.count / 10)}</span><Button variant="outline" disabled={(page + 1) * 10 >= query.data.count} onClick={() => setPage(value => value + 1)}>{en ? "Next" : "Suivant"}</Button></div>}
  </section>;
}
