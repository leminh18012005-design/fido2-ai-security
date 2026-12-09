import { useMemo } from 'react'
import { useReducedMotion } from 'framer-motion'
import { useTranslation } from 'react-i18next'
import { Bar, BarChart, CartesianGrid, Legend, ResponsiveContainer, Tooltip as ChartTooltip, XAxis, YAxis } from 'recharts'
import { Badge, Card, EmptyState, Skeleton } from '../../components/ui'
import { formatRelativeTime, normalizeRiskTone } from '../../utils/security'

type UserSecurityHistoryPageProps = {
  loading: boolean
  history: Record<string, unknown>[]
}

export function UserSecurityHistoryPage({ loading, history }: UserSecurityHistoryPageProps) {
  const { t, i18n } = useTranslation()
  const reduced = useReducedMotion()

  const chartData = useMemo(() => {
    if (!history.length) return []
    const locale = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'
    const byDay = new Map<string, { name: string; success: number; failed: number; blocked: number }>()
    for (const row of history) {
      const rawDate = typeof row.created_at === 'string' ? row.created_at : ''
      const dateObj = new Date(rawDate)
      if (Number.isNaN(dateObj.getTime())) continue
      const key = rawDate.slice(0, 10)
      const label = new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric' }).format(dateObj)
      const entry = byDay.get(key) ?? { name: label, success: 0, failed: 0, blocked: 0 }
      const decision = String(row.decision ?? '').toUpperCase()
      const status = String(row.status ?? '').toLowerCase()
      if (decision === 'BLOCK') entry.blocked += 1
      else if (status === 'success') entry.success += 1
      else entry.failed += 1
      byDay.set(key, entry)
    }
    return Array.from(byDay.entries())
      .sort(([a], [b]) => a.localeCompare(b))
      .slice(-10)
      .map(([, val]) => val)
  }, [history, i18n.resolvedLanguage])

  if (loading) {
    return (
      <div className="fg-stack">
        <Skeleton variant="chart" count={1} />
        <Skeleton variant="row" count={4} />
      </div>
    )
  }

  return (
    <div className="fg-stack">
      <Card>
        <div className="fg-card-title">{t('ui.loginActivity')}</div>
        {chartData.length ? (
          <div className="fg-dash-chart-wrap">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={chartData} margin={{ top: 8, right: 8, left: -24, bottom: 0 }}>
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
                <Legend />
                <Bar dataKey="success" stackId="a" name={t('dash.success')} fill="#10b981" radius={[0, 0, 0, 0]} animationDuration={reduced ? 0 : 500} />
                <Bar dataKey="failed" stackId="a" name={t('dash.failed')} fill="#f97316" radius={[0, 0, 0, 0]} animationDuration={reduced ? 0 : 500} />
                <Bar dataKey="blocked" stackId="a" name={t('dash.blocked')} fill="#ef4444" radius={[6, 6, 0, 0]} animationDuration={reduced ? 0 : 500} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        ) : (
          <EmptyState title={t('pages.noData')} />
        )}
      </Card>

      {history.length === 0 ? (
        <EmptyState title={t('pages.noData')} />
      ) : (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th>{t('sec.time')}</th>
                <th>{t('sec.ipLocation')}</th>
                <th>{t('pages.column_method')}</th>
                <th>{t('sec.score')}</th>
                <th>{t('pages.column_status')}</th>
              </tr>
            </thead>
            <tbody>
              {history.map((row, idx) => {
                const riskLevel = String(row.risk_level ?? 'LOW')
                const scoreText = row.score_available === true && typeof row.score === 'number' ? Math.round(row.score) : '—'
                const status = String(row.status ?? '').toLowerCase()
                const ipLoc = [row.ip_address, row.city].filter(Boolean).join(' · ') || '—'
                return (
                  <tr key={String(row.id ?? idx)}>
                    <td>{formatRelativeTime(row.created_at)}</td>
                    <td>{ipLoc}</td>
                    <td>{String(row.method ?? '—')}</td>
                    <td>
                      <span className="fg-score-cell">
                        <strong>{scoreText}</strong>
                        <Badge tone={normalizeRiskTone(riskLevel)}>
                          {t(`pages.riskLevel_${riskLevel.toLowerCase()}`, { defaultValue: riskLevel })}
                        </Badge>
                      </span>
                    </td>
                    <td>
                      <Badge tone={status === 'success' ? 'low' : 'critical'}>
                        {t(`pages.status_${status}`, { defaultValue: String(row.status ?? '—') })}
                      </Badge>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}
