import { useMemo, useState } from 'react'
import { motion, useReducedMotion } from 'framer-motion'
import { Activity, Bell, CheckCircle2, KeyRound, Laptop, LogOut, ShieldAlert, ShieldCheck } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip as ChartTooltip, XAxis, YAxis } from 'recharts'
import { api } from '../../api'
import { GeminiAssessmentExplanation } from '../../components/GeminiAssessmentExplanation'
import { Badge, Button, Card, EmptyState, KpiCard, RiskGauge, Skeleton, Tooltip } from '../../components/ui'
import { formatRelativeTime, normalizeRiskTone, readLoginRiskData } from '../../utils/security'

type UserDashboardPageProps = {
  loading: boolean
  busy: boolean
  summary: Record<string, unknown> | null
  profile: Record<string, unknown> | null
  history: Record<string, unknown>[]
  latestAssessment?: Record<string, any> | null
  onNavigate: (path: string) => void
  onAddPasskey: () => Promise<void>
  onLockdown: () => void
  onLogoutAll: () => Promise<void>
}

function AvatarCircle({ name, avatarUrl }: { name: string; avatarUrl?: unknown }) {
  const [imgFailed, setImgFailed] = useState(false)
  const apiBaseUrl = (api.defaults.baseURL ?? '').replace(/\/$/, '')
  const initials = name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((p) => p[0]?.toUpperCase() ?? '')
    .join('') || 'FG'

  if (typeof avatarUrl === 'string' && avatarUrl && !imgFailed) {
    return (
      <img
        src={`${apiBaseUrl}${avatarUrl}`}
        alt={name}
        className="fg-avatar-img"
        onError={() => setImgFailed(true)}
      />
    )
  }
  return <span className="fg-avatar-fallback">{initials}</span>
}

export function UserDashboardPage({
  loading,
  busy,
  summary,
  profile,
  history,
  latestAssessment,
  onNavigate,
  onAddPasskey,
  onLockdown,
  onLogoutAll,
}: UserDashboardPageProps) {
  const { t, i18n } = useTranslation()
  const reduced = useReducedMotion()

  const chartSeries = useMemo(() => {
    if (!history.length) return []
    const locale = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'
    const buckets: { key: string; name: string; success: number; failed: number }[] = []
    const now = new Date()
    for (let i = 6; i >= 0; i -= 1) {
      const d = new Date(now)
      d.setDate(now.getDate() - i)
      const key = d.toISOString().slice(0, 10)
      const label = new Intl.DateTimeFormat(locale, { weekday: 'short' }).format(d)
      buckets.push({ key, name: label, success: 0, failed: 0 })
    }
    const map = new Map(buckets.map((b) => [b.key, b]))
    for (const row of history) {
      const raw = typeof row.created_at === 'string' ? row.created_at.slice(0, 10) : ''
      const bucket = map.get(raw)
      if (!bucket) continue
      if (String(row.status).toLowerCase() === 'success') bucket.success += 1
      else bucket.failed += 1
    }
    return buckets
  }, [history, i18n.resolvedLanguage])

  if (loading || !summary) {
    return (
      <div className="fg-stack">
        <Skeleton variant="card" count={1} />
        <Skeleton variant="kpi" count={4} />
        <Skeleton variant="chart" count={2} />
      </div>
    )
  }

  const loginRisk = readLoginRiskData()
  const scoreAvailable = latestAssessment ? Boolean(latestAssessment.risk_v2?.score_available) : Boolean(loginRisk?.risk_v2?.score_available)
  const riskScore = latestAssessment
    ? scoreAvailable
      ? Number(latestAssessment.score ?? 0)
      : null
    : scoreAvailable
      ? Number(loginRisk?.score ?? 0)
      : null
  const riskMax = Number(latestAssessment?.risk_v2?.score_max ?? loginRisk?.risk_v2?.score_max ?? 100)
  const riskLevel = String(latestAssessment?.level ?? loginRisk?.risk_level ?? 'LOW')
  const riskDecision = String(latestAssessment?.decision ?? loginRisk?.action ?? 'ALLOW').toUpperCase()
  const hasRisk = Boolean(latestAssessment || loginRisk)

  const displayName = String(profile?.display_name ?? profile?.username ?? 'User')
  const accountStatus = String(profile?.status ?? 'active').toLowerCase()

  return (
    <div className="fg-stack">
      {/* Greeting Banner */}
      <motion.section
        className="fg-dash-banner"
        initial={reduced ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.28, ease: 'easeOut' }}
      >
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-dash-banner-bg" />
        <div className="fg-dash-banner-glow" aria-hidden="true" />
        <div className="fg-dash-banner-inner">
          <div className="fg-dash-user">
            <AvatarCircle name={displayName} avatarUrl={profile?.avatar_url} />
            <div>
              <span className="fg-dash-hello">{t('dash.hello')}</span>
              <h2>{displayName}</h2>
            </div>
          </div>
          <Badge tone={normalizeRiskTone(riskLevel)} icon={<ShieldCheck size={14} />}>
            {t(`pages.riskLevel_${riskLevel.toLowerCase()}`, { defaultValue: riskLevel })}
          </Badge>
        </div>
      </motion.section>

      {/* Row 1: 4 Interactive KPI Cards */}
      <div className="fg-kpi-grid">
        <KpiCard label={t('nav.passkeys')} value={Number(summary.passkeys ?? 0)} icon={<KeyRound size={18} />} tone="emerald" delay={0} onClick={() => onNavigate('/passkeys')} />
        <KpiCard label={t('nav.devices')} value={Number(summary.devices ?? 0)} icon={<Laptop size={18} />} tone="cyan" delay={0.05} onClick={() => onNavigate('/devices')} />
        <KpiCard label={t('nav.sessions')} value={Number(summary.active_sessions ?? 0)} icon={<Activity size={18} />} tone="violet" delay={0.1} onClick={() => onNavigate('/sessions')} />
        <KpiCard label={t('dash.alerts')} value={Number(summary.unread_alerts ?? 0)} icon={<Bell size={18} />} tone="amber" delay={0.15} onClick={() => onNavigate('/notifications')} />
      </div>

      {/* Row 2: RiskGauge + 7-Day Login Chart */}
      <div className="fg-dash-mid-grid">
        <Card delay={0.12} className="fg-dash-gauge-card">
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('dash.latestRisk')}</span>
            <Tooltip text={t('sec.riskTooltip')} />
          </div>
          {hasRisk ? (
            <div className="fg-dash-gauge-body">
              <RiskGauge score={riskScore} max={riskMax} level={riskLevel} size={184} />
              <div className="fg-auth-risk-badges">
                <Badge tone={normalizeRiskTone(riskLevel)}>
                  {t(`pages.riskLevel_${riskLevel.toLowerCase()}`, { defaultValue: riskLevel })}
                </Badge>
                <Badge tone={riskDecision === 'ALLOW' ? 'low' : riskDecision === 'STEP_UP' ? 'guarded' : 'critical'}>
                  {t(`pages.riskDecision_${riskDecision}`, { defaultValue: riskDecision })}
                </Badge>
              </div>
            </div>
          ) : (
            <EmptyState title={t('pages.noData')} />
          )}
        </Card>

        <Card delay={0.18} className="fg-dash-chart-card">
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('dash.login7d')}</span>
          </div>
          {chartSeries.length ? (
            <div className="fg-dash-chart-wrap">
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={chartSeries} margin={{ top: 8, right: 8, left: -24, bottom: 0 }}>
                  <defs>
                    <linearGradient id="fgSuccessGrad" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="0%" stopColor="#10b981" stopOpacity={0.42} />
                      <stop offset="100%" stopColor="#10b981" stopOpacity={0.02} />
                    </linearGradient>
                    <linearGradient id="fgFailedGrad" x1="0" y1="0" x2="0" y2="1">
                      <stop offset="0%" stopColor="#ef4444" stopOpacity={0.36} />
                      <stop offset="100%" stopColor="#ef4444" stopOpacity={0.02} />
                    </linearGradient>
                  </defs>
                  <CartesianGrid stroke="var(--fg-border)" vertical={false} />
                  <XAxis dataKey="name" tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
                  <YAxis allowDecimals={false} tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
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
                    dataKey="success"
                    name={t('dash.success')}
                    stroke="#10b981"
                    strokeWidth={2.5}
                    fill="url(#fgSuccessGrad)"
                    animationDuration={reduced ? 0 : 600}
                  />
                  <Area
                    type="monotone"
                    dataKey="failed"
                    name={t('dash.failed')}
                    stroke="#ef4444"
                    strokeWidth={2}
                    fill="url(#fgFailedGrad)"
                    animationDuration={reduced ? 0 : 600}
                  />
                </AreaChart>
              </ResponsiveContainer>
            </div>
          ) : (
            <EmptyState title={t('pages.noData')} />
          )}
        </Card>
      </div>

      {latestAssessment?.risk_v2 && (
        <GeminiAssessmentExplanation
          assessment={latestAssessment.risk_v2}
          score={typeof riskScore === 'number' ? riskScore : null}
          decision={riskDecision}
        />
      )}

      {/* Row 3: Compact Account Summary + 3 Quick Shortcuts */}
      <div className="fg-dash-bottom-grid">
        <Card delay={0.22}>
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('dash.account')}</span>
            <Badge tone={accountStatus === 'active' ? 'low' : 'critical'} icon={<CheckCircle2 size={12} />}>
              {t(`pages.status_${accountStatus}`, { defaultValue: accountStatus })}
            </Badge>
          </div>
          <div className="fg-account-compact">
            <AvatarCircle name={displayName} avatarUrl={profile?.avatar_url} />
            <div className="fg-account-meta">
              <strong>@{String(profile?.username ?? '—')}</strong>
              <span>{String(profile?.email ?? '—')}</span>
              <small>{formatRelativeTime(summary.last_successful_login)}</small>
            </div>
          </div>
        </Card>

        <Card delay={0.26}>
          <div className="fg-card-title">{t('dash.quickActions')}</div>
          <div className="fg-shortcut-grid">
            <Button variant="secondary" size="lg" loading={busy} icon={<KeyRound size={17} />} onClick={() => void onAddPasskey()}>
              {t('dash.addPasskey')}
            </Button>
            <Button variant="danger" size="lg" disabled={busy} icon={<ShieldAlert size={17} />} onClick={onLockdown}>
              {t('dash.lockdown')}
            </Button>
            <Button variant="secondary" size="lg" loading={busy} icon={<LogOut size={17} />} onClick={() => void onLogoutAll()}>
              {t('dash.logoutAll')}
            </Button>
          </div>
        </Card>
      </div>
    </div>
  )
}
