import { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { ShieldAlert, ShieldCheck } from 'lucide-react'
import type { RiskResult } from '../types'
import { normalizeRiskTone } from '../utils/security'
import { Badge, RiskGauge } from './ui'

export function HeaderRiskBadge({ riskData }: { riskData: RiskResult | null }) {
  const { t } = useTranslation()
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (!open) return
    const onPointerDown = (event: PointerEvent) => {
      if (!rootRef.current?.contains(event.target as Node)) setOpen(false)
    }
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false)
    }
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => {
      document.removeEventListener('pointerdown', onPointerDown)
      document.removeEventListener('keydown', onKeyDown)
    }
  }, [open])

  if (!riskData) return null

  const tone = normalizeRiskTone(riskData.risk_level)
  const scoreMax = riskData.risk_v2?.score_max ?? 100
  const scoreAvailable = riskData.risk_v2?.score_available === true
  const score = Math.round(Math.min(scoreMax, Math.max(0, riskData.score)))
  const levelLabel = t(`pages.riskLevel_${riskData.risk_level.toLowerCase()}`, { defaultValue: riskData.risk_level })
  const actionLabel =
    riskData.action === 'ALLOW'
      ? t('pages.riskActionAllowed')
      : riskData.action === 'STEP_UP'
        ? t('pages.riskActionStepUp')
        : t('pages.riskActionBlocked')
  const Icon = tone === 'low' ? ShieldCheck : ShieldAlert

  return (
    <div className="header-risk-wrap" ref={rootRef}>
      <button
        type="button"
        className={`fg-risk-pill fg-risk-pill-${tone}`}
        aria-haspopup="dialog"
        aria-expanded={open}
        aria-controls="header-risk-popover"
        onClick={() => setOpen((v) => !v)}
      >
        <Icon size={14} aria-hidden="true" />
        <span className="fg-risk-pill-label">{levelLabel}</span>
        <strong>{scoreAvailable ? score : '—'}</strong>
      </button>

      {open && (
        <section
          className="fg-popover fg-risk-popover"
          id="header-risk-popover"
          role="dialog"
          aria-label={t('pages.loginRiskAssessment')}
        >
          <div className="fg-risk-popover-head">
            <span>{t('pages.riskBadge')}</span>
            <Badge tone={tone}>{levelLabel}</Badge>
          </div>
          <div className="fg-risk-popover-gauge">
            <RiskGauge score={scoreAvailable ? score : null} max={scoreMax} level={riskData.risk_level} label={actionLabel} size={148} />
          </div>
          {scoreAvailable && riskData.risk_v2 && (
            <div className="fg-risk-mini-bars">
              {Object.entries(riskData.risk_v2.category_scores)
                .filter(([cat]) => ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'].includes(cat.toUpperCase()))
                .map(([cat, value]) => {
                  const max = value.max_score ?? value.max ?? 20
                  const pct = max > 0 ? Math.min(100, (value.score / max) * 100) : 0
                  return (
                    <div key={cat} className="fg-mini-bar-row">
                      <span>{t(`pages.riskCategory_${cat.toUpperCase()}`)}</span>
                      <div className="fg-mini-bar-track">
                        <span style={{ width: `${pct}%` }} />
                      </div>
                      <b>
                        {value.score}/{max}
                      </b>
                    </div>
                  )
                })}
            </div>
          )}
        </section>
      )}
    </div>
  )
}
