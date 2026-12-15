import { describe, expect, it } from "vitest";

// Opt-in: run against temporary accounts in the isolated demo only.
const url = process.env["CITYBANK_TEST_URL"];
const key = process.env["CITYBANK_TEST_KEY"];
const token = process.env["CITYBANK_TEST_TOKEN"];
const sender = process.env["CITYBANK_TEST_SENDER"];
const recipient = process.env["CITYBANK_TEST_RECIPIENT_TAG"];
const enabled = !!url && !!key && !!token && !!sender && !!recipient;
const suite = enabled ? describe : describe.skip;
async function request(path: string, data?: object) {
  const res = await fetch(`${url}/rest/v1/${path}`, {
    method: data ? "POST" : "GET",
    headers: { apikey: key!, Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    ...(data ? { body: JSON.stringify(data) } : {}),
  });
  const text = await res.text();
  return { ok: res.ok, data: text ? JSON.parse(text) : null };
}
async function wallet() {
  const result = await request(`wallets?user_id=eq.${sender}&currency=eq.CAD&select=id,balance`);
  expect(result.ok).toBe(true);
  return result.data[0] as { id: string; balance: number };
}
async function start(amount: number, to = recipient) {
  const source = await wallet();
  const result = await request("rpc/start_transfer", { _from_wallet: source.id, _recipient: to,
    _amount: amount, _reference: "DÉMO — test de contrôle final", _purpose: "don_familial" });
  expect(result.ok).toBe(true);
  return result.data as string;
}
suite("Isolated demonstration: final debit controls", () => {
  it("never debits a cancelled transfer", async () => {
    const before = await wallet(); const id = await start(1);
    expect((await request("rpc/cancel_transfer", { _id: id, _reason: "DÉMO — annulation de test" })).ok).toBe(true);
    const result = await request("rpc/complete_transfer", { _id: id });
    expect(result.ok).toBe(false); expect(result.data.message).toContain("annulé");
    expect((await wallet()).balance).toBe(before.balance);
  });
  it("never debits a transfer without an identified recipient", async () => {
    const before = await wallet(); const id = await start(1, "@demo-destinataire-inexistant");
    const result = await request("rpc/complete_transfer", { _id: id });
    expect(result.ok).toBe(false); expect(result.data.message).toContain("non identifié");
    expect((await wallet()).balance).toBe(before.balance);
    await request("rpc/cancel_transfer", { _id: id, _reason: "DÉMO — clôture de test" });
  });
  it("rechecks the balance after another pending transfer completes, and never double-debits", async () => {
    const before = await wallet(); expect(before.balance).toBeGreaterThan(0);
    const amount = Math.floor(before.balance * 0.6 * 100) / 100;
    const first = await start(amount); const second = await start(amount);
    const completed = await request("rpc/complete_transfer", { _id: first });
    expect(completed.ok, JSON.stringify(completed.data)).toBe(true);
    const after = await wallet(); expect(after.balance).toBeCloseTo(before.balance - amount, 2);
    expect((await request("rpc/complete_transfer", { _id: first })).ok).toBe(true);
    expect((await wallet()).balance).toBe(after.balance);
    const rejected = await request("rpc/complete_transfer", { _id: second });
    expect(rejected.ok).toBe(false); expect(rejected.data.message).toContain("Solde insuffisant");
    expect((await wallet()).balance).toBe(after.balance);
    await request("rpc/cancel_transfer", { _id: second, _reason: "DÉMO — clôture de test" });
  });
});
