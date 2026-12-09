import { useMemo, useState } from 'react'
import { motion, useReducedMotion } from 'framer-motion'
import { Activity, Bell, ShieldAlert, ShieldCheck, Users, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Area, AreaChart, CartesianGrid, Cell, Legend, Pie, PieChart, ResponsiveContainer, Tooltip as ChartTooltip, XAxis, YAxis } from 'recharts'
import { Badge, Button, Card, Drawer, EmptyState, KpiCard, Skeleton } from '../../components/ui'
import { GeminiAssessmentExplanation } from '../../components/GeminiAssessmentExplanation'
import { formatRelativeTime, normalizeRiskTone } from '../../utils/security'

type AdminDashboardPageProps = {
  loading: boolean
  dashboard: Record<string, unknown> | null
  profile: Record<string, unknown> | null
  unreadAlertsCount: number
}

const RISK_COLORS: Record<string, string> = {
  LOW: '#10b981',
  GUARDED: '#eab308',
  HIGH: '#f97316',
  CRITICAL: '#ef4444',
}

const DEVICE_COLORS = ['#10b981', '#ef4444']

export function AdminDashboardPage({ loading, dashboard, profile, unreadAlertsCount }: AdminDashboardPageProps) {
  const { t, i18n } = useTranslation()
  const reduced = useReducedMotion()
  const [selectedRisk, setSelectedRisk] = useState<'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL' | null>(null)
  const [drawerRow, setDrawerRow] = useState<Record<string, unknown> | null>(null)

  const recentLogins = (dashboard?.recent_logins as Record<string, unknown>[] | undefined) ?? []
  const riskCounts = (dashboard?.risk_distribution as Record<string, unknown> | undefined) ?? {}
  const userCounts = (dashboard?.users as Record<string, unknown> | undefined) ?? {}

  const riskPie = useMemo(
    () =>
      (['LOW', 'GUARDED', 'HIGH', 'CRITICAL'] as const)
        .map((level) => ({
          key: level,
          name: t(`pages.riskLevel_${level.toLowerCase()}`, { defaultValue: level }),
          value: Number(riskCounts[level] ?? 0),
          color: RISK_COLORS[level],
        }))
        .filter((item) => item.value > 0),
    [riskCounts, t],
  )

  const loginArea = useMemo(() => {
    if (!recentLogins.length) return []
    const locale = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'
    const buckets: { key: string; name: string; success: number; failed: number; blocked: number }[] = []
    const now = new Date()
    for (let i = 6; i >= 0; i -= 1) {
      const d = new Date(now)
      d.setDate(now.getDate() - i)
      buckets.push({
        key: d.toISOString().slice(0, 10),
        name: new Intl.DateTimeFormat(locale, { weekday: 'short' }).format(d),
        success: 0,
        failed: 0,
        blocked: 0,
      })
    }
    const map = new Map(buckets.map((b) => [b.key, b]))
    for (const row of recentLogins) {
      const key = typeof row.created_at === 'string' ? row.created_at.slice(0, 10) : ''
      const bucket = map.get(key)
      if (!bucket) continue
      const status = String(row.status ?? '').toLowerCase()
      const decision = String(row.decision ?? '').toUpperCase()
      if (status === 'blocked' || decision === 'BLOCK') bucket.blocked += 1
      else if (status === 'success') bucket.success += 1
      else bucket.failed += 1
    }
    return buckets
  }, [recentLogins, i18n.resolvedLanguage])

  const statePie = useMemo(
    () =>
      [
        { name: t('pages.activeUsers'), value: Number(userCounts.active ?? 0) },
        { name: t('pages.lockedUsers'), value: Number(userCounts.locked ?? 0) },
      ].filter((item) => item.value > 0),
    [userCounts, t],
  )

  const filteredLogins = useMemo(() => {
    const base = selectedRisk
      ? recentLogins.filter((row) => String(row.risk_level ?? '').toUpperCase() === selectedRisk)
      : [...recentLogins].sort((a, b) => {
          const anomA = String(a.status).toLowerCase() !== 'success' || String(a.decision).toUpperCase() !== 'ALLOW' ? 0 : 1
          const anomB = String(b.status).toLowerCase() !== 'success' || String(b.decision).toUpperCase() !== 'ALLOW' ? 0 : 1
          return anomA - anomB
        })
    return base.slice(0, 5)
  }, [recentLogins, selectedRisk])

  if (loading || !dashboard) {
    return (
      <div className="fg-stack">
        <Skeleton variant="card" count={1} />
        <Skeleton variant="kpi" count={4} />
        <Skeleton variant="chart" count={2} />
      </div>
    )
  }

  const displayName = String(profile?.display_name ?? profile?.username ?? 'Admin')
  const blockedStepUp = Number(dashboard.blocked_logins ?? 0) + Number(dashboard.step_up_events ?? 0)
  const tooltipStyle = {
    background: 'var(--fg-surface-solid)',
    border: '1px solid var(--fg-border)',
    borderRadius: 12,
    color: 'var(--fg-ink)',
  }

  return (
    <div className="fg-stack">
      {/* Banner */}
      <motion.section
        className="fg-dash-banner"
        initial={reduced ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.26 }}
      >
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-dash-banner-bg" />
        <div className="fg-dash-banner-glow" aria-hidden="true" />
        <div className="fg-dash-banner-inner">
          <div className="fg-dash-user">
            <span className="fg-avatar-fallback">{displayName.slice(0, 2).toUpperCase()}</span>
            <div>
              <span className="fg-dash-hello">{t('nav.admin')}</span>
              <h2>{displayName}</h2>
            </div>
          </div>
          <Badge tone="violet" icon={<ShieldCheck size={14} />}>
            {t('nav.admin')}
          </Badge>
        </div>
      </motion.section>

      {/* Row 1: 4 KPI Cards */}
      <div className="fg-kpi-grid">
        <KpiCard label={t('pages.totalUsers')} value={Number(userCounts.total ?? 0)} icon={<Users size={18} />} tone="blue" delay={0} />
        <KpiCard label={t('ui.activeSessions')} value={Number(dashboard.active_sessions ?? 0)} icon={<Activity size={18} />} tone="emerald" delay={0.05} />
        <KpiCard label={t('adm.blockStepUp')} value={blockedStepUp} icon={<ShieldAlert size={18} />} tone="rose" delay={0.1} />
        <KpiCard label={t('dash.alerts')} value={unreadAlertsCount} icon={<Bell size={18} />} tone="amber" delay={0.15} />
      </div>

      {/* Row 2: 3 Interactive Recharts */}
      <div className="fg-admin-chart-grid">
        <Card delay={0.1} className="analytics-card">
          <div className="fg-card-head-row">
            <span className="fg-card-title">{t('ui.riskDistribution')}</span>
            {selectedRisk && (
              <Button size="sm" variant="ghost" icon={<X size={13} />} onClick={() => setSelectedRisk(null)}>
                {t('adm.clearFilter')}
              </Button>
            )}
          </div>
          {riskPie.length ? (
            <div className="analytics-plot">
              <ResponsiveContainer width="100%" height="100%">
                <PieChart>
                  <Pie
                    data={riskPie}
                    dataKey="value"
                    nameKey="name"
                    innerRadius="54%"
                    outerRadius="78%"
                    paddingAngle={4}
                    animationDuration={reduced ? 0 : 450}
                    onClick={(entry) => {
                      const key = entry?.key as 'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL' | undefined
                      if (key) setSelectedRisk((curr) => (curr === key ? null : key))
                    }}
                    style={{ cursor: 'pointer' }}
                  >
                    {riskPie.map((entry) => (
                      <Cell
                        key={entry.key}
                        fill={entry.color}
                        opacity={!selectedRisk || selectedRisk === entry.key ? 1 : 0.35}
                      />
                    ))}
                  </Pie>
                  <ChartTooltip contentStyle={tooltipStyle} />
                  <Legend />
                </PieChart>
              </ResponsiveContainer>
            </div>
          ) : (
            <EmptyState title={t('ui.noData')} />
          )}
        </Card>

        <Card delay={0.15} className="analytics-card">
          <div className="fg-card-title">{t('dash.login7d')}</div>
          {loginArea.length ? (
            <div className="analytics-plot">
              <ResponsiveContainer width="100%" height="100%">
                <AreaChart data={loginArea} margin={{ top: 8, right: 8, left: -24, bottom: 0 }}>
                  <CartesianGrid stroke="var(--fg-border)" vertical={false} />
                  <XAxis dataKey="name" tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
                  <YAxis allowDecimals={false} tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} axisLine={false} tickLine={false} />
                  <ChartTooltip contentStyle={tooltipStyle} />
                  <Legend />
                  <Area type="monotone" dataKey="success" name={t('dash.success')} stroke="#10b981" fill="#10b981" fillOpacity={0.18} animationDuration={reduced ? 0 : 500} />
                  <Area type="monotone" dataKey="failed" name={t('dash.failed')} stroke="#f97316" fill="#f97316" fillOpacity={0.14} animationDuration={reduced ? 0 : 500} />
                  <Area type="monotone" dataKey="blocked" name={t('dash.blocked')} stroke="#ef4444" fill="#ef4444" fillOpacity={0.14} animationDuration={reduced ? 0 : 500} />
                </AreaChart>
              </ResponsiveContainer>
            </div>
          ) : (
            <EmptyState title={t('ui.noData')} />
          )}
        </Card>

        <Card delay={0.2} className="analytics-card">
          <div className="fg-card-title">{t('ui.deviceStates')}</div>
          {statePie.length ? (
            <div className="analytics-plot">
              <ResponsiveContainer width="100%" height="100%">
                <PieChart>
                  <Pie data={statePie} dataKey="value" nameKey="name" innerRadius="54%" outerRadius="78%" paddingAngle={4} animationDuration={reduced ? 0 : 450}>
                    {statePie.map((entry, idx) => (
                      <Cell key={entry.name} fill={DEVICE_COLORS[idx % DEVICE_COLORS.length]} />
                    ))}
                  </Pie>
                  <ChartTooltip contentStyle={tooltipStyle} />
                  <Legend />
                </PieChart>
              </ResponsiveContainer>
            </div>
          ) : (
            <EmptyState title={t('ui.noData')} />
          )}
        </Card>
      </div>

      {/* Row 3: Compact 5-Row Recent Anomalies Table */}
      <Card delay={0.22}>
        <div className="fg-card-head-row">
          <span className="fg-card-title">{t('adm.anomalies')}</span>
          {selectedRisk && (
            <Badge tone={normalizeRiskTone(selectedRisk)}>{t(`pages.riskLevel_${selectedRisk.toLowerCase()}`)}</Badge>
          )}
        </div>
        {filteredLogins.length === 0 ? (
          <EmptyState title={t('pages.noData')} />
        ) : (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th>{t('pages.column_username')}</th>
                  <th>{t('pages.column_ip_address')}</th>
                  <th>{t('sec.score')}</th>
                  <th>{t('pages.column_decision')}</th>
                  <th>{t('sec.time')}</th>
                </tr>
              </thead>
              <tbody>
                {filteredLogins.map((row, idx) => {
                  const level = String(row.risk_level ?? 'LOW')
                  const decision = String(row.decision ?? row.status ?? 'ALLOW').toUpperCase()
                  return (
                    <tr key={String(row.id ?? idx)} className="fg-table-row-clickable" onClick={() => setDrawerRow(row)}>
                      <td>
                        <strong>{String(row.username ?? '—')}</strong>
                      </td>
                      <td>{String(row.ip_address ?? '—')}</td>
                      <td>
                        <span className="fg-score-cell">
                          <b>{row.score_available ? Math.round(Number(row.score ?? 0)) : '—'}</b>
                          {row.risk_level ? (
                            <Badge tone={normalizeRiskTone(level)}>{t(`pages.riskLevel_${level.toLowerCase()}`, { defaultValue: level })}</Badge>
                          ) : null}
                        </span>
                      </td>
                      <td>
                        <Badge tone={decision === 'ALLOW' || decision === 'SUCCESS' ? 'low' : decision === 'STEP_UP' ? 'guarded' : 'critical'}>
                          {t(`pages.riskDecision_${decision}`, { defaultValue: decision })}
                        </Badge>
                      </td>
                      <td>{formatRelativeTime(row.created_at)}</td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
      </Card>

      <Drawer open={Boolean(drawerRow)} onClose={() => setDrawerRow(null)} title={t('pages.viewDetails')}>
        {drawerRow && (
          <div className="fg-stack">
            {Boolean(drawerRow.risk_engine_v2) && (
              <GeminiAssessmentExplanation
                assessment={drawerRow.risk_engine_v2 as Record<string, any>}
                score={typeof drawerRow.score === 'number' ? drawerRow.score : null}
                decision={typeof drawerRow.decision === 'string' ? drawerRow.decision : null}
                compact
              />
            )}
            <div className="fg-drawer-kv">
              {Object.entries(drawerRow).filter(([key]) => key !== 'risk_engine_v2').map(([k, v]) => (
                <div key={k} className="fg-drawer-row">
                  <span>{k}</span>
                  <b>{typeof v === 'object' && v !== null ? JSON.stringify(v) : String(v ?? '—')}</b>
                </div>
              ))}
              {!drawerRow.risk_engine_v2 && <p className="fg-muted-copy">{t('pages.geminiExplanationUnavailable')}</p>}
            </div>
          </div>
        )}
      </Drawer>
    </div>
  )
}
