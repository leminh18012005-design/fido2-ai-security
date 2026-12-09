import { useEffect, useState } from 'react'
import { Database, Globe, History, Save, Shield, Sliders } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card, Drawer, EmptyState, Skeleton, Tabs } from '../../components/ui'
import { formatRelativeTime } from '../../utils/security'

type AdminPoliciesPageProps = {
  loading: boolean
  busy: boolean
  initialTab?: 'login' | 'engine'
  loginPolicies: Record<string, unknown>[]
  enginePolicy: Record<string, any> | null
  policyHistory: Record<string, unknown>[]
  locationReport: Record<string, any> | null
  onSaveLoginPolicy: (id: string, payload: Record<string, unknown>) => Promise<void>
  onSaveEngineConfig: (config: Record<string, unknown>) => Promise<void>
}

export function AdminPoliciesPage({
  loading,
  busy,
  initialTab = 'engine',
  loginPolicies,
  enginePolicy,
  policyHistory,
  locationReport,
  onSaveLoginPolicy,
  onSaveEngineConfig,
}: AdminPoliciesPageProps) {
  const { t } = useTranslation()
  const [tab, setTab] = useState<'login' | 'engine'>(initialTab)
  const [historyOpen, setHistoryOpen] = useState(false)
  const [selectedHistory, setSelectedHistory] = useState<Record<string, unknown> | null>(null)

  const activeLoginPolicy = loginPolicies.find((p) => Boolean(p.is_active)) ?? loginPolicies[0] ?? null
  const [loginForm, setLoginForm] = useState({
    max_failed_attempts: 5,
    lockout_minutes: 15,
    otp_ttl_seconds: 120,
    session_ttl_minutes: 60,
  })

  const [engineForm, setEngineForm] = useState<Record<string, any>>({})

  useEffect(() => {
    if (activeLoginPolicy) {
      setLoginForm({
        max_failed_attempts: Number(activeLoginPolicy.max_failed_attempts ?? 5),
        lockout_minutes: Number(activeLoginPolicy.lockout_minutes ?? 15),
        otp_ttl_seconds: Number(activeLoginPolicy.otp_ttl_seconds ?? 120),
        session_ttl_minutes: Number(activeLoginPolicy.session_ttl_minutes ?? 60),
      })
    }
  }, [activeLoginPolicy])

  useEffect(() => {
    if (enginePolicy?.risk_engine_v2_config) {
      setEngineForm(enginePolicy.risk_engine_v2_config)
    }
  }, [enginePolicy])

  if (loading) {
    return (
      <div className="fg-stack">
        <Skeleton variant="kpi" count={3} />
        <Skeleton variant="card" count={1} />
      </div>
    )
  }

  const database = locationReport?.geoip_database ?? {}
  const dbStatus = String(database.status ?? 'UNAVAILABLE')

  return (
    <div className="fg-stack">
      <div className="fg-policies-head">
        <Tabs
          items={[
            { id: 'login', label: t('nav.loginProtection'), icon: <Shield size={14} /> },
            { id: 'engine', label: t('nav.riskEngineV2'), icon: <Sliders size={14} /> },
          ]}
          activeId={tab}
          onChange={(id) => setTab(id as 'login' | 'engine')}
        />
        {tab === 'engine' && policyHistory.length > 0 && (
          <Button size="sm" variant="secondary" icon={<History size={14} />} onClick={() => setHistoryOpen(true)}>
            {t('adm.historyBtn')} ({policyHistory.length})
          </Button>
        )}
      </div>

      {tab === 'login' ? (
        activeLoginPolicy ? (
          <Card>
            <div className="fg-card-head-row">
              <span className="fg-card-title">{String(activeLoginPolicy.name ?? t('nav.loginProtection'))}</span>
              <Badge tone="low">{t('pages.status_active')}</Badge>
            </div>
            <form
              className="fg-form-stack"
              onSubmit={(e) => {
                e.preventDefault()
                void onSaveLoginPolicy(String(activeLoginPolicy.id), loginForm)
              }}
            >
              <div className="fg-policy-inputs">
                <label className="fg-field">
                  <span>{t('pages.column_max_failed_attempts')}</span>
                  <input
                    type="number"
                    min={1}
                    max={50}
                    value={loginForm.max_failed_attempts}
                    onChange={(e) => setLoginForm((f) => ({ ...f, max_failed_attempts: Number(e.target.value) }))}
                  />
                </label>
                <label className="fg-field">
                  <span>{t('pages.column_lockout_minutes')}</span>
                  <input
                    type="number"
                    min={1}
                    max={1440}
                    value={loginForm.lockout_minutes}
                    onChange={(e) => setLoginForm((f) => ({ ...f, lockout_minutes: Number(e.target.value) }))}
                  />
                </label>
                <label className="fg-field">
                  <span>{t('pages.column_otp_ttl_seconds')}</span>
                  <input
                    type="number"
                    min={30}
                    max={900}
                    value={loginForm.otp_ttl_seconds}
                    onChange={(e) => setLoginForm((f) => ({ ...f, otp_ttl_seconds: Number(e.target.value) }))}
                  />
                </label>
                <label className="fg-field">
                  <span>{t('pages.column_session_ttl_minutes')}</span>
                  <input
                    type="number"
                    min={5}
                    max={10080}
                    value={loginForm.session_ttl_minutes}
                    onChange={(e) => setLoginForm((f) => ({ ...f, session_ttl_minutes: Number(e.target.value) }))}
                  />
                </label>
              </div>
              <div className="fg-modal-actions">
                <Button type="submit" variant="primary" loading={busy} icon={<Save size={15} />}>
                  {t('common.save')}
                </Button>
              </div>
            </form>
          </Card>
        ) : (
          <EmptyState title={t('pages.noData')} />
        )
      ) : (
        <div className="fg-stack">
          {/* 3 GeoIP Status Cards */}
          <div className="fg-geoip-grid">
            <Card>
              <div className="fg-geoip-card">
                <Globe size={18} className="fg-accent-icon" />
                <div>
                  <span>{t('pages.locationProvider')}</span>
                  <strong>{String(locationReport?.provider ?? 'maxmind-mmdb')}</strong>
                </div>
              </div>
            </Card>
            <Card>
              <div className="fg-geoip-card">
                <Database size={18} className="fg-accent-icon" />
                <div>
                  <span>{t('pages.locationDatabase')}</span>
                  <Badge tone={dbStatus === 'AVAILABLE' ? 'low' : 'guarded'}>
                    {t(`pages.riskCoverage_${dbStatus}`, { defaultValue: dbStatus })}
                  </Badge>
                </div>
              </div>
            </Card>
            <Card>
              <div className="fg-geoip-card">
                <Shield size={18} className="fg-accent-icon" />
                <div>
                  <span>{t('pages.locationPolicy')}</span>
                  <strong>{t('pages.locationBinaryPolicy')} · 0–15</strong>
                </div>
              </div>
            </Card>
          </div>

          {/* Editable Risk Engine Fields Only */}
          {engineForm.ai_timeout_seconds !== undefined ? (
            <Card>
              <div className="fg-card-head-row">
                <span className="fg-card-title">{t('pages.riskV2RulesHeading')}</span>
                <Badge tone="violet">{String(engineForm.version ?? 'v4')}</Badge>
              </div>
              <form
                className="fg-form-stack"
                onSubmit={(e) => {
                  e.preventDefault()
                  void onSaveEngineConfig(engineForm)
                }}
              >
                <div className="fg-policy-inputs">
                  <label className="fg-field">
                    <span>{t('pages.riskV2AiTimeout')}</span>
                    <input
                      type="number"
                      min={1}
                      max={10}
                      value={Number(engineForm.ai_timeout_seconds ?? 5)}
                      onChange={(e) => setEngineForm((c) => ({ ...c, ai_timeout_seconds: Number(e.target.value) }))}
                    />
                  </label>
                  <label className="fg-field">
                    <span>{t('pages.riskV2VelocityWindow')}</span>
                    <input
                      type="number"
                      min={60}
                      max={86400}
                      step={60}
                      value={Number(engineForm.velocity_window_seconds ?? 300)}
                      onChange={(e) => setEngineForm((c) => ({ ...c, velocity_window_seconds: Number(e.target.value) }))}
                    />
                  </label>
                  <label className="fg-field">
                    <span>{t('pages.riskV2NetworkFailedThreshold')}</span>
                    <input
                      type="number"
                      min={1}
                      max={1000}
                      value={Number(engineForm.network_failed_threshold ?? 3)}
                      onChange={(e) => setEngineForm((c) => ({ ...c, network_failed_threshold: Number(e.target.value) }))}
                    />
                  </label>
                </div>
                <div className="fg-modal-actions">
                  <Button type="submit" variant="primary" loading={busy} icon={<Save size={15} />}>
                    {t('common.save')}
                  </Button>
                </div>
              </form>
            </Card>
          ) : (
            <EmptyState title={t('pages.noData')} />
          )}
        </div>
      )}

      {/* Policy History Drawer */}
      <Drawer open={historyOpen} onClose={() => { setHistoryOpen(false); setSelectedHistory(null) }} title={t('adm.historyBtn')}>
        {selectedHistory ? (
          <div className="fg-stack">
            <Button size="sm" variant="ghost" onClick={() => setSelectedHistory(null)}>
              ← {t('authShort.back')}
            </Button>
            <div className="fg-drawer-kv">
              {Object.entries(selectedHistory).map(([k, v]) => (
                <div key={k} className="fg-drawer-row">
                  <span>{k}</span>
                  <b>{typeof v === 'object' && v !== null ? JSON.stringify(v) : String(v ?? '—')}</b>
                </div>
              ))}
            </div>
          </div>
        ) : (
          <div className="fg-drawer-kv">
            {policyHistory.map((item, idx) => (
              <button
                key={String(item.id ?? idx)}
                type="button"
                className="fg-drawer-row fg-drawer-btn"
                onClick={() => setSelectedHistory(item)}
              >
                <span>{formatRelativeTime(item.created_at)}</span>
                <b>{String(item.actor_id ?? 'system')}</b>
              </button>
            ))}
          </div>
        )}
      </Drawer>
    </div>
  )
}
