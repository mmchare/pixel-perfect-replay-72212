import { Blob as NodeBlob } from "node:buffer";
import { beforeAll, afterAll, vi, describe, expect, it } from "vitest";
import { PDFDocument } from "pdf-lib";
import { assertReceiptRecipient, createTransferReceipt, receiptOutcome, type ReceiptTransfer } from "@/lib/transfer-receipt";
beforeAll(() => vi.stubGlobal("Blob", NodeBlob));
afterAll(() => vi.unstubAllGlobals());
const transfer: ReceiptTransfer = {
  id: "11111111-2222-4333-8444-555555555555", sender_id: "sender", recipient_user_id: "recipient",
  recipient_identifier: "@demo", amount: 25, currency: "CAD", reference: "Démonstration", purpose: "don_familial",
  status: "success", progress: 100, recipient_status: "ok", recipient_progress: 100,
  block_reason: null, recipient_block_reason: null, current_step: "confirm",
  created_at: "2026-12-15T09:00:00Z", updated_at: "2026-12-15T09:02:00Z",
};
describe("Transfer receipts", () => {
  it("authorizes only the identified recipient", () => {
    expect(() => assertReceiptRecipient(transfer, "recipient")).not.toThrow();
    expect(() => assertReceiptRecipient(transfer, "sender")).toThrow("non autorisé");
    expect(() => assertReceiptRecipient({ ...transfer, recipient_user_id: null }, "recipient")).toThrow();
  });
  it("does not certify a pending transfer as a successful credit", () => {
    expect(receiptOutcome({ ...transfer, status: "verifying" }).reason).toContain("ne confirme ni crédit");
  });
  it("retains the recorded refusal reason", () => {
    expect(receiptOutcome({ ...transfer, status: "failed", block_reason: "Solde insuffisant" }).reason).toBe("Solde insuffisant");
  });
  it("keeps a recipient-side blocking reason when no sender reason exists", () => {
    expect(receiptOutcome({ ...transfer, status: "blocked", recipient_block_reason: "Identité à vérifier" }).reason).toBe("Identité à vérifier");
  });
  it("never describes a cancellation as a completed payment", () => {
    const outcome = receiptOutcome({ ...transfer, status: "cancelled" });
    expect(outcome.label).toBe("Annulé"); expect(outcome.reason).toContain("Aucun paiement réussi");
  });
  it("does not reuse stale blocking reasons for a successful transfer", () => {
    expect(receiptOutcome({ ...transfer, block_reason: "Ancien refus" }).reason).not.toContain("Ancien refus");
  });
  it.each(["success", "blocked", "failed", "cancelled", "verifying"])("creates a valid PDF for %s", async status => {
    const result = await createTransferReceipt({ ...transfer, status }, "recipient", "Don familial");
    expect(result.blob.type).toBe("application/pdf");
    const doc = await PDFDocument.load(new Uint8Array(await result.blob.arrayBuffer()));
    expect(doc.getPageCount()).toBeGreaterThan(0);
    expect(doc.getTitle()).toContain(transfer.id.toUpperCase());
    expect(result.filename).toContain(status);
  });
  it("paginates long reasons without failing on unsupported Unicode", async () => {
    const result = await createTransferReceipt({ ...transfer, status: "blocked", block_reason: "Motif détaillé 🏦\n".repeat(150) }, "recipient", "Don familial");
    expect((await PDFDocument.load(new Uint8Array(await result.blob.arrayBuffer()))).getPageCount()).toBeGreaterThan(1);
  });
});
