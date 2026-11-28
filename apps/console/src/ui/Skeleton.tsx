import "./skeleton.css";

export function Skeleton({
  label,
  compact = false,
}: {
  label: string;
  compact?: boolean;
}) {
  return (
    <div
      className={`ui-skeleton ${compact ? "ui-skeleton-compact" : ""}`}
      role="status"
      aria-live="polite"
      aria-busy="true"
    >
      <span className="ui-skeleton-label">{label}</span>
      <div className="ui-skeleton-shapes" aria-hidden="true">
        <i className="ui-skeleton-heading" />
        <i />
        <i />
        <i />
        {!compact && (
          <div className="ui-skeleton-cards">
            <i />
            <i />
            <i />
          </div>
        )}
      </div>
    </div>
  );
}
