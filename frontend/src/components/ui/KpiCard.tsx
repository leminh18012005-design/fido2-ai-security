import { useEffect, useState, type ReactNode } from 'react'
import { motion, useReducedMotion } from 'framer-motion'

export type KpiTone = 'emerald' | 'cyan' | 'violet' | 'amber' | 'rose' | 'blue'

type KpiCardProps = {
  label: string
  value: number
  icon: ReactNode
  tone?: KpiTone
  suffix?: string
  active?: boolean
  delay?: number
  onClick?: () => void
}

export function KpiCard({
  label,
  value,
  icon,
  tone = 'emerald',
  suffix = '',
  active = false,
  delay = 0,
  onClick,
}: KpiCardProps) {
  const reduced = useReducedMotion()
  const target = Number.isFinite(value) ? Math.max(0, Math.round(value)) : 0
  const [display, setDisplay] = useState(reduced ? target : 0)

  useEffect(() => {
    if (reduced) {
      setDisplay(target)
      return
    }
    let raf = 0
    const start = performance.now()
    const duration = 420
    const step = (now: number) => {
      const progress = Math.min(1, (now - start) / duration)
      const eased = 1 - Math.pow(1 - progress, 3)
      setDisplay(Math.round(target * eased))
      if (progress < 1) raf = requestAnimationFrame(step)
    }
    raf = requestAnimationFrame(step)
    return () => cancelAnimationFrame(raf)
  }, [target, reduced])

  const Tag = onClick ? motion.button : motion.div
  return (
    <Tag
      type={onClick ? 'button' : undefined}
      onClick={onClick}
      initial={reduced ? false : { opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.28, delay, ease: 'easeOut' }}
      className={`fg-kpi fg-kpi-${tone} ${onClick ? 'fg-kpi-interactive' : ''} ${active ? 'is-active' : ''}`.trim()}
    >
      <div className="fg-kpi-top">
        <span className="fg-kpi-icon">{icon}</span>
        <span className="fg-kpi-label">{label}</span>
      </div>
      <div className="fg-kpi-value">
        <strong>{display.toLocaleString()}</strong>
        {suffix && <small>{suffix}</small>}
      </div>
    </Tag>
  )
}
