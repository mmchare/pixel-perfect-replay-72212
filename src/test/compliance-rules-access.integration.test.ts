import { describe, expect, it } from "vitest";

// Run only with temporary accounts and fixture IDs in the isolated demo.
const url = process.env["CITYBANK_TEST_URL"];
const key = process.env["CITYBANK_TEST_KEY"];
const token = process.env["CITYBANK_TEST_TOKEN"];
const activeId = process.env["CITYBANK_TEST_ACTIVE_RULE"];
const inactiveId = process.env["CITYBANK_TEST_INACTIVE_RULE"];
const mode = process.env["CITYBANK_TEST_RULE_ACCESS"];
const suite = url && key && token && activeId && inactiveId && mode ? describe : describe.skip;

async function readRules(authToken?: string) {
  const response = await fetch(
    `${url}/rest/v1/compliance_rules?select=id,active&id=in.(${activeId},${inactiveId})`,
    { headers: { apikey: key!, ...(authToken ? { Authorization: `Bearer ${authToken}` } : {}) } },
  );
  expect(response.ok).toBe(true);
  return (await response.json()) as { id: string; active: boolean }[];
}

suite("Compliance rules: scoped read access", () => {
  it("keeps active transfer rules available to signed-in clients", async () => {
    expect(await readRules(token)).toContainEqual({ id: activeId, active: true });
  });

  it("reserves inactive configuration for administrators", async () => {
    const rows = await readRules(token);
    if (mode === "admin") {
      expect(rows).toContainEqual({ id: inactiveId, active: false });
    } else {
      expect(rows).not.toContainEqual({ id: inactiveId, active: false });
      expect(rows).toHaveLength(1);
    }
  });

  it("does not expose any rules to signed-out visitors", async () => {
    expect(await readRules()).toEqual([]);
  });
});