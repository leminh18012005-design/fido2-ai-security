import type { ReactNode } from 'react'

export type BadgeTone = 'low' | 'guarded' | 'high' | 'critical' | 'neutral' | 'info' | 'violet'

type BadgeProps = {
  tone?: BadgeTone
  pulse?: boolean
  icon?: ReactNode
  children: ReactNode
  className?: string
}

export function Badge({ tone = 'neutral', pulse = false, icon, children, className = '' }: BadgeProps) {
  const shouldPulse = pulse || tone === 'critical'
  return (
    <span className={`fg-badge fg-badge-${tone} ${shouldPulse ? 'fg-badge-pulse' : ''} ${className}`.trim()}>
      {icon}
      <span>{children}</span>
    </span>
  )
}
