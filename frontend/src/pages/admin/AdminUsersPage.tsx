import { useState } from 'react'
import { Search, ShieldAlert } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, EmptyState, Modal, Skeleton } from '../../components/ui'
import { formatRelativeTime } from '../../utils/security'

type AdminUsersPageProps = {
  loading: boolean
  busy: boolean
  users: Record<string, unknown>[]
  search: string
  onSearchChange: (val: string) => void
  onChangeStatus: (id: string, status: string) => Promise<void>
}

const STATUS_TONE: Record<string, 'low' | 'guarded' | 'critical' | 'neutral'> = {
  active: 'low',
  pending: 'guarded',
  locked: 'critical',
  disabled: 'neutral',
}

export function AdminUsersPage({ loading, busy, users, search, onSearchChange, onChangeStatus }: AdminUsersPageProps) {
  const { t } = useTranslation()
  const [pendingChange, setPendingChange] = useState<{ id: string; username: string; from: string; to: string } | null>(null)

  async function confirmStatusChange() {
    if (!pendingChange) return
    const target = pendingChange
    setPendingChange(null)
    await onChangeStatus(target.id, target.to)
  }

  return (
    <div className="fg-stack">
      <div className="fg-search-wrap">
        <Search size={16} className="fg-search-icon" aria-hidden="true" />
        <input
          className="fg-search-input"
          aria-label={t('ui.searchUsersLabel')}
          placeholder={t('pages.searchUsers')}
          value={search}
          onChange={(e) => onSearchChange(e.target.value)}
        />
      </div>

      {loading ? (
        <Skeleton variant="row" count={5} />
      ) : users.length === 0 ? (
        <EmptyState title={t('pages.noData')} />
      ) : (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th>{t('pages.column_username')}</th>
                <th>{t('pages.column_email')}</th>
                <th>{t('pages.column_role')}</th>
                <th>{t('pages.column_failed_attempts')}</th>
                <th>{t('pages.column_last_login_at')}</th>
                <th>{t('pages.column_status')}</th>
              </tr>
            </thead>
            <tbody>
              {users.map((row) => {
                const id = String(row.id)
                const username = String(row.username ?? '—')
                const role = String(row.role ?? 'user').toLowerCase()
                const status = String(row.status ?? 'active').toLowerCase()
                const failed = Number(row.failed_attempts ?? 0)
                return (
                  <tr key={id}>
                    <td>
                      <div className="fg-user-cell">
                        <span className="fg-user-mini-avatar">{username.slice(0, 2).toUpperCase()}</span>
                        <strong>{username}</strong>
                      </div>
                    </td>
                    <td className="fg-muted-cell">{String(row.email ?? '—')}</td>
                    <td>
                      <Badge tone={role === 'admin' ? 'violet' : 'neutral'}>{role}</Badge>
                    </td>
                    <td>
                      <Badge tone={failed >= 3 ? 'critical' : failed > 0 ? 'guarded' : 'neutral'}>{failed}</Badge>
                    </td>
                    <td>{formatRelativeTime(row.last_login_at)}</td>
                    <td>
                      <select
                        className={`fg-status-select fg-status-select-${STATUS_TONE[status] ?? 'neutral'}`}
                        aria-label={t('ui.changeStatusFor', { user: username })}
                        value={status}
                        disabled={busy}
                        onChange={(e) => {
                          const next = e.target.value
                          if (next !== status) setPendingChange({ id, username, from: status, to: next })
                        }}
                      >
                        <option value="active">{t('pages.status_active')}</option>
                        <option value="locked">{t('pages.status_locked')}</option>
                        <option value="disabled">{t('pages.status_disabled')}</option>
                        <option value="pending">{t('pages.status_pending')}</option>
                      </select>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      )}

      <Modal open={Boolean(pendingChange)} onClose={() => setPendingChange(null)} title={t('adm.confirmStatus')} icon={<ShieldAlert size={18} />} maxWidth={400}>
        {pendingChange && (
          <div className="fg-form-stack">
            <div className="fg-revoke-target">
              <strong>@{pendingChange.username}</strong>
              <div className="fg-status-arrow">
                <Badge tone={STATUS_TONE[pendingChange.from] ?? 'neutral'}>{t(`pages.status_${pendingChange.from}`)}</Badge>
                <span>→</span>
                <Badge tone={STATUS_TONE[pendingChange.to] ?? 'neutral'}>{t(`pages.status_${pendingChange.to}`)}</Badge>
              </div>
            </div>
            <div className="fg-modal-actions">
              <Button variant="ghost" onClick={() => setPendingChange(null)}>
                {t('common.cancel')}
              </Button>
              <Button variant="primary" loading={busy} onClick={() => void confirmStatusChange()}>
                {t('common.save')}
              </Button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
