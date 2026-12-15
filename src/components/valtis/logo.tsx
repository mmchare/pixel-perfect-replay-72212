// Provisional CITYBANK mark (three pillars). Rename in one place: BRAND_NAME.
export const BRAND_NAME = "CITYBANK";

export function ValtisLogo({ className = "", inverted = false }: { className?: string; inverted?: boolean }) {
  return (
    <div className={`brand-logo flex items-center gap-2 ${className}`}>
      <svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true" className={inverted ? "text-primary-foreground" : "text-primary"}>
        <path d="M3 7.5 12 3l9 4.5v1H3z" fill="currentColor" />
        <rect x="5" y="10" width="2.5" height="8" fill="currentColor" />
        <rect x="10.75" y="10" width="2.5" height="8" fill="currentColor" />
        <rect x="16.5" y="10" width="2.5" height="8" fill="currentColor" />
        <rect x="3" y="19" width="18" height="2" fill="currentColor" />
      </svg>
      <span className={`text-lg font-semibold tracking-[0.08em] ${inverted ? "text-primary-foreground" : "text-navy"}`}>
        {BRAND_NAME}
      </span>
    </div>
  );
}
