/** Only fields already readable by a transfer's parties; never include KYC files or balances. */
export type ReceiptTransfer = {
  id: string; sender_id: string; recipient_user_id: string | null;
  recipient_identifier: string; amount: number | null; currency: string;
  reference: string | null; purpose: string | null; status: string;
  progress: number; recipient_status: string; recipient_progress: number;
  block_reason: string | null; recipient_block_reason: string | null;
  current_step: string | null; created_at: string; updated_at: string;
};
export const RECEIPT_FIELDS = "id,sender_id,recipient_user_id,recipient_identifier,amount,currency,reference,purpose,status,progress,recipient_status,recipient_progress,block_reason,recipient_block_reason,current_step,created_at,updated_at";

export function receiptOutcome(transfer: ReceiptTransfer, en = false) {
  switch (transfer.status) {
    case "success": return { label: en ? "Completed" : "Validé", reason: en ? "The recorded transfer status is successful. Funds moved between demonstration accounts only." : "Le statut enregistré du virement est réussi. Les fonds ont été déplacés entre comptes de démonstration uniquement." };
    case "cancelled": return { label: en ? "Cancelled" : "Annulé", reason: transfer.block_reason || (en ? "Transfer cancelled. No successful payment is certified." : "Virement annulé. Aucun paiement réussi n’est attesté.") };
    case "blocked": return { label: en ? "Blocked / suspended" : "Bloqué / suspendu", reason: transfer.block_reason || transfer.recipient_block_reason || (en ? "Transfer suspended. No detailed reason was recorded." : "Virement suspendu. Aucun motif détaillé n’a été enregistré.") };
    case "failed": case "rejected": return { label: en ? "Rejected" : "Refusé", reason: transfer.block_reason || transfer.recipient_block_reason || (en ? "Transfer rejected. No detailed reason was recorded." : "Virement refusé. Aucun motif détaillé n’a été enregistré.") };
    default: return { label: en ? "Pending verification" : "En cours de vérification", reason: transfer.block_reason || transfer.recipient_block_reason || (en ? "Verification is ongoing. This document does not confirm a credit or final approval." : "Les vérifications sont en cours. Ce document ne confirme ni crédit ni validation finale.") };
  }
}

/** Readable labels for every recipient-side status written by the transfer migrations; unknown codes stay visible but are never presented as a credit. */
const RECIPIENT_STATUS_LABELS: Record<string, [fr: string, en: string]> = {
  pending: ["En attente de vérification", "Awaiting verification"],
  ok: ["Vérifications destinataire validées", "Recipient checks approved"],
  blocked: [
    "Bloqué : identité du destinataire à vérifier",
    "Blocked: recipient identity to be verified",
  ],
  documents_required: [
    "Justificatifs demandés au destinataire",
    "Supporting documents requested from the recipient",
  ],
  documents_review: [
    "Justificatifs du destinataire en cours d’examen",
    "Recipient documents under review",
  ],
  tier_upgrade_required: [
    "Niveau de compte du destinataire à relever",
    "Recipient account tier upgrade required",
  ],
  sender_purpose_block: [
    "En attente des justificatifs de l’émetteur",
    "Awaiting sender supporting documents",
  ],
  cancelled: ["Annulé", "Cancelled"],
  not_credited: [
    "Non crédité : virement refusé avant création",
    "Not credited: transfer refused before creation",
  ],
};

export function receiptRecipientStatus(status: string, en = false) {
  const label = RECIPIENT_STATUS_LABELS[status];
  if (label) return en ? label[1] : label[0];
  return en
    ? `Unlisted status (${status}), no credit certified`
    : `État non répertorié (${status}), aucun crédit attesté`;
}

export function assertReceiptRecipient(transfer: ReceiptTransfer, userId: string) {
  if (!userId || transfer.recipient_user_id !== userId) throw new Error("Accès au justificatif non autorisé");
}

export async function createTransferReceipt(transfer: ReceiptTransfer, userId: string, purposeLabel: string, en = false) {
  assertReceiptRecipient(transfer, userId);
  const { PDFDocument, StandardFonts, rgb } = await import("pdf-lib");
  const pdf = await PDFDocument.create();
  const regular = await pdf.embedFont(StandardFonts.Helvetica);
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold);
  // Standard PDF fonts support French accents; normalize typography and replace unsupported glyphs safely.
  const safe = (value: string) => Array.from(value.replace(/[\u202f\u00a0\t]/g, " ")).map(char => {
    if (char === "\n" || char === "\r") return char;
    try { regular.encodeText(char); return char; } catch { return "?"; }
  }).join("");
  const navy = rgb(0, 0.23, 0.44), blue = rgb(0.02, 0.43, 0.68), ink = rgb(0.09, 0.17, 0.23), muted = rgb(0.37, 0.43, 0.49);
  const outcome = receiptOutcome(transfer, en);
  const date = (value: string) => new Date(value).toLocaleString(en ? "en-GB" : "fr-FR", { timeZone: "UTC" }) + " UTC";
  const ref = "CB-" + transfer.id.toUpperCase();
  let page = pdf.addPage([595.28, 841.89]), y = 0, pageNumber = 0;
  function startPage() {
    pageNumber++;
    page.drawRectangle({ x: 0, y: 744, width: 596, height: 98, color: navy });
    page.drawText("CITYBANK", { x: 42, y: 795, size: 23, font: bold, color: rgb(1, 1, 1) });
    page.drawText(en ? "TRANSFER RECEIPT" : "JUSTIFICATIF DE VIREMENT", { x: 42, y: 771, size: 11, font: regular, color: rgb(1, 1, 1) });
    page.drawText(en ? "DEMONSTRATION • NOT A TAX INVOICE" : "DÉMONSTRATION • DOCUMENT NON FISCAL", { x: 42, y: 30, size: 8, font: bold, color: muted });
    page.drawText(String(pageNumber), { x: 545, y: 30, size: 9, font: regular, color: muted });
    y = 718;
  }
  function line(text: string, strong = false, size = 10, color = ink) {
    if (y < 65) { page = pdf.addPage([595.28, 841.89]); startPage(); }
    page.drawText(safe(text), { x: 42, y, size, font: strong ? bold : regular, color }); y -= size + 6;
  }
  function wrapped(text: string) {
    for (const paragraph of safe(text).split(/\r?\n/)) {
      let current = "";
      for (const word of paragraph.split(" ")) {
        const candidate = current ? current + " " + word : word;
        if (regular.widthOfTextAtSize(candidate, 10) > 505 && current) { line(current); current = ""; }
        if (regular.widthOfTextAtSize(word, 10) > 505) {
          for (const char of word) {
            if (regular.widthOfTextAtSize(current + char, 10) > 505) { line(current); current = ""; }
            current += char;
          }
        } else current = current ? current + " " + word : word;
      }
      line(current);
    }
  }
  function field(label: string, value: string) { line(label.toUpperCase(), true, 8, muted); wrapped(value); y -= 6; }
  startPage();
  line(outcome.label.toUpperCase(), true, 18, blue); y -= 8;
  field(en ? "Document reference" : "Référence du document", ref);
  field(en ? "Transfer amount" : "Montant du virement", transfer.amount === null ? (en ? "Invalid / not provided" : "Invalide / non renseigné") : Number(transfer.amount).toLocaleString(en ? "en-GB" : "fr-FR", { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + " " + transfer.currency);
  field(en ? "Created / last updated" : "Création / dernière mise à jour", date(transfer.created_at) + " / " + date(transfer.updated_at));
  field(en ? "Sender identifier" : "Identifiant émetteur", transfer.sender_id);
  field(en ? "Beneficiary" : "Destinataire", transfer.recipient_identifier);
  field(en ? "Transfer purpose" : "Motif déclaré du virement", purposeLabel || (en ? "Not provided" : "Non renseigné"));
  field(en ? "Payment reference" : "Référence / communication", transfer.reference || (en ? "Not provided" : "Non renseignée"));
  field(en ? "Outcome and explanation" : "Résultat et explication", outcome.reason);
  if (transfer.status !== "success" && transfer.recipient_block_reason && transfer.recipient_block_reason !== outcome.reason) field(en ? "Beneficiary-side reason" : "Motif côté destinataire", transfer.recipient_block_reason);
  field(en ? "Recorded verification state" : "État de vérification enregistré", `${en ? "Sender" : "Émetteur"} : ${transfer.progress}% · ${en ? "Recipient" : "Destinataire"} : ${transfer.recipient_progress}% (${receiptRecipientStatus(transfer.recipient_status, en)})`);
  field(en ? "Document generated" : "Document généré le", date(new Date().toISOString()));
  wrapped(en ? "Private snapshot of the recorded transfer at generation time. Download again for the latest status. This is not a commercial invoice, SWIFT confirmation or proof of a real bank payment. No fees or taxes are certified." : "Document privé reflétant les données enregistrées au moment de sa génération. Téléchargez une nouvelle version pour obtenir le dernier statut. Ce justificatif n’est ni une facture commerciale, ni une confirmation SWIFT, ni une preuve de paiement bancaire réel. Aucun frais ni taxe n’est attesté.");
  pdf.setTitle("CITYBANK - " + ref); pdf.setAuthor("CITYBANK - Démonstration");
  const bytes = await pdf.save();
  return { blob: new Blob([new Uint8Array(bytes)], { type: "application/pdf" }), filename: `CITYBANK-virement-${transfer.id}-${transfer.status}.pdf` };
}

export async function deliverReceipt(blob: Blob, filename: string) {
  const file = new File([blob], filename, { type: "application/pdf" });
  if (matchMedia("(pointer: coarse)").matches && navigator.canShare?.({ files: [file] })) {
    try { await navigator.share({ files: [file], title: filename }); return; }
    catch (error) { if ((error as DOMException).name === "AbortError") return; }
  }
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a"); link.href = url; link.download = filename;
  document.body.appendChild(link); link.click(); link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 30_000);
}
