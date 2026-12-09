import { useEffect, useState } from 'react'
import { motion, useReducedMotion } from 'framer-motion'
import { normalizeRiskTone, riskToneColor } from '../../utils/security'

type RiskGaugeProps = {
  score: number | null
  max?: number
  level?: string
  label?: string
  size?: number
}

export function RiskGauge({ score, max = 100, level, label, size = 168 }: RiskGaugeProps) {
  const reduced = useReducedMotion()
  const safeMax = max > 0 ? max : 100
  const numeric = score === null ? 0 : Math.max(0, Math.min(safeMax, Math.round(score)))
  const [display, setDisplay] = useState(reduced ? numeric : 0)

  useEffect(() => {
    if (score === null) {
      setDisplay(0)
      return
    }
    if (reduced) {
      setDisplay(numeric)
      return
    }
    let raf = 0
    const start = performance.now()
    const step = (now: number) => {
      const p = Math.min(1, (now - start) / 480)
      setDisplay(Math.round(numeric * (1 - Math.pow(1 - p, 3))))
      if (p < 1) raf = requestAnimationFrame(step)
    }
    raf = requestAnimationFrame(step)
    return () => cancelAnimationFrame(raf)
  }, [numeric, score, reduced])

  const tone = normalizeRiskTone(level)
  const stroke = riskToneColor(tone)
  const ratio = score === null ? 0 : numeric / safeMax
  const radius = 56
  const circumference = Math.PI * radius
  const dashOffset = circumference * (1 - ratio)

  return (
    <div className="fg-gauge" style={{ width: size }}>
      <svg viewBox="0 0 140 88" className="fg-gauge-svg" aria-hidden="true">
        <path
          d="M 14 74 A 56 56 0 0 1 126 74"
          fill="none"
          stroke="var(--fg-track)"
          strokeWidth="11"
          strokeLinecap="round"
        />
        <motion.path
          d="M 14 74 A 56 56 0 0 1 126 74"
          fill="none"
          stroke={stroke}
          strokeWidth="11"
          strokeLinecap="round"
          strokeDasharray={circumference}
          initial={reduced ? { strokeDashoffset: dashOffset } : { strokeDashoffset: circumference }}
          animate={{ strokeDashoffset: dashOffset }}
          transition={{ duration: 0.48, ease: 'easeOut' }}
          style={{ filter: `drop-shadow(0 0 8px ${stroke}66)` }}
        />
      </svg>
      <div className="fg-gauge-center">
        <strong style={{ color: score === null ? 'var(--fg-muted)' : stroke }}>
          {score === null ? '—' : display}
        </strong>
        <small>/{safeMax}</small>
      </div>
      {label && <span className="fg-gauge-label">{label}</span>}
    </div>
  )
}
