import { useMemo, useState, type ReactNode } from 'react'
import { motion, useReducedMotion } from 'framer-motion'
import { Activity, Check, Globe, KeyRound, Laptop, MapPin, Monitor, Pencil, ShieldAlert, Smartphone, UserCheck, Wifi, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip as ChartTooltip, XAxis, YAxis } from 'recharts'
import { Badge, Card, EmptyState, RiskGauge, Skeleton, Tooltip } from '../../components/ui'
import { GeminiAssessmentExplanation } from '../../components/GeminiAssessmentExplanation'
import { formatRelativeTime, normalizeRiskTone, riskToneColor } from '../../utils/security'

type UserSecurityCenterPageProps = {
  loading: boolean
  busy: boolean
  overview: Record<string, any> | null
  onRenameDevice: (id: string, name: string) => Promise<void>
  onLockdownDevice: (device: { id?: string; name?: string }) => void
}

const FACTOR_ORDER = ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'] as const

const FACTOR_ICON: Record<string, ReactNode> = {
  DEVICE: <Laptop size={15} />,
  NETWORK: <Wifi size={15} />,
  LOCATION: <MapPin size={15} />,
  BEHAVIOR: <Activity size={15} />,
  ACCOUNT: <UserCheck size={15} />,
}

function DeviceKindIcon({ deviceType, os }: { deviceType?: string; os?: string }) {
  const hint = `${deviceType ?? ''} ${os ?? ''}`.toLowerCase()
  if (hint.includes('mobile') || hint.includes('android') || hint.includes('ios') || hint.includes('iphone')) {
    return <Smartphone size={20} />
  }
  if (hint.includes('web') || hint.includes('browser')) {
    return <Globe size={20} />
  }
  if (hint.includes('mac') || hint.includes('windows') || hint.includes('linux')) {
    return <Laptop size={20} />
  }
  return <Monitor size={20} />
}

export function UserSecurityCenterPage({
  loading,
  busy,
  overview,
  onRenameDevice,
  onLockdownDevice,
}: UserSecurityCenterPageProps) {
  const { t, i18n } = useTranslation()
  const reduced = useReducedMotion()
  const [editingId, setEditingId] = useState<string | null>(null)
  const [editingName, setEditingName] = useState('')

  const recentAssessments = (overview?.recent_risk_assessments as Record<string, any>[] | undefined) ?? []
  const latest = recentAssessments.find((item) => item.risk_v2) ?? null
  const devices = (overview?.devices as Record<string, any>[] | undefined) ?? []

  const trendData = useMemo(() => {
    const locale = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'
    return recentAssessments
      .filter((item) => item.risk_v2?.score_available)
      .slice(0, 10)
      .reverse()
      .map((item) => ({
        time: new Intl.DateTimeFormat(locale, { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' }).format(
          new Date(item.created_at),
        ),
        score: Math.round(Number(item.score ?? 0)),
      }))
  }, [recentAssessments, i18n.resolvedLanguage])

  if (loading || !overview) {
    return (
      <div className="fg-stack">
        <Skeleton variant="card" count={2} />
        <Skeleton variant="chart" count={1} />
      </div>
    )
  }

  const v2 = latest?.risk_v2
  const scoreAvailable = Boolean(v2?.score_available)
  const score = scoreAvailable ? Math.round(Number(latest?.score ?? 0)) : null
  const scoreMax = Number(v2?.score_max ?? 100)
  const level = String(latest?.level ?? 'LOW')
  const decision = String(latest?.decision ?? 'ALLOW').toUpperCase()
  const categories = (v2?.category_scores ?? {}) as Record<string, { score?: number; max_score?: number; max?: number }>

  async function saveInlineRename(id: string) {
    const trimmed = editingName.trim()
    if (!trimmed) return
    await onRenameDevice(id, trimmed)
    setEditingId(null)
  }

  return (
    <div className="fg-stack">
      {/* Row 1: Large RiskGauge + 5 Animated Factor Bars */}
      <div className="fg-sec-top-grid">
        <Card delay={0} className="fg-sec-gauge-card">
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('sec.score')}</span>
            <Tooltip text={t('sec.riskTooltip')} />
          </div>
          {latest ? (
            <div className="fg-dash-gauge-body">
              <RiskGauge score={score} max={scoreMax} level={level} size={196} />
              <div className="fg-auth-risk-badges">
                <Badge tone={normalizeRiskTone(level)}>{t(`pages.riskLevel_${level.toLowerCase()}`, { defaultValue: level })}</Badge>
                <Badge tone={decision === 'ALLOW' ? 'low' : decision === 'STEP_UP' ? 'guarded' : 'critical'}>
                  {t(`pages.riskDecision_${decision}`, { defaultValue: decision })}
                </Badge>
              </div>
            </div>
          ) : (
            <EmptyState title={t('pages.noData')} />
          )}
        </Card>

        <Card delay={0.08} className="fg-sec-bars-card">
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('sec.groups')}</span>
            <Tooltip text={t('sec.factorTooltip')} />
          </div>
          <div className="fg-factor-list">
            {FACTOR_ORDER.map((cat, index) => {
              const raw = categories[cat] ?? categories[cat.toLowerCase()]
              const val = Number(raw?.score ?? 0)
              const cap = Number(raw?.max_score ?? raw?.max ?? 25)
              const pct = cap > 0 ? Math.min(100, (val / cap) * 100) : 0
              const tone = pct >= 70 ? 'critical' : pct >= 40 ? 'guarded' : 'low'
              const color = riskToneColor(tone)
              return (
                <div key={cat} className="fg-factor-row">
                  <div className="fg-factor-meta">
                    <span className="fg-factor-label">
                      {FACTOR_ICON[cat]}
                      <span>{t(`pages.riskCategory_${cat}`)}</span>
                    </span>
                    <strong>
                      {val}
                      <small>/{cap}</small>
                    </strong>
                  </div>
                  <div className="fg-factor-track">
                    <motion.div
                      className="fg-factor-fill"
                      style={{ background: color, boxShadow: `0 0 12px ${color}66` }}
                      initial={reduced ? { width: `${pct}%` } : { width: 0 }}
                      animate={{ width: `${pct}%` }}
                      transition={{ duration: 0.45, delay: index * 0.05, ease: 'easeOut' }}
                    />
                  </div>
                </div>
              )
            })}
          </div>
        </Card>
      </div>

      {latest && <GeminiAssessmentExplanation assessment={v2} score={score} decision={decision} />}

      {/* Row 2: Risk Trend Line/Area Chart */}
      <Card delay={0.14}>
        <div className="fg-card-head-row">
          <span className="fg-card-title">{t('sec.trend')}</span>
        </div>
        {trendData.length ? (
          <div className="fg-sec-trend-wrap">
            <ResponsiveContainer width="100%" height="100%">
              <AreaChart data={trendData} margin={{ top: 10, right: 12, left: -24, bottom: 0 }}>
                <defs>
                  <linearGradient id="fgRiskTrendGrad" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="#22d3ee" stopOpacity={0.36} />
                    <stop offset="100%" stopColor="#8b5cf6" stopOpacity={0.02} />
                  </linearGradient>
                </defs>
                <CartesianGrid stroke="var(--fg-border)" vertical={false} />
                <XAxis dataKey="time" tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
                <YAxis domain={[0, scoreMax]} tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
                <ChartTooltip
                  contentStyle={{
                    background: 'var(--fg-surface-solid)',
                    border: '1px solid var(--fg-border)',
                    borderRadius: 12,
                    color: 'var(--fg-ink)',
                  }}
                />
                <Area
                  type="monotone"
                  dataKey="score"
                  name={t('sec.score')}
                  stroke="#22d3ee"
                  strokeWidth={2.5}
                  fill="url(#fgRiskTrendGrad)"
                  animationDuration={reduced ? 0 : 600}
                />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        ) : (
          <EmptyState title={t('pages.noData')} />
        )}
      </Card>

      {/* Row 3: Devices Grid */}
      <div className="fg-sec-devices-head">
        <h2>{t('sec.devices')}</h2>
      </div>
      {devices.length === 0 ? (
        <EmptyState title={t('pages.noDevices')} />
      ) : (
        <div className="fg-device-grid">
          {devices.map((device, idx) => {
            const id = String(device.id)
            const name = String(device.name || t('pages.deviceFallback'))
            const isEditing = editingId === id
            const statusClass = device.inactive ? 'inactive' : device.needs_review ? 'review' : 'active'
            return (
              <Card key={id} hover delay={0.05 * idx} className="fg-device-card">
                <div className="fg-device-top">
                  <span className="fg-device-icon-box">
                    <DeviceKindIcon deviceType={device.device_type} os={device.os} />
                  </span>
                  <div className="fg-device-title-wrap">
                    {isEditing ? (
                      <div className="fg-inline-edit">
                        <input
                          value={editingName}
                          onChange={(e) => setEditingName(e.target.value)}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter') void saveInlineRename(id)
                            if (e.key === 'Escape') setEditingId(null)
                          }}
                          maxLength={100}
                          autoFocus
                        />
                        <button type="button" disabled={busy || !editingName.trim()} onClick={() => void saveInlineRename(id)} aria-label={t('common.save')}>
                          <Check size={14} />
                        </button>
                        <button type="button" onClick={() => setEditingId(null)} aria-label={t('common.cancel')}>
                          <X size={14} />
                        </button>
                      </div>
                    ) : (
                      <div className="fg-device-name-row">
                        <i className={`fg-status-dot fg-dot-${statusClass}`} />
                        <strong>{name}</strong>
                      </div>
                    )}
                    <span className="fg-device-os">{[device.os, device.browser].filter(Boolean).join(' · ') || '—'}</span>
                  </div>
                  <Badge tone={device.recognized ? 'low' : 'guarded'}>
                    {device.recognized ? t('sec.trusted') : t('sec.newDevice')}
                  </Badge>
                </div>

                <div className="fg-device-stats">
                  <span>{formatRelativeTime(device.last_seen_at)}</span>
                  <span>
                    <KeyRound size={12} /> {Number(device.login_count ?? 0)}
                  </span>
                </div>

                <div className="fg-device-actions">
                  <button
                    type="button"
                    className="fg-device-btn"
                    onClick={() => {
                      setEditingId(id)
                      setEditingName(name)
                    }}
                  >
                    <Pencil size={13} />
                    <span>{t('pages.rename')}</span>
                  </button>
                  <button
                    type="button"
                    className="fg-device-btn fg-device-btn-danger"
                    onClick={() => onLockdownDevice({ id, name })}
                  >
                    <ShieldAlert size={13} />
                    <span>{t('dash.lockdown')}</span>
                  </button>
                </div>
              </Card>
            )
          })}
        </div>
      )}
    </div>
  )
}
