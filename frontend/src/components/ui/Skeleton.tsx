type SkeletonProps = {
  variant?: 'card' | 'kpi' | 'row' | 'chart'
  count?: number
  className?: string
}

export function Skeleton({ variant = 'card', count = 1, className = '' }: SkeletonProps) {
  return (
    <div className={`fg-skeleton-group fg-skeleton-${variant}-group ${className}`.trim()} aria-busy="true">
      {Array.from({ length: count }).map((_, idx) => (
        <div key={idx} className={`fg-skeleton fg-skeleton-${variant}`} />
      ))}
    </div>
  )
}
