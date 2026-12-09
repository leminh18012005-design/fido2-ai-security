import { useTranslation } from 'react-i18next'
import { Area, AreaChart, Bar, BarChart, CartesianGrid, Cell, Legend, Pie, PieChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import type { DashboardChartData } from '../types'
import { Card, EmptyState, Skeleton } from './ui'

const chartColors = ['#10b981', '#22d3ee', '#8b5cf6', '#eab308', '#ef4444']

export function AnalyticsCharts({
  data,
  loading,
  error,
}: {
  data: DashboardChartData | null
  loading?: boolean
  error?: string
}) {
  const { t } = useTranslation()
  if (loading) return <Skeleton variant="chart" count={2} />
  if (error) return <EmptyState title={error} />
  if (!data) return null

  const tooltipStyle = {
    background: 'var(--fg-surface)',
    border: '1px solid var(--fg-border)',
    borderRadius: 10,
    color: 'var(--fg-ink)',
  }

  const pie = (heading: string, rows: DashboardChartData['risk']) => (
    <Card className="analytics-card">
      <div className="fg-card-title">{heading}</div>
      {rows.length ? (
        <div className="analytics-plot donut">
          <ResponsiveContainer width="100%" height="100%">
            <PieChart>
              <Pie data={rows} dataKey="value" nameKey="name" innerRadius="55%" outerRadius="78%" paddingAngle={3} animationDuration={450}>
                {rows.map((row, index) => (
                  <Cell key={row.name} fill={chartColors[index % chartColors.length]} />
                ))}
              </Pie>
              <Tooltip contentStyle={tooltipStyle} />
              <Legend />
            </PieChart>
          </ResponsiveContainer>
        </div>
      ) : (
        <EmptyState title={t('ui.noData')} />
      )}
    </Card>
  )

  const totals = [
    { name: t('nav.passkeys'), value: data.passkeys },
    { name: t('nav.devices'), value: data.devices },
    { name: t('ui.activeSessions'), value: data.sessions },
    { name: t('ui.unreadAlerts'), value: data.unreadAlerts },
  ].filter((item) => item.value > 0)

  return (
    <div className="analytics-grid">
      {pie(t('ui.riskDistribution'), data.risk)}
      <Card className="analytics-card">
        <div className="fg-card-title">{t('ui.loginActivity')}</div>
        {data.logins.length ? (
          <div className="analytics-plot">
            <ResponsiveContainer width="100%" height="100%">
              <AreaChart data={data.logins}>
                <CartesianGrid stroke="var(--fg-border)" />
                <XAxis dataKey="name" tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} />
                <YAxis allowDecimals={false} tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} />
                <Tooltip contentStyle={tooltipStyle} />
                <Legend />
                <Area dataKey="success" name={t('pages.status_allow')} stroke="#10b981" fill="#10b981" fillOpacity={0.18} animationDuration={450} />
                <Area dataKey="failed" name={t('pages.status_high')} stroke="#ef4444" fill="#ef4444" fillOpacity={0.14} />
                <Area dataKey="blocked" name={t('pages.status_block')} stroke="#eab308" fill="#eab308" fillOpacity={0.12} />
              </AreaChart>
            </ResponsiveContainer>
          </div>
        ) : (
          <EmptyState title={t('ui.noData')} />
        )}
      </Card>
      <Card className="analytics-card">
        <div className="fg-card-title">{t('ui.securityResources')}</div>
        {totals.length ? (
          <div className="analytics-plot">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={totals}>
                <CartesianGrid stroke="var(--fg-border)" vertical={false} />
                <XAxis dataKey="name" tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} />
                <YAxis allowDecimals={false} tick={{ fill: 'var(--fg-muted)', fontSize: 11 }} />
                <Tooltip contentStyle={tooltipStyle} />
                <Bar dataKey="value" name={t('ui.currentTotal')} radius={[6, 6, 0, 0]} animationDuration={450}>
                  {totals.map((row, index) => (
                    <Cell key={row.name} fill={chartColors[index % chartColors.length]} />
                  ))}
                </Bar>
              </BarChart>
            </ResponsiveContainer>
          </div>
        ) : (
          <EmptyState title={t('ui.noData')} />
        )}
      </Card>
      {pie(t('ui.deviceStates'), data.deviceStates)}
    </div>
  )
}
