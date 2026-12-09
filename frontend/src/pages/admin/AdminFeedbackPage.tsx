import { motion, useReducedMotion } from 'framer-motion'
import { Check, Eye, X } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Badge, Card, Drawer, EmptyState, Skeleton } from '../../components/ui'
import { GeminiAssessmentExplanation } from '../../components/GeminiAssessmentExplanation'
import { formatRelativeTime, normalizeRiskTone } from '../../utils/security'

type AdminFeedbackPageProps = {
  loading: boolean
  busy: boolean
  rows: Record<string, unknown>[]
  onLabel: (id: string, label: 'legitimate' | 'fraud') => Promise<void>
}

export function AdminFeedbackPage({ loading, busy, rows, onLabel }: AdminFeedbackPageProps) {
  const { t } = useTranslation()
  const reduced = useReducedMotion()
  const [selected, setSelected] = useState<Record<string, unknown> | null>(null)

  if (loading) {
    return (
      <div className="fg-stack">
        <Skeleton variant="card" count={1} />
        <Skeleton variant="row" count={5} />
      </div>
    )
  }

  const legitCount = rows.filter((r) => String(r.decision ?? '').toUpperCase() === 'ALLOW').length
  const fraudCount = Math.max(0, rows.length - legitCount)
  const total = rows.length || 1
  const legitPct = Math.round((legitCount / total) * 100)

  return (
    <div className="fg-stack">
      <Card>
        <div className="fg-feedback-bar-head">
          <span className="fg-badge fg-badge-low">
            <Check size={12} /> {t('pages.legitimate')}: {legitCount}
          </span>
          <span className="fg-badge fg-badge-critical">
            <X size={12} /> {t('pages.fraud')}: {fraudCount}
          </span>
        </div>
        <div className="fg-feedback-track">
          <motion.div
            className="fg-feedback-fill"
            initial={reduced ? { width: `${legitPct}%` } : { width: 0 }}
            animate={{ width: `${legitPct}%` }}
            transition={{ duration: 0.45, ease: 'easeOut' }}
          />
        </div>
      </Card>

      {rows.length === 0 ? (
        <EmptyState title={t('pages.noData')} />
      ) : (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th>{t('pages.column_username')}</th>
                <th>{t('pages.column_risk_level')}</th>
                <th>{t('pages.column_decision')}</th>
                <th>{t('sec.score')}</th>
                <th>{t('sec.time')}</th>
                <th>{t('pages.tableActions')}</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => {
                const id = String(row.id)
                const level = String(row.risk_level ?? 'LOW')
                const decision = String(row.decision ?? 'ALLOW').toUpperCase()
                return (
                  <tr key={id}>
                    <td>
                      <strong>{String(row.username ?? '—')}</strong>
                    </td>
                    <td>
                      <Badge tone={normalizeRiskTone(level)}>{t(`pages.riskLevel_${level.toLowerCase()}`, { defaultValue: level })}</Badge>
                    </td>
                    <td>
                      <Badge tone={decision === 'ALLOW' ? 'low' : decision === 'STEP_UP' ? 'guarded' : 'critical'}>
                        {t(`pages.riskDecision_${decision}`, { defaultValue: decision })}
                      </Badge>
                    </td>
                    <td>{row.score_available ? Math.round(Number(row.score ?? 0)) : '—'}</td>
                    <td>{formatRelativeTime(row.created_at)}</td>
                    <td>
                      <div className="fg-feedback-actions">
                        <button
                          type="button"
                          className="fg-icon-action"
                          title={t('pages.viewGeminiAssessment')}
                          aria-label={t('pages.viewGeminiAssessment')}
                          onClick={() => setSelected(row)}
                        >
                          <Eye size={14} />
                        </button>
                        <button
                          type="button"
                          className="fg-icon-action fg-icon-action-ok"
                          disabled={busy}
                          title={t('pages.legitimate')}
                          aria-label={t('pages.legitimate')}
                          onClick={() => void onLabel(id, 'legitimate')}
                        >
                          <Check size={14} />
                        </button>
                        <button
                          type="button"
                          className="fg-icon-action fg-icon-action-bad"
                          disabled={busy}
                          title={t('pages.fraud')}
                          aria-label={t('pages.fraud')}
                          onClick={() => void onLabel(id, 'fraud')}
                        >
                          <X size={14} />
                        </button>
                      </div>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      )}

      <Drawer open={Boolean(selected)} onClose={() => setSelected(null)} title={t('pages.viewGeminiAssessment')}>
        {selected && (
          <GeminiAssessmentExplanation
            assessment={(selected.risk_engine_v2 as Record<string, any> | undefined) ?? null}
            score={typeof selected.score === 'number' ? selected.score : null}
            decision={typeof selected.decision === 'string' ? selected.decision : null}
            compact
          />
        )}
      </Drawer>
    </div>
  )
}
