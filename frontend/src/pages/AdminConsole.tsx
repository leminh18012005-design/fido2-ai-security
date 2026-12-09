import { useEffect, useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { Bell, CheckSquare, Cpu, FileText, KeyRound, LayoutDashboard, Plus, Sliders, UserCircle, Users } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { AppShell, type NavItem } from '../components/AppShell'
import { ProfileEditor } from '../components/ProfileEditor'
import { Button, Skeleton } from '../components/ui'
import { NotificationCenterPage } from '../NotificationCenter'
import { errorMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'
import { AdminDashboardPage } from './admin/AdminDashboardPage'
import { AdminUsersPage } from './admin/AdminUsersPage'
import { AdminPoliciesPage } from './admin/AdminPoliciesPage'
import { AdminFeedbackPage } from './admin/AdminFeedbackPage'
import { AdminAuditLogsPage } from './admin/AdminAuditLogsPage'
import { AdminModelsPage } from './admin/AdminModelsPage'
import { UserPasskeysDevicesPage } from './user/UserPasskeysDevicesPage'

export function AdminConsole({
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
  const [rows, setRows] = useState<Record<string, unknown>[]>([])
  const [devices, setDevices] = useState<Record<string, unknown>[]>([])
  const [riskPolicies, setRiskPolicies] = useState<Record<string, unknown>[]>([])
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [dashboard, setDashboard] = useState<Record<string, unknown> | null>(null)
  const [unreadAlerts, setUnreadAlerts] = useState(0)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [search, setSearch] = useState('')
  const [policyHistory, setPolicyHistory] = useState<Record<string, unknown>[]>([])
  const [locationReport, setLocationReport] = useState<Record<string, any> | null>(null)
  const [modelModalOpen, setModelModalOpen] = useState(false)
  const [credTab, setCredTab] = useState<'passkeys' | 'devices'>('passkeys')

  const isPolicies = path === '/admin/policies' || path === '/admin/security-policies' || path === '/admin/risk-policies'

  useEffect(() => {
    let alive = true
    async function load() {
      setLoading(true)
      try {
        const me = await api.get('/auth/me')
        if (me.data.role !== 'admin') throw new Error(t('ui.adminAccessRequired'))
        if (alive) setProfile(me.data)
        if (path === '/admin/profile') {
          const response = await api.get('/profile')
          if (alive) setProfile(response.data)
        } else if (path === '/admin/passkeys') {
          const [passkeyRes, deviceRes] = await Promise.all([api.get('/auth/passkeys'), api.get('/devices')])
          if (alive) {
            setRows(passkeyRes.data)
            setDevices(deviceRes.data)
          }
        } else if (path === '/admin/dashboard') {
          const [dashRes, notifRes] = await Promise.all([
            api.get('/admin/dashboard'),
            api.get<{ unread_count: number }>('/notifications/admin', { params: { limit: 1, offset: 0 } }).catch(() => ({ data: { unread_count: 0 } })),
          ])
          if (alive) {
            setDashboard(dashRes.data)
            setUnreadAlerts(Number(notifRes.data.unread_count ?? 0))
          }
        } else if (path === '/admin/notifications') {
          // Handled inside NotificationCenterPage
        } else if (path === '/admin/users') {
          const response = await api.get('/admin/users', { params: { search: search || undefined } })
          if (alive) setRows(response.data)
        } else if (isPolicies) {
          const [policyResponse, historyResponse, locationResponse, loginPolicyResponse] = await Promise.all([
            api.get('/admin/risk-engine-v2/config'),
            api.get('/admin/risk-engine-v2/history'),
            api.get('/admin/risk-engine-v3/location'),
            api.get('/admin/risk-policies'),
          ])
          if (alive) {
            setRows([{ ...policyResponse.data.policy, risk_engine_v2_config: policyResponse.data.config, risk_engine_v2_rule_catalog: policyResponse.data.rule_catalog }])
            setPolicyHistory(historyResponse.data.items)
            setLocationReport(locationResponse.data)
            setRiskPolicies(loginPolicyResponse.data)
          }
        } else {
          const endpoint =
            path === '/admin/audit-logs'
              ? '/admin/audit-logs'
              : path === '/admin/feedback'
                ? '/admin/risk-assessments'
                : '/admin/ai-models'
          const response = await api.get(endpoint)
          if (alive) setRows(response.data)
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
  }, [path, isPolicies, reload, search, i18n.language, pushToast, t])

  async function action(operation: () => Promise<unknown>, success: string) {
    setBusy(true)
    try {
      await operation()
      pushToast(success, 'success')
      setReload((value) => value + 1)
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function addAdminPasskey() {
    if (!window.isSecureContext) {
      pushToast(t('ui.passkeysRequireHttps'), 'error')
      return
    }
    if (!('PublicKeyCredential' in window)) {
      pushToast(t('ui.browserNoWebauthn'), 'error')
      return
    }
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/add/options')
      const credential = await startRegistration({ optionsJSON: options.data })
      await api.post('/auth/passkey/add/verify', { user_id: profile?.id, credential })
      pushToast(t('ui.newAdminPasskeySuccess'), 'success')
      setReload((value) => value + 1)
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  const names: Record<string, string> = {
    '/admin/notifications': t('notifications.title'),
    '/admin/profile': t('nav.profile'),
    '/admin/passkeys': t('nav.passkeys'),
    '/admin/dashboard': t('nav.dashboard'),
    '/admin/users': t('nav.users'),
    '/admin/policies': t('adm.policies'),
    '/admin/risk-policies': t('adm.policies'),
    '/admin/security-policies': t('adm.policies'),
    '/admin/audit-logs': t('nav.audit'),
    '/admin/feedback': t('nav.feedback'),
    '/admin/ai-models': t('nav.models'),
  }

  const navItems: NavItem[] = [
    { path: '/admin/dashboard', label: t('nav.dashboard'), icon: <LayoutDashboard size={17} />, group: t('adm.monitor') },
    { path: '/admin/notifications', label: t('notifications.title'), icon: <Bell size={17} />, group: t('adm.monitor') },
    { path: '/admin/users', label: t('nav.users'), icon: <Users size={17} />, group: t('adm.manage') },
    {
      path: '/admin/policies',
      label: t('adm.policies'),
      icon: <Sliders size={17} />,
      group: t('adm.manage'),
      matchPaths: ['/admin/risk-policies', '/admin/security-policies'],
    },
    { path: '/admin/feedback', label: t('nav.feedback'), icon: <CheckSquare size={17} />, group: t('adm.manage') },
    { path: '/admin/audit-logs', label: t('nav.audit'), icon: <FileText size={17} />, group: t('adm.manage') },
    { path: '/admin/ai-models', label: t('nav.models'), icon: <Cpu size={17} />, group: t('adm.manage') },
    { path: '/admin/passkeys', label: t('nav.passkeys'), icon: <KeyRound size={17} />, group: t('adm.system') },
    { path: '/admin/profile', label: t('nav.profile'), icon: <UserCircle size={17} />, group: t('adm.system') },
  ]

  const headerAction =
    path === '/admin/ai-models' ? (
      <Button variant="primary" icon={<Plus size={15} />} onClick={() => setModelModalOpen(true)} loading={busy}>
        {t('pages.addModel')}
      </Button>
    ) : path === '/admin/passkeys' ? (
      <Button variant="primary" icon={<KeyRound size={15} />} onClick={() => void addAdminPasskey()} loading={busy}>
        {t('pages.addPasskey')}
      </Button>
    ) : undefined

  return (
    <AppShell
      admin
      path={path}
      title={names[path] ?? t('nav.admin')}
      navItems={navItems}
      onNavigate={onNavigate}
      onSignOut={onSignOut}
      headerAction={headerAction}
    >
      {path === '/admin/dashboard' && (
        <AdminDashboardPage loading={loading} dashboard={dashboard} profile={profile} unreadAlertsCount={unreadAlerts} />
      )}

      {path === '/admin/notifications' && <NotificationCenterPage admin />}

      {path === '/admin/users' && (
        <AdminUsersPage
          loading={loading}
          busy={busy}
          users={rows}
          search={search}
          onSearchChange={setSearch}
          onChangeStatus={async (id, status) => {
            await action(() => api.patch(`/admin/users/${id}/status`, { status }), t('ui.userStatusUpdated'))
          }}
        />
      )}

      {isPolicies && (
        <AdminPoliciesPage
          loading={loading}
          busy={busy}
          loginPolicies={riskPolicies}
          enginePolicy={(rows[0] as Record<string, any>) ?? null}
          policyHistory={policyHistory}
          locationReport={locationReport}
          onSaveLoginPolicy={async (id, payload) => {
            await action(() => api.patch(`/admin/risk-policies/${id}`, payload), t('adm.policySaved'))
          }}
          onSaveEngineConfig={async (config) => {
            await action(() => api.patch('/admin/risk-engine-v2/config', { config }), t('pages.riskV2ConfigSaved'))
          }}
        />
      )}

      {path === '/admin/profile' &&
        (loading || !profile ? (
          <Skeleton variant="card" count={2} />
        ) : (
          <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />
        ))}

      {path === '/admin/passkeys' && (
        <UserPasskeysDevicesPage
          loading={loading}
          busy={busy}
          activeTab={credTab}
          onTabChange={setCredTab}
          passkeys={rows}
          devices={devices}
          onRenamePasskey={async (id, name) => {
            await action(() => api.patch(`/auth/passkeys/${id}`, { nickname: name }), t('pages.passkeyNameUpdated'))
          }}
          onRevokePasskey={async (id) => {
            await action(() => api.delete(`/auth/passkeys/${id}`), t('pages.passkeyRevoked'))
          }}
          onRenameDevice={async (id, name) => {
            await action(() => api.patch(`/security/devices/${id}`, { device_name: name }), t('pages.deviceRenamed'))
          }}
          onRevokeDevice={async (id) => {
            await action(() => api.delete(`/devices/${id}`), t('ui.sessionRevoked'))
          }}
        />
      )}

      {path === '/admin/feedback' && (
        <AdminFeedbackPage
          loading={loading}
          busy={busy}
          rows={rows}
          onLabel={async (id, label) => {
            await action(
              () => api.post('/admin/risk-feedback', { risk_assessment_id: id, label }),
              label === 'legitimate' ? t('ui.assessmentLegitimate') : t('ui.assessmentFraud'),
            )
          }}
        />
      )}

      {path === '/admin/audit-logs' && <AdminAuditLogsPage loading={loading} rows={rows} />}

      {path === '/admin/ai-models' && (
        <AdminModelsPage
          loading={loading}
          busy={busy}
          rows={rows}
          modalOpen={modelModalOpen}
          onCloseModal={() => setModelModalOpen(false)}
          onCreate={async (payload) => {
            setModelModalOpen(false)
            await action(
              () =>
                api.post('/admin/ai-models', {
                  ...payload,
                  artifact_path: 'metadata-only',
                  feature_schema: {},
                  status: 'training',
                }),
              t('ui.modelMetadataOnly'),
            )
          }}
        />
      )}
    </AppShell>
  )
}
