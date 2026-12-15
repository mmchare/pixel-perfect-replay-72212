import { useState } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Switch } from "@/components/ui/switch";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { SlidersHorizontal, Plus, Trash2, Loader2, ListChecks } from "lucide-react";
import {
  useTransferPurposes,
  useComplianceRules,
  CONDITION_LABELS,
  UNLOCK_LABELS,
  type ComplianceRule,
  type PurposeDoc,
} from "@/lib/compliance-config";

function docsToText(docs: PurposeDoc[]) {
  return (docs ?? []).map((d) => `${d.code} | ${d.label}`).join("\n");
}
function textToDocs(text: string): PurposeDoc[] {
  return text
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => {
      const [code, ...rest] = line.split("|");
      const label = rest.join("|").trim();
      return { code: (code ?? "").trim(), label: label || (code ?? "").trim() };
    })
    .filter((d) => d.code);
}

export function AdminComplianceConfig() {
  const qc = useQueryClient();
  const { data: purposes } = useTransferPurposes(false);
  const { data: rules } = useComplianceRules(false);
  const [busy, setBusy] = useState(false);

  // ---- Motifs ----
  const [purposeOpen, setPurposeOpen] = useState(false);
  const [pCode, setPCode] = useState("");
  const [pFr, setPFr] = useState("");
  const [pEn, setPEn] = useState("");
  const [pDetail, setPDetail] = useState(false);
  const [pOrder, setPOrder] = useState("100");

  async function createPurpose() {
    if (!pCode.trim() || !pFr.trim()) return toast.error("Code et libellé français requis");
    setBusy(true);
    const { error } = await supabase.from("transfer_purposes").insert({
      code: pCode.trim().toLowerCase().replace(/\s+/g, "_"),
      label_fr: pFr.trim(),
      label_en: pEn.trim() || null,
      requires_detail: pDetail,
      sort_order: Number(pOrder) || 100,
    } as never);
    setBusy(false);
    if (error) return toast.error(error.message);
    toast.success("Motif ajouté");
    setPurposeOpen(false);
    setPCode(""); setPFr(""); setPEn(""); setPDetail(false); setPOrder("100");
    qc.invalidateQueries({ queryKey: ["transfer-purposes"] });
  }

  async function togglePurpose(id: string, active: boolean) {
    const { error } = await supabase.from("transfer_purposes").update({ active } as never).eq("id", id);
    if (error) return toast.error(error.message);
    qc.invalidateQueries({ queryKey: ["transfer-purposes"] });
  }

  async function deletePurpose(id: string) {
    const { error } = await supabase.from("transfer_purposes").delete().eq("id", id);
    if (error) return toast.error(error.message);
    toast.success("Motif supprimé");
    qc.invalidateQueries({ queryKey: ["transfer-purposes"] });
  }

  // ---- Règles ----
  const [ruleOpen, setRuleOpen] = useState(false);
  const [rName, setRName] = useState("");
  const [rSide, setRSide] = useState<ComplianceRule["side"]>("recipient");
  const [rKind, setRKind] = useState<ComplianceRule["condition_kind"]>("purpose");
  const [rPurpose, setRPurpose] = useState("");
  const [rAmount, setRAmount] = useState("");
  const [rPct, setRPct] = useState("63");
  const [rReason, setRReason] = useState("");
  const [rDocs, setRDocs] = useState("");
  const [rUnlock, setRUnlock] = useState<ComplianceRule["unlock_mode"]>("documents");
  const [rPriority, setRPriority] = useState("100");

  async function createRule() {
    if (!rName.trim() || !rReason.trim()) return toast.error("Nom et motif de blocage requis");
    const pct = Number(rPct);
    if (!pct || pct < 1 || pct > 99) return toast.error("Le pourcentage doit être entre 1 et 99");
    setBusy(true);
    const { error } = await supabase.from("compliance_rules").insert({
      name: rName.trim(),
      side: rSide,
      condition_kind: rKind,
      purpose_code: rKind === "purpose" || rPurpose ? rPurpose || null : null,
      min_amount_cad: rKind === "amount_threshold" ? Number(rAmount) || 0 : null,
      block_percentage: pct,
      reason: rReason.trim(),
      required_documents: textToDocs(rDocs),
      unlock_mode: rUnlock,
      priority: Number(rPriority) || 100,
    } as never);
    setBusy(false);
    if (error) return toast.error(error.message);
    toast.success("Règle créée");
    setRuleOpen(false);
    setRName(""); setRReason(""); setRDocs(""); setRAmount(""); setRPct("63"); setRPriority("100");
    qc.invalidateQueries({ queryKey: ["compliance-rules"] });
  }

  async function toggleRule(id: string, active: boolean) {
    const { error } = await supabase.from("compliance_rules").update({ active } as never).eq("id", id);
    if (error) return toast.error(error.message);
    qc.invalidateQueries({ queryKey: ["compliance-rules"] });
  }

  async function updateRule(id: string, patch: Record<string, unknown>) {
    const { error } = await supabase.from("compliance_rules").update(patch as never).eq("id", id);
    if (error) return toast.error(error.message);
    toast.success("Règle mise à jour");
    qc.invalidateQueries({ queryKey: ["compliance-rules"] });
  }

  async function deleteRule(id: string) {
    const { error } = await supabase.from("compliance_rules").delete().eq("id", id);
    if (error) return toast.error(error.message);
    toast.success("Règle supprimée");
    qc.invalidateQueries({ queryKey: ["compliance-rules"] });
  }

  return (
    <section className="space-y-6 pt-4 border-t border-border/40">
      <div className="flex items-center gap-2">
        <SlidersHorizontal className="w-5 h-5 text-primary" />
        <h2 className="font-display text-xl">Paramètres de conformité</h2>
      </div>
      <p className="text-xs text-muted-foreground">
        Ajoutez ou modifiez les motifs de virement, les conditions de blocage, le pourcentage d'arrêt de la jauge et les
        documents exigés — côté émetteur ou destinataire — sans intervention technique.
      </p>

      {/* Motifs */}
      <div className="space-y-3">
        <div className="flex items-center justify-between">
          <h3 className="text-sm font-semibold flex items-center gap-2"><ListChecks className="w-4 h-4" /> Motifs de virement</h3>
          <Dialog open={purposeOpen} onOpenChange={setPurposeOpen}>
            <DialogTrigger asChild>
              <Button size="sm" variant="outline"><Plus className="w-3.5 h-3.5" /> Nouveau motif</Button>
            </DialogTrigger>
            <DialogContent>
              <DialogHeader><DialogTitle>Nouveau motif de virement</DialogTitle></DialogHeader>
              <div className="space-y-3">
                <div className="space-y-1.5">
                  <Label htmlFor="p-code">Code interne</Label>
                  <Input id="p-code" placeholder="achat_oeuvre" value={pCode} onChange={(e) => setPCode(e.target.value)} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="p-fr">Libellé (français)</Label>
                  <Input id="p-fr" value={pFr} onChange={(e) => setPFr(e.target.value)} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="p-en">Libellé (anglais)</Label>
                  <Input id="p-en" value={pEn} onChange={(e) => setPEn(e.target.value)} />
                </div>
                <div className="flex items-center justify-between rounded-lg border border-border p-3">
                  <Label htmlFor="p-detail" className="text-xs">Demander une description libre au client</Label>
                  <Switch id="p-detail" checked={pDetail} onCheckedChange={setPDetail} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="p-order">Ordre d'affichage</Label>
                  <Input id="p-order" type="number" value={pOrder} onChange={(e) => setPOrder(e.target.value)} />
                </div>
                <Button variant="gold" onClick={createPurpose} disabled={busy} className="w-full">
                  {busy ? <Loader2 className="w-4 h-4 animate-spin" /> : <Plus className="w-4 h-4" />} Ajouter le motif
                </Button>
              </div>
            </DialogContent>
          </Dialog>
        </div>
        <div className="rounded-xl border border-border overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-surface/40 text-xs uppercase tracking-wider text-muted-foreground">
              <tr>
                <th className="text-left px-3 py-2">Libellé</th>
                <th className="text-left px-3 py-2">Code</th>
                <th className="text-left px-3 py-2">Description libre</th>
                <th className="text-left px-3 py-2">Actif</th>
                <th className="text-right px-3 py-2"></th>
              </tr>
            </thead>
            <tbody>
              {(purposes ?? []).map((p) => (
                <tr key={p.id} className="border-t border-border/40">
                  <td className="px-3 py-2">{p.label_fr}</td>
                  <td className="px-3 py-2 text-xs text-muted-foreground">{p.code}</td>
                  <td className="px-3 py-2 text-xs">{p.requires_detail ? "Oui" : "Non"}</td>
                  <td className="px-3 py-2">
                    <Switch checked={p.active} onCheckedChange={(v) => togglePurpose(p.id, v)} />
                  </td>
                  <td className="px-3 py-2 text-right">
                    <Button size="sm" variant="ghost" className="text-destructive" onClick={() => deletePurpose(p.id)}>
                      <Trash2 className="w-3.5 h-3.5" />
                    </Button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      {/* Règles */}
      <div className="space-y-3">
        <div className="flex items-center justify-between">
          <h3 className="text-sm font-semibold">Règles de blocage</h3>
          <Dialog open={ruleOpen} onOpenChange={setRuleOpen}>
            <DialogTrigger asChild>
              <Button size="sm" variant="outline"><Plus className="w-3.5 h-3.5" /> Nouvelle règle</Button>
            </DialogTrigger>
            <DialogContent className="max-h-[90vh] overflow-y-auto">
              <DialogHeader><DialogTitle>Nouvelle règle de conformité</DialogTitle></DialogHeader>
              <div className="space-y-3">
                <div className="space-y-1.5">
                  <Label htmlFor="r-name">Nom de la règle</Label>
                  <Input id="r-name" placeholder="Objets d'art spéciaux" value={rName} onChange={(e) => setRName(e.target.value)} />
                </div>
                <div className="grid grid-cols-2 gap-3">
                  <div className="space-y-1.5">
                    <Label>Côté concerné</Label>
                    <Select value={rSide} onValueChange={(v) => setRSide(v as ComplianceRule["side"])}>
                      <SelectTrigger><SelectValue /></SelectTrigger>
                      <SelectContent>
                        <SelectItem value="sender">Émetteur</SelectItem>
                        <SelectItem value="recipient">Destinataire</SelectItem>
                      </SelectContent>
                    </Select>
                  </div>
                  <div className="space-y-1.5">
                    <Label>Condition</Label>
                    <Select value={rKind} onValueChange={(v) => setRKind(v as ComplianceRule["condition_kind"])}>
                      <SelectTrigger><SelectValue /></SelectTrigger>
                      <SelectContent>
                        {Object.entries(CONDITION_LABELS).map(([k, label]) => (
                          <SelectItem key={k} value={k}>{label}</SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                </div>
                {(rKind === "purpose" || rKind === "amount_threshold") && (
                  <div className="space-y-1.5">
                    <Label>Motif visé {rKind === "amount_threshold" && "(optionnel)"}</Label>
                    <Select value={rPurpose} onValueChange={setRPurpose}>
                      <SelectTrigger><SelectValue placeholder="Tous les motifs" /></SelectTrigger>
                      <SelectContent>
                        {(purposes ?? []).map((p) => (
                          <SelectItem key={p.code} value={p.code}>{p.label_fr}</SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                )}
                {rKind === "amount_threshold" && (
                  <div className="space-y-1.5">
                    <Label htmlFor="r-amount">Montant minimum (CAD)</Label>
                    <Input id="r-amount" type="number" value={rAmount} onChange={(e) => setRAmount(e.target.value)} />
                  </div>
                )}
                <div className="grid grid-cols-2 gap-3">
                  <div className="space-y-1.5">
                    <Label htmlFor="r-pct">Blocage de la jauge à (%)</Label>
                    <Input id="r-pct" type="number" min="1" max="99" value={rPct} onChange={(e) => setRPct(e.target.value)} />
                  </div>
                  <div className="space-y-1.5">
                    <Label htmlFor="r-priority">Priorité (plus petit = d'abord)</Label>
                    <Input id="r-priority" type="number" value={rPriority} onChange={(e) => setRPriority(e.target.value)} />
                  </div>
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="r-reason">Message affiché au client</Label>
                  <Textarea id="r-reason" rows={3} value={rReason} onChange={(e) => setRReason(e.target.value)} />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="r-docs">Documents exigés — une ligne par document : <code>code | libellé</code></Label>
                  <Textarea
                    id="r-docs"
                    rows={4}
                    placeholder={"export_license | Licence d'exportation internationale\ncollector_card | Carte de collectionneur"}
                    value={rDocs}
                    onChange={(e) => setRDocs(e.target.value)}
                  />
                </div>
                <div className="space-y-1.5">
                  <Label>Mode de déblocage</Label>
                  <Select value={rUnlock} onValueChange={(v) => setRUnlock(v as ComplianceRule["unlock_mode"])}>
                    <SelectTrigger><SelectValue /></SelectTrigger>
                    <SelectContent>
                      {Object.entries(UNLOCK_LABELS).map(([k, label]) => (
                        <SelectItem key={k} value={k}>{label}</SelectItem>
                      ))}
                    </SelectContent>
                  </Select>
                </div>
                <Button variant="gold" onClick={createRule} disabled={busy} className="w-full">
                  {busy ? <Loader2 className="w-4 h-4 animate-spin" /> : <Plus className="w-4 h-4" />} Créer la règle
                </Button>
              </div>
            </DialogContent>
          </Dialog>
        </div>
        <div className="rounded-xl border border-border overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="bg-surface/40 text-xs uppercase tracking-wider text-muted-foreground">
              <tr>
                <th className="text-left px-3 py-2">Règle</th>
                <th className="text-left px-3 py-2">Côté</th>
                <th className="text-left px-3 py-2">Condition</th>
                <th className="text-left px-3 py-2">Blocage</th>
                <th className="text-left px-3 py-2">Documents</th>
                <th className="text-left px-3 py-2">Actif</th>
                <th className="text-right px-3 py-2"></th>
              </tr>
            </thead>
            <tbody>
              {(rules ?? []).map((r) => (
                <tr key={r.id} className="border-t border-border/40 align-top">
                  <td className="px-3 py-2">
                    <span className="block font-medium">{r.name}</span>
                    <span className="block text-[11px] text-muted-foreground max-w-xs">{r.reason}</span>
                  </td>
                  <td className="px-3 py-2 text-xs">{r.side === "sender" ? "Émetteur" : "Destinataire"}</td>
                  <td className="px-3 py-2 text-xs">
                    {CONDITION_LABELS[r.condition_kind]}
                    {r.purpose_code && <span className="block text-muted-foreground">{r.purpose_code}</span>}
                    {r.min_amount_cad != null && (
                      <span className="block text-muted-foreground">{Number(r.min_amount_cad).toLocaleString("fr-CA")} CAD</span>
                    )}
                  </td>
                  <td className="px-3 py-2">
                    <Input
                      type="number"
                      min="1"
                      max="99"
                      defaultValue={r.block_percentage}
                      className="h-8 w-20"
                      onBlur={(e) => {
                        const v = Number(e.target.value);
                        if (v >= 1 && v <= 99 && v !== r.block_percentage) updateRule(r.id, { block_percentage: v });
                      }}
                    />
                    <span className="block text-[10px] text-muted-foreground mt-1">{UNLOCK_LABELS[r.unlock_mode]}</span>
                  </td>
                  <td className="px-3 py-2">
                    <Textarea
                      rows={Math.max(2, (r.required_documents ?? []).length)}
                      defaultValue={docsToText(r.required_documents ?? [])}
                      className="text-[11px] min-w-56"
                      onBlur={(e) => {
                        const next = textToDocs(e.target.value);
                        if (JSON.stringify(next) !== JSON.stringify(r.required_documents ?? [])) {
                          updateRule(r.id, { required_documents: next });
                        }
                      }}
                    />
                  </td>
                  <td className="px-3 py-2">
                    <Switch checked={r.active} onCheckedChange={(v) => toggleRule(r.id, v)} />
                  </td>
                  <td className="px-3 py-2 text-right">
                    <Button size="sm" variant="ghost" className="text-destructive" onClick={() => deleteRule(r.id)}>
                      <Trash2 className="w-3.5 h-3.5" />
                    </Button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {(!rules || rules.length === 0) && (
            <div className="px-4 py-8 text-center text-sm text-muted-foreground">Aucune règle configurée.</div>
          )}
        </div>
      </div>
    </section>
  );
}
