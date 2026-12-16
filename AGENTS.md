<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `get_connector_setup_url` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

- TS strictness flags (noUncheckedIndexedAccess, exactOptionalPropertyTypes, etc.) removed from tsconfig: ValtisBank source was written without them and must be preserved as-is.

- Shared navigation lives in src/components/valtis/app-shell.tsx around the authenticated Outlet; preserve page actions and the existing access guard.
- CITYBANK colors and legacy gold aliases live in src/styles.css; use semantic tokens and Source Sans 3 for presentation.

- Initialize i18n with a stable French locale and restore browser preferences after mount; this avoids SSR hydration mismatch.

- Card detail uses cards_.$cardId.tsx to keep /cards/:cardId independent of the card-list page, which is not a layout.

- Final demo-transfer debits are atomic in complete_transfer; verify cancellation, both account owners/currencies, KYC, recipient and balance after row locks.
- If cancellation precedes transfer creation completion, cancel the returned transfer ID before starting progress.
- Compliance-rule SELECT access exposes active rules to authenticated transfer clients and inactive rules only to admins; keep admin-only writes unchanged to preserve transfer evaluation and private draft configuration.

- Transfer receipt PDFs are generated on demand from a fresh recipient-scoped RLS read; keep them private and explicitly demo-only, never certify pending transfers as paid.
- Transfer receipt status/reason mapping and PDF generation live in src/lib/transfer-receipt.ts; retain pagination and recorded reasons without inventing fiscal or banking assertions.
