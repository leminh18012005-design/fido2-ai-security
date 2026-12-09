import { useEffect, useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { Activity, Bell, History, KeyRound, LayoutDashboard, ShieldAlert, ShieldCheck, UserCircle } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { AppShell, type NavItem } from '../components/AppShell'
import { LockdownModal } from '../components/LockdownModal'
import { ProfileEditor } from '../components/ProfileEditor'
import { Button, Skeleton } from '../components/ui'
import { NotificationCenterPage } from '../NotificationCenter'
import { errorMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'
import { UserDashboardPage } from './user/UserDashboardPage'
import { UserSecurityCenterPage } from './user/UserSecurityCenterPage'
import { UserPasskeysDevicesPage } from './user/UserPasskeysDevicesPage'
import { UserSessionsPage } from './user/UserSessionsPage'
import { UserSecurityHistoryPage } from './user/UserSecurityHistoryPage'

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
  const [credTab, setCredTab] = useState<'passkeys' | 'devices'>(path === '/devices' ? 'devices' : 'passkeys')

  useEffect(() => {
    if (path === '/devices') setCredTab('devices')
    else if (path === '/passkeys') setCredTab('passkeys')
  }, [path])

  useEffect(() => {
    let alive = true
    async function load() {
      setLoading(true)
      try {
        const profileResponse = await api.get(path === '/profile' || path === '/dashboard' ? '/profile' : '/auth/me')
        if (alive) setProfile(profileResponse.data)
        if (path === '/notifications') {
          // NotificationCenterPage handles its own loading
        } else if (path === '/dashboard') {
          const [summaryResponse, historyRes, overviewRes] = await Promise.all([
            api.get('/dashboard'),
            api.get('/security/login-history'),
            api.get('/security/overview'),
          ])
          if (alive) {
            setSummary(summaryResponse.data)
            setHistory(historyRes.data)
            setSecurityOverview(overviewRes.data)
          }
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
          const historyResponse = await api.get('/security/login-history')
          if (alive) setHistory(historyResponse.data)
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
    ) : undefined

  const banner = requiresPasswordSetup ? (
    <div className="password-required-banner" role="alert">
      <strong>{t('pages.passwordRequired')}</strong>
      <Button size="sm" variant="danger" onClick={() => onNavigate('/profile')}>
        {t('pages.setupNow')}
      </Button>
    </div>
  ) : undefined

  const latestAssessment = securityOverview?.recent_risk_assessments?.find((item: Record<string, any>) => item.risk_v2) ?? null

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
      {path === '/dashboard' && (
        <UserDashboardPage
          loading={loading}
          busy={busy}
          summary={summary}
          profile={profile}
          history={history}
          latestAssessment={latestAssessment}
          onNavigate={onNavigate}
          onAddPasskey={addPasskey}
          onLockdown={() => setLockdownTarget({ name: t('pages.entireAccount') })}
          onLogoutAll={() => doAction(() => api.post('/sessions/logout-all'), t('pages.logoutAll'))}
        />
      )}

      {path === '/security-center' && (
        <UserSecurityCenterPage
          loading={loading}
          busy={busy}
          overview={securityOverview}
          onRenameDevice={async (id, nextName) => {
            await doAction(() => api.patch(`/security/devices/${id}`, { device_name: nextName }), t('pages.deviceRenamed'))
          }}
          onLockdownDevice={(device) => setLockdownTarget(device)}
        />
      )}

      {(path === '/passkeys' || path === '/devices') && (
        <UserPasskeysDevicesPage
          loading={loading}
          busy={busy}
          activeTab={credTab}
          onTabChange={setCredTab}
          passkeys={data}
          devices={devices}
          onRenamePasskey={async (id, name) => {
            await doAction(() => api.patch(`/auth/passkeys/${id}`, { nickname: name }), t('pages.passkeyNameUpdated'))
          }}
          onRevokePasskey={async (id) => {
            await doAction(() => api.delete(`/auth/passkeys/${id}`), t('pages.passkeyRevoked'))
          }}
          onRenameDevice={async (id, name) => {
            await doAction(() => api.patch(`/security/devices/${id}`, { device_name: name }), t('pages.deviceRenamed'))
          }}
          onRevokeDevice={async (id) => {
            await doAction(() => api.delete(`/devices/${id}`), t('ui.sessionRevoked'))
          }}
        />
      )}

      {path === '/sessions' && (
        <UserSessionsPage
          loading={loading}
          busy={busy}
          sessions={data}
          onRevoke={(id) => doAction(() => api.delete(`/sessions/${id}`), t('ui.sessionRevoked'))}
          onLogoutAll={() => doAction(() => api.post('/sessions/logout-all'), t('pages.logoutAll'))}
        />
      )}

      {(path === '/security' || path === '/alerts') && <UserSecurityHistoryPage loading={loading} history={history} />}

      {path === '/notifications' && <NotificationCenterPage admin={false} />}

      {path === '/profile' &&
        (loading || !profile ? (
          <Skeleton variant="card" count={2} />
        ) : (
          <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />
        ))}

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
    </AppShell>
  )
}
