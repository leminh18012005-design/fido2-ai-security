import { useState } from 'react'
import { Check, Clock3, Globe, KeyRound, Laptop, Monitor, Pencil, ShieldAlert, Smartphone, Trash2, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card, EmptyState, Modal, Skeleton, Tabs } from '../../components/ui'
import { formatRelativeTime } from '../../utils/security'

type UserPasskeysDevicesPageProps = {
  loading: boolean
  busy: boolean
  activeTab: 'passkeys' | 'devices'
  onTabChange: (tab: 'passkeys' | 'devices') => void
  passkeys: Record<string, unknown>[]
  devices: Record<string, unknown>[]
  onRenamePasskey: (id: string, name: string) => Promise<void>
  onRevokePasskey: (id: string) => Promise<void>
  onRenameDevice: (id: string, name: string) => Promise<void>
  onRevokeDevice: (id: string) => Promise<void>
}

function DeviceKindIcon({ deviceType, os }: { deviceType?: unknown; os?: unknown }) {
  const hint = `${String(deviceType ?? '')} ${String(os ?? '')}`.toLowerCase()
  if (hint.includes('mobile') || hint.includes('android') || hint.includes('ios') || hint.includes('iphone')) return <Smartphone size={18} />
  if (hint.includes('web') || hint.includes('browser')) return <Globe size={18} />
  if (hint.includes('mac') || hint.includes('windows') || hint.includes('linux')) return <Laptop size={18} />
  return <Monitor size={18} />
}

export function UserPasskeysDevicesPage({
  loading,
  busy,
  activeTab,
  onTabChange,
  passkeys,
  devices,
  onRenamePasskey,
  onRevokePasskey,
  onRenameDevice,
  onRevokeDevice,
}: UserPasskeysDevicesPageProps) {
  const { t } = useTranslation()
  const [editingKey, setEditingKey] = useState<string | null>(null)
  const [editingName, setEditingName] = useState('')
  const [revokeTarget, setRevokeTarget] = useState<{ kind: 'passkey' | 'device'; id: string; name: string } | null>(null)

  if (loading) {
    return (
      <div className="fg-stack">
        <Skeleton variant="card" count={3} />
      </div>
    )
  }

  async function saveInline(kind: 'passkey' | 'device', id: string) {
    const trimmed = editingName.trim()
    if (!trimmed) return
    if (kind === 'passkey') await onRenamePasskey(id, trimmed)
    else await onRenameDevice(id, trimmed)
    setEditingKey(null)
  }

  async function confirmRevoke() {
    if (!revokeTarget) return
    const target = revokeTarget
    setRevokeTarget(null)
    if (target.kind === 'passkey') await onRevokePasskey(target.id)
    else await onRevokeDevice(target.id)
  }

  return (
    <div className="fg-stack">
      <Tabs
        items={[
          { id: 'passkeys', label: t('nav.passkeys'), icon: <KeyRound size={14} />, badge: passkeys.length },
          { id: 'devices', label: t('nav.devices'), icon: <Laptop size={14} />, badge: devices.length },
        ]}
        activeId={activeTab}
        onChange={(id) => {
          setEditingKey(null)
          onTabChange(id as 'passkeys' | 'devices')
        }}
      />

      {activeTab === 'passkeys' ? (
        passkeys.length === 0 ? (
          <EmptyState title={t('pages.noData')} />
        ) : (
          <div className="fg-visual-grid">
            {passkeys.map((row, idx) => {
              const id = String(row.id)
              const name = String(row.nickname ?? 'Passkey')
              const isActive = String(row.status).toLowerCase() === 'active'
              const isEditing = editingKey === `pk-${id}`
              return (
                <Card key={id} hover delay={idx * 0.04} className="fg-visual-card">
                  <div className="fg-visual-banner">
                    <img src="/images/group-passkey.webp" alt="" loading="lazy" />
                    <span className="fg-visual-pill">
                      <i className={`fg-status-dot ${isActive ? 'fg-dot-active' : 'fg-dot-inactive'}`} />
                      <span>{t(`pages.status_${String(row.status ?? 'active').toLowerCase()}`, { defaultValue: String(row.status ?? '') })}</span>
                    </span>
                  </div>

                  <div className="fg-visual-body">
                    {isEditing ? (
                      <div className="fg-inline-edit">
                        <input
                          value={editingName}
                          onChange={(e) => setEditingName(e.target.value)}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter') void saveInline('passkey', id)
                            if (e.key === 'Escape') setEditingKey(null)
                          }}
                          maxLength={100}
                          autoFocus
                        />
                        <button type="button" disabled={busy || !editingName.trim()} onClick={() => void saveInline('passkey', id)} aria-label={t('common.save')}>
                          <Check size={14} />
                        </button>
                        <button type="button" onClick={() => setEditingKey(null)} aria-label={t('common.cancel')}>
                          <X size={14} />
                        </button>
                      </div>
                    ) : (
                      <div className="fg-visual-title">
                        <KeyRound size={16} />
                        <strong>{name}</strong>
                      </div>
                    )}

                    <div className="fg-visual-meta">
                      <span>{String(row.device ?? row.device_type ?? 'WebAuthn')}</span>
                      <span>
                        <Clock3 size={12} /> {formatRelativeTime(row.last_used_at ?? row.created_at)}
                      </span>
                    </div>

                    <div className="fg-device-actions">
                      <button
                        type="button"
                        className="fg-device-btn"
                        onClick={() => {
                          setEditingKey(`pk-${id}`)
                          setEditingName(name)
                        }}
                      >
                        <Pencil size={13} />
                        <span>{t('pages.rename')}</span>
                      </button>
                      <button
                        type="button"
                        className="fg-device-btn fg-device-btn-danger"
                        disabled={!isActive || busy}
                        onClick={() => setRevokeTarget({ kind: 'passkey', id, name })}
                      >
                        <Trash2 size={13} />
                        <span>{t('pages.revoke')}</span>
                      </button>
                    </div>
                  </div>
                </Card>
              )
            })}
          </div>
        )
      ) : devices.length === 0 ? (
        <EmptyState title={t('pages.noDevices')} />
      ) : (
        <div className="fg-visual-grid">
          {devices.map((row, idx) => {
            const id = String(row.id)
            const name = String(row.device_name ?? row.name ?? t('pages.deviceFallback'))
            const trusted = Boolean(row.recognized)
            const isEditing = editingKey === `dev-${id}`
            return (
              <Card key={id} hover delay={idx * 0.04} className="fg-visual-card">
                <div className="fg-visual-banner">
                  <img src="/images/group-device.webp" alt="" loading="lazy" />
                  <Badge tone={trusted ? 'low' : 'guarded'} className="fg-visual-badge">
                    {trusted ? t('sec.trusted') : t('sec.newDevice')}
                  </Badge>
                </div>

                <div className="fg-visual-body">
                  {isEditing ? (
                    <div className="fg-inline-edit">
                      <input
                        value={editingName}
                        onChange={(e) => setEditingName(e.target.value)}
                        onKeyDown={(e) => {
                          if (e.key === 'Enter') void saveInline('device', id)
                          if (e.key === 'Escape') setEditingKey(null)
                        }}
                        maxLength={100}
                        autoFocus
                      />
                      <button type="button" disabled={busy || !editingName.trim()} onClick={() => void saveInline('device', id)} aria-label={t('common.save')}>
                        <Check size={14} />
                      </button>
                      <button type="button" onClick={() => setEditingKey(null)} aria-label={t('common.cancel')}>
                        <X size={14} />
                      </button>
                    </div>
                  ) : (
                    <div className="fg-visual-title">
                      <DeviceKindIcon deviceType={row.device_type} os={row.os} />
                      <strong>{name}</strong>
                    </div>
                  )}

                  <div className="fg-visual-meta">
                    <span>{[row.os, row.browser].filter(Boolean).join(' · ') || '—'}</span>
                    <span>
                      <Clock3 size={12} /> {formatRelativeTime(row.last_seen_at)}
                    </span>
                  </div>

                  <div className="fg-device-actions">
                    <button
                      type="button"
                      className="fg-device-btn"
                      onClick={() => {
                        setEditingKey(`dev-${id}`)
                        setEditingName(name)
                      }}
                    >
                      <Pencil size={13} />
                      <span>{t('pages.rename')}</span>
                    </button>
                    <button
                      type="button"
                      className="fg-device-btn fg-device-btn-danger"
                      disabled={busy}
                      onClick={() => setRevokeTarget({ kind: 'device', id, name })}
                    >
                      <ShieldAlert size={13} />
                      <span>{t('pages.revoke')}</span>
                    </button>
                  </div>
                </div>
              </Card>
            )
          })}
        </div>
      )}

      <Modal open={Boolean(revokeTarget)} onClose={() => setRevokeTarget(null)} title={t('sec.confirmRevoke')} icon={<ShieldAlert size={18} />} maxWidth={400}>
        <div className="fg-form-stack">
          <div className="fg-revoke-target">
            <strong>{revokeTarget?.name}</strong>
          </div>
          <div className="fg-modal-actions">
            <Button variant="ghost" onClick={() => setRevokeTarget(null)}>
              {t('common.cancel')}
            </Button>
            <Button variant="danger" loading={busy} onClick={() => void confirmRevoke()}>
              {t('sec.revokeTarget')}
            </Button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
