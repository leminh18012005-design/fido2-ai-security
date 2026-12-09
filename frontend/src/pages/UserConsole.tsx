import { useEffect, useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { Activity, Bell, History, KeyRound, Laptop, LayoutDashboard, ShieldAlert, ShieldCheck, UserCircle } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { AppShell, type NavItem } from '../components/AppShell'
import { DataTable } from '../components/DataTable'
import { LockdownModal } from '../components/LockdownModal'
import { ProfileEditor } from '../components/ProfileEditor'
import { Button, Card, EmptyState, KpiCard, Modal, RiskGauge, Skeleton, Tabs } from '../components/ui'
import { NotificationCenterPage } from '../NotificationCenter'
import { errorMessage, formatRelativeTime } from '../utils/security'
import { useToast } from '../context/ToastContext'

export function UserConsole({
  path,
  onNavigate,
  onSignOut,
  requiresPasswordSetup,
  onPasswordSetupComplete,
}: {
  path: string
  onNavigate: (path: string) => void
  onSignOut: () => Promise<void>
  requiresPasswordSetup: boolean
  onPasswordSetupComplete: () => void
}) {
  const { t, i18n } = useTranslation()
  const { pushToast } = useToast()
  const [data, setData] = useState<Record<string, unknown>[]>([])
  const [devices, setDevices] = useState<Record<string, unknown>[]>([])
  const [summary, setSummary] = useState<Record<string, unknown> | null>(null)
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [history, setHistory] = useState<Record<string, unknown>[]>([])
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [securityOverview, setSecurityOverview] = useState<Record<string, any> | null>(null)
  const [lockdownTarget, setLockdownTarget] = useState<{ id?: string; name?: string } | null>(null)
  const [renameTarget, setRenameTarget] = useState<{ kind: 'passkey' | 'device'; id: string; name: string } | null>(null)
  const [renameValue, setRenameValue] = useState('')
  const [credTab, setCredTab] = useState<'passkeys' | 'devices'>(path === '/devices' ? 'devices' : 'passkeys')
  const [secTab, setSecTab] = useState<'history' | 'alerts'>(path === '/alerts' ? 'alerts' : 'history')

  useEffect(() => {
    if (path === '/devices') setCredTab('devices')
    else if (path === '/passkeys') setCredTab('passkeys')
    if (path === '/alerts') setSecTab('alerts')
    else if (path === '/security') setSecTab('history')
  }, [path])

  useEffect(() => {
    let alive = true
    async function load() {
      setLoading(true)
      try {
        const profileResponse = await api.get(path === '/profile' ? '/profile' : '/auth/me')
        if (alive) setProfile(profileResponse.data)
        if (path === '/notifications') {
          // NotificationCenterPage handles its own loading
        } else if (path === '/dashboard') {
          const summaryResponse = await api.get('/dashboard')
          if (alive) setSummary(summaryResponse.data)
        } else if (path === '/passkeys' || path === '/devices') {
          const [passkeyRes, deviceRes] = await Promise.all([api.get('/auth/passkeys'), api.get('/devices')])
          if (alive) {
            setData(passkeyRes.data)
            setDevices(deviceRes.data)
          }
        } else if (path === '/sessions') {
          const response = await api.get('/sessions')
          if (alive) setData(response.data)
        } else if (path === '/security-center') {
          const response = await api.get('/security/overview')
          if (alive) setSecurityOverview(response.data)
        } else if (path === '/security' || path === '/alerts') {
          const [historyResponse, alertResponse] = await Promise.all([api.get('/security/login-history'), api.get('/security/alerts')])
          if (alive) {
            setHistory(historyResponse.data)
            setData(alertResponse.data)
          }
        }
      } catch (error) {
        if (alive) pushToast(errorMessage(error), 'error')
      } finally {
        if (alive) setLoading(false)
      }
    }
    void load()
    return () => {
      alive = false
    }
  }, [path, reload, i18n.language, pushToast])

  async function addPasskey() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/add/options')
      const credential = await startRegistration({ optionsJSON: options.data })
      await api.post('/auth/passkey/add/verify', { user_id: profile?.id, credential })
      pushToast(t('ui.passkeyRegisteredSuccess'), 'success')
      setReload((value) => value + 1)
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function doAction(action: () => Promise<unknown>, success: string) {
    setBusy(true)
    try {
      await action()
      pushToast(success, 'success')
      setReload((value) => value + 1)
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function submitRename(event: React.FormEvent) {
    event.preventDefault()
    if (!renameTarget || !renameValue.trim()) return
    const next = renameValue.trim()
    const target = renameTarget
    setRenameTarget(null)
    if (target.kind === 'passkey') {
      await doAction(() => api.patch(`/auth/passkeys/${target.id}`, { nickname: next }), t('pages.passkeyNameUpdated'))
    } else {
      await doAction(() => api.patch(`/security/devices/${target.id}`, { device_name: next }), t('pages.deviceRenamed'))
    }
  }

  const titleMap: Record<string, string> = {
    '/dashboard': t('nav.dashboard'),
    '/security-center': t('nav.securityCenter'),
    '/passkeys': `${t('nav.passkeys')} & ${t('nav.devices')}`,
    '/devices': `${t('nav.passkeys')} & ${t('nav.devices')}`,
    '/sessions': t('nav.sessions'),
    '/security': t('nav.security'),
    '/alerts': t('nav.security'),
    '/notifications': t('notifications.title'),
    '/profile': t('nav.profile'),
  }

  const navItems: NavItem[] = [
    { path: '/dashboard', label: t('nav.dashboard'), icon: <LayoutDashboard size={17} />, disabled: requiresPasswordSetup },
    { path: '/security-center', label: t('nav.securityCenter'), icon: <ShieldCheck size={17} />, disabled: requiresPasswordSetup },
    { path: '/passkeys', label: t('nav.passkeys'), icon: <KeyRound size={17} />, disabled: requiresPasswordSetup, matchPaths: ['/devices'] },
    { path: '/sessions', label: t('nav.sessions'), icon: <Activity size={17} />, disabled: requiresPasswordSetup },
    { path: '/security', label: t('nav.security'), icon: <History size={17} />, disabled: requiresPasswordSetup, matchPaths: ['/alerts'] },
    { path: '/notifications', label: t('notifications.title'), icon: <Bell size={17} />, disabled: requiresPasswordSetup },
    { path: '/profile', label: t('nav.profile'), icon: <UserCircle size={17} /> },
  ]

  const headerAction =
    path === '/security-center' ? (
      <Button variant="danger" icon={<ShieldAlert size={15} />} onClick={() => setLockdownTarget({ name: t('pages.entireAccount') })}>
        {t('pages.emergencyLockdown')}
      </Button>
    ) : path === '/passkeys' || path === '/devices' ? (
      <Button variant="primary" icon={<KeyRound size={15} />} onClick={() => void addPasskey()} loading={busy}>
        {t('pages.addPasskey')}
      </Button>
    ) : path === '/sessions' ? (
      <Button variant="danger" onClick={() => void doAction(() => api.post('/sessions/logout-all'), t('pages.logoutAll'))} loading={busy}>
        {t('pages.logoutAll')}
      </Button>
    ) : undefined

  const banner = requiresPasswordSetup ? (
    <div className="password-required-banner" role="alert">
      <strong>{t('pages.passwordRequired')}</strong>
      <Button size="sm" variant="danger" onClick={() => onNavigate('/profile')}>
        {t('pages.setupNow')}
      </Button>
    </div>
  ) : undefined

  const latestAssessment = securityOverview?.recent_risk_assessments?.find((item: Record<string, any>) => item.risk_v2)

  return (
    <AppShell
      path={path}
      title={titleMap[path] ?? t('nav.dashboard')}
      navItems={navItems}
      onNavigate={onNavigate}
      onSignOut={onSignOut}
      headerAction={headerAction}
      banner={banner}
    >
      {loading && path !== '/notifications' && <Skeleton variant="kpi" count={4} />}

      {!loading && path === '/dashboard' && summary && (
        <div className="fg-stack">
          <div className="fg-kpi-grid">
            <KpiCard label={t('nav.passkeys')} value={Number(summary.passkeys ?? 0)} icon={<KeyRound size={17} />} tone="emerald" delay={0} />
            <KpiCard label={t('nav.devices')} value={Number(summary.devices ?? 0)} icon={<Laptop size={17} />} tone="cyan" delay={0.05} />
            <KpiCard label={t('pages.activeSessionsMetric')} value={Number(summary.active_sessions ?? 0)} icon={<Activity size={17} />} tone="violet" delay={0.1} />
            <KpiCard label={t('ui.unreadAlerts')} value={Number(summary.unread_alerts ?? 0)} icon={<Bell size={17} />} tone="amber" delay={0.15} />
          </div>
          <Card>
            <div className="fg-card-title">{t('pages.accountDetails')}</div>
            <div className="profile-row">
              <span>{t('ui.accountUsername')}</span>
              <b>{String(profile?.username ?? '—')}</b>
            </div>
            <div className="profile-row">
              <span>{t('ui.email')}</span>
              <b>{String(profile?.email ?? '—')}</b>
            </div>
            <div className="profile-row">
              <span>{t('ui.lastLogin')}</span>
              <b>{formatRelativeTime(summary.last_successful_login)}</b>
            </div>
          </Card>
        </div>
      )}

      {!loading && path === '/profile' && profile && (
        <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />
      )}

      {!loading && (path === '/passkeys' || path === '/devices') && (
        <div className="fg-stack">
          <Tabs
            items={[
              { id: 'passkeys', label: t('nav.passkeys'), icon: <KeyRound size={14} />, badge: data.length },
              { id: 'devices', label: t('nav.devices'), icon: <Laptop size={14} />, badge: devices.length },
            ]}
            activeId={credTab}
            onChange={(id) => setCredTab(id as 'passkeys' | 'devices')}
          />
          {credTab === 'passkeys' ? (
            <DataTable
              rows={data}
              columns={['nickname', 'device', 'device_type', 'status', 'last_used_at']}
              renderActions={(row) => (
                <>
                  <button
                    className="table-action"
                    onClick={() => {
                      const current = String(row.nickname ?? 'Passkey')
                      setRenameValue(current)
                      setRenameTarget({ kind: 'passkey', id: String(row.id), name: current })
                    }}
                  >
                    {t('pages.rename')}
                  </button>
                  <button
                    className="table-action danger-text"
                    disabled={row.status !== 'active'}
                    onClick={() => void doAction(() => api.delete(`/auth/passkeys/${String(row.id)}`), t('pages.passkeyRevoked'))}
                  >
                    {t('pages.revoke')}
                  </button>
                </>
              )}
            />
          ) : (
            <DataTable
              rows={devices}
              columns={['device_name', 'os', 'browser', 'last_ip', 'last_seen_at', 'login_count']}
              renderActions={(row) => (
                <button
                  className="table-action"
                  onClick={() => {
                    const current = String(row.device_name ?? row.name ?? t('pages.deviceFallback'))
                    setRenameValue(current)
                    setRenameTarget({ kind: 'device', id: String(row.id), name: current })
                  }}
                >
                  {t('pages.rename')}
                </button>
              )}
            />
          )}
        </div>
      )}

      {!loading && path === '/security-center' && securityOverview && (
        <div className="fg-stack">
          <div className="fg-kpi-grid">
            <KpiCard label={t('pages.recognizedDevices')} value={securityOverview.devices.length} icon={<Laptop size={17} />} tone="cyan" />
            <KpiCard label={t('pages.activeSessionsMetric')} value={Number(securityOverview.active_sessions ?? 0)} icon={<Activity size={17} />} tone="emerald" />
            <KpiCard label={t('pages.suspiciousDevices')} value={Number(securityOverview.flagged_devices ?? 0)} icon={<ShieldAlert size={17} />} tone="amber" />
            <KpiCard label={t('pages.riskAssessmentCount')} value={Number(securityOverview.risk_assessment_count ?? 0)} icon={<ShieldCheck size={17} />} tone="violet" />
          </div>
          <Card>
            {latestAssessment ? (
              <div className="fg-center-row">
                <RiskGauge
                  score={latestAssessment.risk_v2?.score_available ? Number(latestAssessment.score) : null}
                  max={Number(latestAssessment.risk_v2?.score_max ?? 100)}
                  level={String(latestAssessment.level)}
                  label={t(`pages.riskDecision_${String(latestAssessment.decision ?? 'ALLOW').toUpperCase()}`)}
                />
              </div>
            ) : (
              <EmptyState title={t('pages.noData')} />
            )}
          </Card>
          {securityOverview.devices.length === 0 ? (
            <EmptyState title={t('pages.noDevices')} />
          ) : (
            <div className="security-device-grid">
              {securityOverview.devices.map((device: Record<string, any>) => (
                <Card key={String(device.id)} hover>
                  <div className="security-device-heading">
                    <h2>{device.name || t('pages.deviceFallback')}</h2>
                    <div className="security-action-row">
                      <button
                        className="table-action"
                        onClick={() => {
                          const current = device.name || t('pages.deviceFallback')
                          setRenameValue(current)
                          setRenameTarget({ kind: 'device', id: String(device.id), name: current })
                        }}
                      >
                        {t('pages.renameDevice')}
                      </button>
                      <button className="table-action danger-text" onClick={() => setLockdownTarget({ id: device.id, name: device.name || t('pages.deviceFallback') })}>
                        {t('pages.emergencyLockdown')}
                      </button>
                    </div>
                  </div>
                </Card>
              ))}
            </div>
          )}
          {lockdownTarget && (
            <LockdownModal
              device={lockdownTarget}
              onClose={() => setLockdownTarget(null)}
              onComplete={(reauth) => {
                setLockdownTarget(null)
                if (reauth) {
                  sessionStorage.removeItem('session_token')
                  sessionStorage.removeItem('session_id')
                  window.location.href = '/login'
                } else {
                  setReload((v) => v + 1)
                }
              }}
            />
          )}
        </div>
      )}

      {!loading && path === '/sessions' && (
        <DataTable
          rows={data}
          columns={['ip_address', 'risk_level', 'last_active_at', 'active', 'current']}
          renderActions={(row) => (
            <button className="table-action danger-text" disabled={!row.active} onClick={() => void doAction(() => api.delete(`/sessions/${String(row.id)}`), t('ui.sessionRevoked'))}>
              {t('pages.revoke')}
            </button>
          )}
        />
      )}

      {!loading && (path === '/security' || path === '/alerts') && (
        <div className="fg-stack">
          <Tabs
            items={[
              { id: 'history', label: t('ui.loginHistory'), icon: <History size={14} />, badge: history.length },
              { id: 'alerts', label: t('ui.securityAlerts'), icon: <Bell size={14} />, badge: data.length },
            ]}
            activeId={secTab}
            onChange={(id) => setSecTab(id as 'history' | 'alerts')}
          />
          {secTab === 'history' ? (
            <DataTable rows={history} columns={['created_at', 'ip_address', 'city', 'method', 'status', 'score', 'risk_level', 'decision']} userLoginHistory />
          ) : (
            <DataTable
              rows={data}
              columns={['type', 'severity', 'message', 'created_at', 'is_read']}
              renderActions={(row) =>
                row.is_read ? null : (
                  <button className="table-action" onClick={() => void doAction(() => api.patch(`/security/alerts/${String(row.id)}/read`), t('ui.alertRead'))}>
                    {t('ui.markRead')}
                  </button>
                )
              }
            />
          )}
        </div>
      )}

      {path === '/notifications' && <NotificationCenterPage admin={false} />}

      <Modal open={Boolean(renameTarget)} onClose={() => setRenameTarget(null)} title={t('pages.rename')} maxWidth={400}>
        <form className="fg-form-stack" onSubmit={(e) => void submitRename(e)}>
          <label className="fg-field">
            <span>{renameTarget?.kind === 'passkey' ? t('pages.passkeyNamePrompt') : t('pages.deviceNamePrompt')}</span>
            <input value={renameValue} onChange={(e) => setRenameValue(e.target.value)} maxLength={100} required autoFocus />
          </label>
          <div className="fg-modal-actions">
            <Button variant="ghost" onClick={() => setRenameTarget(null)}>
              {t('common.cancel')}
            </Button>
            <Button type="submit" variant="primary" loading={busy} disabled={!renameValue.trim()}>
              {t('common.save')}
            </Button>
          </div>
        </form>
      </Modal>
    </AppShell>
  )
}
