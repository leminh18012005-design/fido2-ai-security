import { Activity, Clock3, Globe, Laptop, LogOut, Monitor, Smartphone, Trash2 } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card, EmptyState, KpiCard, Skeleton } from '../../components/ui'
import { formatRelativeTime, normalizeRiskTone } from '../../utils/security'

type UserSessionsPageProps = {
  loading: boolean
  busy: boolean
  sessions: Record<string, unknown>[]
  onRevoke: (id: string) => Promise<void>
  onLogoutAll: () => Promise<void>
}

function summarizeAgent(ua: unknown): { label: string; kind: 'mobile' | 'desktop' } {
  const raw = String(ua ?? '')
  const lower = raw.toLowerCase()
  const browser = lower.includes('edg')
    ? 'Edge'
    : lower.includes('chrome')
      ? 'Chrome'
      : lower.includes('firefox')
        ? 'Firefox'
        : lower.includes('safari')
          ? 'Safari'
          : 'Browser'
  const os = lower.includes('iphone') || lower.includes('ipad')
    ? 'iOS'
    : lower.includes('android')
      ? 'Android'
      : lower.includes('windows')
        ? 'Windows'
        : lower.includes('mac')
          ? 'macOS'
          : lower.includes('linux')
            ? 'Linux'
            : 'Web'
  return {
    label: `${browser} · ${os}`,
    kind: os === 'iOS' || os === 'Android' ? 'mobile' : 'desktop',
  }
}

export function UserSessionsPage({ loading, busy, sessions, onRevoke, onLogoutAll }: UserSessionsPageProps) {
  const { t } = useTranslation()

  if (loading) {
    return (
      <div className="fg-stack">
        <Skeleton variant="kpi" count={2} />
        <Skeleton variant="card" count={3} />
      </div>
    )
  }

  const activeCount = sessions.filter((item) => Boolean(item.active)).length

  return (
    <div className="fg-stack">
      <div className="fg-sessions-top">
        <KpiCard label={t('sec.activeSessions')} value={activeCount} icon={<Activity size={18} />} tone="violet" />
        <Card className="fg-sessions-hero">
          <img src="/images/group-session.webp" alt="" className="fg-sessions-art" />
          <Button variant="danger" size="lg" loading={busy} disabled={activeCount === 0} icon={<LogOut size={16} />} onClick={() => void onLogoutAll()}>
            {t('pages.logoutAll')}
          </Button>
        </Card>
      </div>

      {sessions.length === 0 ? (
        <EmptyState title={t('pages.noData')} />
      ) : (
        <div className="fg-session-list">
          {sessions.map((row, idx) => {
            const id = String(row.id)
            const isCurrent = Boolean(row.current)
            const isActive = Boolean(row.active)
            const riskLevel = String(row.risk_level ?? 'LOW')
            const agent = summarizeAgent(row.user_agent)

            return (
              <Card key={id} hover delay={idx * 0.03} className="fg-session-card">
                <div className="fg-session-left">
                  <span className="fg-device-icon-box">
                    {agent.kind === 'mobile' ? <Smartphone size={19} /> : agent.label.includes('Browser') ? <Globe size={19} /> : <Laptop size={19} />}
                  </span>
                  <div className="fg-session-info">
                    <div className="fg-session-title">
                      <i className={`fg-status-dot ${isActive ? 'fg-dot-active' : 'fg-dot-inactive'}`} />
                      <strong>{agent.label}</strong>
                      {isCurrent && <Badge tone="info">{t('sec.current')}</Badge>}
                    </div>
                    <div className="fg-session-sub">
                      <span>
                        <Monitor size={12} /> {String(row.ip_address ?? '—')}
                      </span>
                      <span>
                        <Clock3 size={12} /> {formatRelativeTime(row.last_active_at ?? row.created_at)}
                      </span>
                    </div>
                  </div>
                </div>

                <div className="fg-session-right">
                  <Badge tone={normalizeRiskTone(riskLevel)}>
                    {t(`pages.riskLevel_${riskLevel.toLowerCase()}`, { defaultValue: riskLevel })}
                  </Badge>
                  <Button variant="danger" size="sm" disabled={!isActive || busy} icon={<Trash2 size={13} />} onClick={() => void onRevoke(id)}>
                    {t('pages.revoke')}
                  </Button>
                </div>
              </Card>
            )
          })}
        </div>
      )}
    </div>
  )
}
