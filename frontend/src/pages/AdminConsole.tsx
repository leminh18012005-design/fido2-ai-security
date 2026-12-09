import { useEffect, useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { Activity, Bell, CheckSquare, Cpu, FileText, KeyRound, LayoutDashboard, Lock, Plus, ShieldAlert, ShieldCheck, Sliders, UserCircle, Users } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { AnalyticsCharts } from '../components/AnalyticsCharts'
import { AppShell, type NavItem } from '../components/AppShell'
import { DataTable } from '../components/DataTable'
import { LocationRiskAdminPanel } from '../components/LocationRiskAdminPanel'
import { ProfileEditor } from '../components/ProfileEditor'
import { RiskEngineV2PolicyForm } from '../components/RiskEngineV2PolicyForm'
import { Button, Card, Drawer, KpiCard, Modal, Skeleton, Tabs } from '../components/ui'
import { NotificationCenterPage } from '../NotificationCenter'
import type { DashboardChartData } from '../types'
import { errorMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'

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
  const [riskPolicies, setRiskPolicies] = useState<Record<string, unknown>[]>([])
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [dashboard, setDashboard] = useState<Record<string, unknown> | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [search, setSearch] = useState('')
  const [selectedRiskLevel, setSelectedRiskLevel] = useState<'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL' | null>(null)
  const [riskAssessments, setRiskAssessments] = useState<Record<string, unknown>[]>([])
  const [policyHistory, setPolicyHistory] = useState<Record<string, unknown>[]>([])
  const [locationReport, setLocationReport] = useState<Record<string, any> | null>(null)
  const [policyTab, setPolicyTab] = useState<'engine' | 'login'>(path === '/admin/risk-policies' ? 'login' : 'engine')
  const [drawerItem, setDrawerItem] = useState<Record<string, unknown> | null>(null)
  const [renamePasskey, setRenamePasskey] = useState<{ id: string; name: string } | null>(null)
  const [modelModalOpen, setModelModalOpen] = useState(false)
  const [modelName, setModelName] = useState('')
  const [modelVersion, setModelVersion] = useState('1.0')

  useEffect(() => {
    if (path === '/admin/risk-policies') setPolicyTab('login')
    else if (path === '/admin/security-policies') setPolicyTab('engine')
  }, [path])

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
          const response = await api.get('/auth/passkeys')
          if (alive) setRows(response.data)
        } else if (path === '/admin/dashboard') {
          const response = await api.get('/admin/dashboard')
          if (alive) setDashboard(response.data)
        } else if (path === '/admin/notifications') {
          // Handled inside NotificationCenterPage
        } else if (path === '/admin/users') {
          const response = await api.get('/admin/users', { params: { search: search || undefined } })
          if (alive) setRows(response.data)
        } else if (path === '/admin/security-policies' || path === '/admin/risk-policies') {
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
  }, [path, reload, search, i18n.language, pushToast, t])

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

  async function showRiskAssessments(level: 'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL') {
    setSelectedRiskLevel(level)
    try {
      const response = await api.get<Record<string, unknown>[]>('/admin/risk-assessments')
      setRiskAssessments(response.data)
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    }
  }

  async function createModel(event: React.FormEvent) {
    event.preventDefault()
    if (!modelName.trim()) return
    setModelModalOpen(false)
    await action(
      () =>
        api.post('/admin/ai-models', {
          name: modelName.trim(),
          version: modelVersion.trim() || '1.0',
          algorithm: 'external-service',
          artifact_path: 'metadata-only',
          feature_schema: {},
          status: 'training',
        }),
      t('ui.modelMetadataOnly'),
    )
    setModelName('')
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
    '/admin/risk-policies': t('nav.riskEngineV2'),
    '/admin/security-policies': t('nav.riskEngineV2'),
    '/admin/audit-logs': t('nav.audit'),
    '/admin/feedback': t('nav.feedback'),
    '/admin/ai-models': t('nav.models'),
  }

  const navItems: NavItem[] = [
    { path: '/admin/dashboard', label: t('nav.dashboard'), icon: <LayoutDashboard size={17} /> },
    { path: '/admin/users', label: t('nav.users'), icon: <Users size={17} /> },
    { path: '/admin/security-policies', label: t('nav.riskEngineV2'), icon: <Sliders size={17} />, matchPaths: ['/admin/risk-policies'] },
    { path: '/admin/feedback', label: t('nav.feedback'), icon: <CheckSquare size={17} /> },
    { path: '/admin/audit-logs', label: t('nav.audit'), icon: <FileText size={17} /> },
    { path: '/admin/ai-models', label: t('nav.models'), icon: <Cpu size={17} /> },
    { path: '/admin/notifications', label: t('notifications.title'), icon: <Bell size={17} /> },
    { path: '/admin/passkeys', label: t('nav.passkeys'), icon: <KeyRound size={17} /> },
    { path: '/admin/profile', label: t('nav.profile'), icon: <UserCircle size={17} /> },
  ]

  const riskCounts = dashboard?.risk_distribution as Record<string, unknown> | undefined
  const userCounts = dashboard?.users as Record<string, unknown> | undefined
  const recent = (dashboard?.recent_logins as Record<string, unknown>[] | undefined) ?? []
  const alerts = (dashboard?.recent_alerts as Record<string, unknown>[] | undefined) ?? []

  const chartData: DashboardChartData | null = dashboard
    ? {
        users: Number(userCounts?.total ?? 0),
        passkeys: Number(dashboard.passkeys ?? 0),
        devices: Number(userCounts?.active ?? 0),
        sessions: Number(dashboard.active_sessions ?? 0),
        unreadAlerts: alerts.filter((a) => !a.is_read).length,
        risk: (['LOW', 'GUARDED', 'HIGH', 'CRITICAL'] as const).map((level) => ({
          name: t(`pages.riskLevel_${level.toLowerCase()}`),
          value: Number(riskCounts?.[level] ?? 0),
        })),
        logins: recent.slice(0, 7).map((item, idx) => ({
          name: String(item.username ?? `#${idx + 1}`).slice(0, 10),
          success: item.status === 'success' ? 1 : 0,
          failed: item.status === 'failed' ? 1 : 0,
          blocked: item.decision === 'BLOCK' ? 1 : 0,
        })),
        deviceStates: [
          { name: t('pages.activeUsers'), value: Number(userCounts?.active ?? 0) },
          { name: t('pages.lockedUsers'), value: Number(userCounts?.locked ?? 0) },
        ],
        alertSeverities: [],
      }
    : null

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
      {loading && path !== '/admin/notifications' && <Skeleton variant="kpi" count={4} />}

      {!loading && path === '/admin/dashboard' && dashboard && (
        <div className="fg-stack">
          <div className="fg-kpi-grid">
            <KpiCard label={t('pages.totalUsers')} value={Number(userCounts?.total ?? 0)} icon={<Users size={17} />} tone="blue" />
            <KpiCard label={t('ui.activeSessions')} value={Number(dashboard.active_sessions ?? 0)} icon={<Activity size={17} />} tone="emerald" />
            <KpiCard label={t('pages.blockedLogins')} value={Number(dashboard.blocked_logins ?? 0)} icon={<Lock size={17} />} tone="rose" />
            <KpiCard label={t('pages.stepUpEvents')} value={Number(dashboard.step_up_events ?? 0)} icon={<ShieldAlert size={17} />} tone="amber" />
          </div>
          <div className="fg-kpi-grid">
            {(['LOW', 'GUARDED', 'HIGH', 'CRITICAL'] as const).map((level) => (
              <KpiCard
                key={level}
                label={t(`pages.riskLevel_${level.toLowerCase()}`)}
                value={Number(riskCounts?.[level] ?? 0)}
                icon={<ShieldCheck size={17} />}
                tone={level === 'LOW' ? 'emerald' : level === 'GUARDED' ? 'amber' : 'rose'}
                active={selectedRiskLevel === level}
                onClick={() => void showRiskAssessments(level)}
              />
            ))}
          </div>
          <AnalyticsCharts data={chartData} />
          {selectedRiskLevel && (
            <Card>
              <div className="fg-card-title">{t(`pages.riskLevel_${selectedRiskLevel.toLowerCase()}`)}</div>
              <DataTable
                rows={riskAssessments.filter((a) => String(a.risk_level).toUpperCase() === selectedRiskLevel)}
                columns={['username', 'score', 'risk_level', 'decision', 'created_at']}
                compact
              />
            </Card>
          )}
          <Card>
            <div className="fg-card-title">{t('ui.recentLogins')}</div>
            <DataTable rows={recent} columns={['username', 'ip_address', 'status', 'risk_level', 'decision', 'created_at']} compact />
          </Card>
        </div>
      )}

      {path === '/admin/notifications' && <NotificationCenterPage admin />}
      {!loading && path === '/admin/profile' && profile && (
        <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />
      )}
      {!loading && path === '/admin/passkeys' && (
        <DataTable
          rows={rows}
          columns={['nickname', 'device', 'device_type', 'status', 'last_used_at']}
          renderActions={(row) => (
            <>
              <button className="table-action" onClick={() => setRenamePasskey({ id: String(row.id), name: String(row.nickname ?? 'Passkey') })}>
                {t('pages.rename')}
              </button>
              <button
                className="table-action danger-text"
                disabled={row.status !== 'active'}
                onClick={() => void action(() => api.delete(`/auth/passkeys/${String(row.id)}`), t('pages.passkeyRevoked'))}
              >
                {t('pages.revoke')}
              </button>
            </>
          )}
        />
      )}

      {!loading && path === '/admin/users' && (
        <div className="fg-stack">
          <input className="admin-search" aria-label={t('ui.searchUsersLabel')} placeholder={t('pages.searchUsers')} value={search} onChange={(e) => setSearch(e.target.value)} />
          <DataTable
            rows={rows}
            columns={['username', 'email', 'role', 'status', 'failed_attempts', 'last_login_at']}
            variant="users"
            renderActions={(row) => (
              <select
                className="table-select"
                aria-label={t('ui.changeStatusFor', { user: String(row.username) })}
                value={String(row.status)}
                onChange={(event) => void action(() => api.patch(`/admin/users/${String(row.id)}/status`, { status: event.target.value }), t('ui.userStatusUpdated'))}
              >
                <option value="active">{t('pages.status_active')}</option>
                <option value="locked">{t('pages.status_locked')}</option>
                <option value="disabled">{t('pages.status_disabled')}</option>
                <option value="pending">{t('pages.status_pending')}</option>
              </select>
            )}
          />
        </div>
      )}

      {!loading && (path === '/admin/security-policies' || path === '/admin/risk-policies') && (
        <div className="fg-stack">
          <Tabs
            items={[
              { id: 'engine', label: t('nav.riskEngineV2') },
              { id: 'login', label: t('nav.loginProtection') },
            ]}
            activeId={policyTab}
            onChange={(id) => setPolicyTab(id as 'engine' | 'login')}
          />
          {policyTab === 'engine' && rows[0] ? (
            <>
              <LocationRiskAdminPanel report={locationReport} />
              <RiskEngineV2PolicyForm
                policy={rows[0]}
                busy={busy}
                onSave={(config) => void action(() => api.patch('/admin/risk-engine-v2/config', { config }), t('pages.riskV2ConfigSaved'))}
              />
              <Card>
                <div className="fg-card-title">{t('pages.policyHistory')}</div>
                <DataTable rows={policyHistory} columns={['created_at', 'actor_id']} onRowClick={(row) => setDrawerItem(row)} compact />
              </Card>
            </>
          ) : (
            <DataTable
              rows={riskPolicies}
              columns={['name', 'max_failed_attempts', 'lockout_minutes', 'otp_ttl_seconds', 'session_ttl_minutes', 'is_active']}
            />
          )}
        </div>
      )}

      {!loading && path === '/admin/audit-logs' && (
        <DataTable rows={rows} columns={['action', 'entity_type', 'ip_address', 'created_at']} onRowClick={(row) => setDrawerItem(row)} />
      )}

      {!loading && path === '/admin/feedback' && (
        <DataTable
          rows={rows}
          columns={['username', 'risk_level', 'decision', 'score', 'created_at']}
          renderActions={(row) => (
            <>
              <button
                className="table-action"
                onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'legitimate' }), t('ui.assessmentLegitimate'))}
              >
                {t('pages.legitimate')}
              </button>
              <button
                className="table-action danger-text"
                onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'fraud' }), t('ui.assessmentFraud'))}
              >
                {t('pages.fraud')}
              </button>
            </>
          )}
        />
      )}

      {!loading && path === '/admin/ai-models' && (
        <DataTable rows={rows} columns={['name', 'version', 'algorithm', 'status', 'activated_at', 'created_at']} />
      )}

      <Drawer open={Boolean(drawerItem)} onClose={() => setDrawerItem(null)} title={t('pages.viewDetails')}>
        {drawerItem && (
          <div className="fg-drawer-kv">
            {Object.entries(drawerItem).map(([k, v]) => (
              <div key={k} className="fg-drawer-row">
                <span>{k}</span>
                <b>{typeof v === 'object' ? JSON.stringify(v) : String(v ?? '—')}</b>
              </div>
            ))}
          </div>
        )}
      </Drawer>

      <Modal open={Boolean(renamePasskey)} onClose={() => setRenamePasskey(null)} title={t('pages.rename')} maxWidth={400}>
        <form
          className="fg-form-stack"
          onSubmit={(e) => {
            e.preventDefault()
            if (!renamePasskey || !renamePasskey.name.trim()) return
            const target = renamePasskey
            setRenamePasskey(null)
            void action(() => api.patch(`/auth/passkeys/${target.id}`, { nickname: target.name.trim() }), t('pages.passkeyNameUpdated'))
          }}
        >
          <label className="fg-field">
            <span>{t('pages.passkeyNamePrompt')}</span>
            <input value={renamePasskey?.name ?? ''} onChange={(e) => setRenamePasskey((c) => (c ? { ...c, name: e.target.value } : null))} required autoFocus />
          </label>
          <div className="fg-modal-actions">
            <Button variant="ghost" onClick={() => setRenamePasskey(null)}>
              {t('common.cancel')}
            </Button>
            <Button type="submit" variant="primary" loading={busy}>
              {t('common.save')}
            </Button>
          </div>
        </form>
      </Modal>

      <Modal open={modelModalOpen} onClose={() => setModelModalOpen(false)} title={t('pages.addModel')} maxWidth={400}>
        <form className="fg-form-stack" onSubmit={(e) => void createModel(e)}>
          <label className="fg-field">
            <span>{t('ui.modelName')}</span>
            <input value={modelName} onChange={(e) => setModelName(e.target.value)} required autoFocus />
          </label>
          <label className="fg-field">
            <span>{t('ui.version')}</span>
            <input value={modelVersion} onChange={(e) => setModelVersion(e.target.value)} required />
          </label>
          <div className="fg-modal-actions">
            <Button variant="ghost" onClick={() => setModelModalOpen(false)}>
              {t('common.cancel')}
            </Button>
            <Button type="submit" variant="primary" loading={busy}>
              {t('common.save')}
            </Button>
          </div>
        </form>
      </Modal>
    </AppShell>
  )
}
