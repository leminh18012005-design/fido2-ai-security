import { useCallback, useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion'
import { AlertTriangle, Bell, Check, CheckCheck, ChevronDown, CircleAlert, Clock3, KeyRound, Laptop, LoaderCircle, RefreshCw, ShieldAlert, Trash2, X } from 'lucide-react'
import { api } from './api'
import { Badge, Button, EmptyState, Modal, Skeleton, Tabs } from './components/ui'

type NotificationItem = {
  id: string
  title: string
  message: string
  notification_type: string
  severity: string
  is_read: boolean
  created_at: string
  target?: string | null
}
type PageResponse = { items: NotificationItem[]; total: number; unread_count: number; limit: number; offset: number }

function endpoint(admin: boolean) {
  return admin ? '/notifications/admin' : '/notifications'
}
function markEndpoint(admin: boolean, id: string) {
  return `${admin ? '/notifications/admin' : '/notifications'}/${id}/read`
}

function EventIcon({ type }: { type: string }) {
  const value = type.toLowerCase()
  const Icon = value.includes('passkey') ? KeyRound : value.includes('device') ? Laptop : value.includes('risk') || value.includes('brute') || value.includes('alert') ? ShieldAlert : CircleAlert
  return (
    <span className="notification-event-icon">
      <Icon size={17} />
    </span>
  )
}

function timeAgo(value: string, language: string) {
  const seconds = Math.max(0, Math.floor((Date.now() - new Date(value).getTime()) / 1000))
  const units: [number, Intl.RelativeTimeFormatUnit][] = [
    [31536000, 'year'],
    [2592000, 'month'],
    [86400, 'day'],
    [3600, 'hour'],
    [60, 'minute'],
  ]
  const rtf = new Intl.RelativeTimeFormat(language, { numeric: 'auto' })
  for (const [size, unit] of units) if (seconds >= size) return rtf.format(-Math.floor(seconds / size), unit)
  return rtf.format(-seconds, 'second')
}

const viNotificationPhrases: Record<string, string> = {
  'Successful sign-in': 'Đăng nhập thành công',
  'Successful Sign-In': 'Đăng nhập thành công',
  'Login Success': 'Đăng nhập thành công',
  'Brute Force': 'Tấn công dò mật khẩu',
  'High Risk Login': 'Đăng nhập rủi ro cao',
  'New Device': 'Thiết bị mới',
  'Impossible Travel': 'Di chuyển bất khả thi',
  'Passkey Added': 'Đã thêm Passkey',
  'Passkey Revoked': 'Đã thu hồi Passkey',
  'Recovery Used': 'Khôi phục tài khoản',
  'Account Locked': 'Tài khoản bị khóa',
  info: 'Thông tin',
  warning: 'Cảnh báo',
  critical: 'Nghiêm trọng',
  high: 'Cao',
  medium: 'Trung bình',
}

function localizeNotificationText(value: string, language: string, title = false, type?: string, severity?: string) {
  if (language !== 'vi') return value
  const kind = type?.replace(/^ADMIN_/, '').toUpperCase()
  if (!title && !type?.startsWith('ADMIN_') && kind === 'HIGH_RISK_LOGIN') {
    return severity?.toLowerCase() === 'critical' ? 'Đăng nhập bị chặn do vượt ngưỡng rủi ro.' : 'Yêu cầu xác minh Passkey bổ sung.'
  }
  if (!title && !type?.startsWith('ADMIN_') && kind === 'BRUTE_FORCE') return 'Phát hiện nhiều lần đăng nhập thất bại.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'ACCOUNT_LOCKED') return 'Tài khoản đã bị khóa bảo mật.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'LOGIN_SUCCESS') return 'Đăng nhập thành công.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'NEW_DEVICE') return 'Truy cập từ thiết bị mới.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'IMPOSSIBLE_TRAVEL') return 'Vị trí đăng nhập bất thường.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'PASSKEY_ADDED') return 'Đã thêm Passkey mới.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'PASSKEY_REVOKED') return 'Đã thu hồi Passkey.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'RECOVERY_USED') return 'Đã sử dụng mã khôi phục.'

  let result = viNotificationPhrases[value] ?? value
  if (title && result === value) {
    const match = value.match(/^(CRITICAL|WARNING|INFO)\s+-\s+(.+)$/i)
    if (match) {
      const sev = match[1].toLowerCase() === 'critical' ? 'Nghiêm trọng' : match[1].toLowerCase() === 'warning' ? 'Cảnh báo' : 'Thông tin'
      result = `${sev} · ${localizeNotificationText(match[2], language, true)}`
    } else if (value.startsWith('User signed in - ')) {
      result = `${value.slice('User signed in - '.length)}`
    } else {
      result = value.replace(/^ADMIN_/, '').replace(/_/g, ' ').replace(/\b\w/g, (letter) => letter.toUpperCase())
      result = viNotificationPhrases[result] ?? result
    }
  }
  return result
}

export function NotificationBell({ admin, onNavigate }: { admin: boolean; onNavigate: (path: string) => void }) {
  const { t, i18n } = useTranslation()
  const [open, setOpen] = useState(false)
  const [items, setItems] = useState<NotificationItem[]>([])
  const [count, setCount] = useState(0)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState(false)
  const root = useRef<HTMLDivElement>(null)
  const base = endpoint(admin)

  const load = useCallback(
    async (withItems: boolean) => {
      if (!sessionStorage.getItem('session_token') || document.hidden) return
      setError(false)
      try {
        if (withItems) setLoading(true)
        const response = await api.get<PageResponse>(base, { params: { limit: 6, offset: 0 } })
        setCount(response.data.unread_count)
        if (withItems) setItems(response.data.items)
      } catch {
        setError(true)
      } finally {
        if (withItems) setLoading(false)
      }
    },
    [base],
  )

  useEffect(() => {
    void load(false)
    const timer = window.setInterval(() => void load(false), 30000)
    const visible = () => {
      if (!document.hidden) void load(false)
    }
    document.addEventListener('visibilitychange', visible)
    return () => {
      window.clearInterval(timer)
      document.removeEventListener('visibilitychange', visible)
    }
  }, [load])

  useEffect(() => {
    if (!open) return
    void load(true)
    const outside = (event: PointerEvent) => {
      if (!root.current?.contains(event.target as Node)) setOpen(false)
    }
    const escape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpen(false)
    }
    document.addEventListener('pointerdown', outside)
    document.addEventListener('keydown', escape)
    return () => {
      document.removeEventListener('pointerdown', outside)
      document.removeEventListener('keydown', escape)
    }
  }, [open, load])

  async function markRead(item: NotificationItem) {
    if (item.is_read) return
    try {
      await api.patch(markEndpoint(admin, item.id))
      await load(true)
    } catch {
      setError(true)
    }
  }
  async function markAll() {
    try {
      await api.patch(`${base}/read-all`)
      setCount(0)
      await load(true)
    } catch {
      setError(true)
    }
  }

  return (
    <div className="notification-bell-wrap" ref={root}>
      <button
        className={`notification-bell ${open ? 'is-open' : ''}`}
        type="button"
        aria-label={t('notifications.title')}
        aria-expanded={open}
        onClick={() => setOpen((value) => !value)}
      >
        <Bell size={18} />
        {count > 0 && <span className="notification-badge">{count > 99 ? '99+' : count}</span>}
      </button>
      {open && (
        <section className="notification-popover" aria-label={t('notifications.title')}>
          <header className="notification-popover-head">
            <div>
              <strong>{t('notifications.title')}</strong>
              <span>{t('notifications.unreadCount', { count })}</span>
            </div>
            <button type="button" className="notification-icon-button" aria-label={t('notifications.close')} onClick={() => setOpen(false)}>
              <X size={16} />
            </button>
          </header>
          {count > 0 && (
            <button type="button" className="notification-mark-all" onClick={() => void markAll()}>
              <CheckCheck size={15} />
              {t('notifications.markAll')}
            </button>
          )}
          {error && (
            <div className="notification-inline-error" role="alert">
              <span>{t('notifications.failed')}</span>
              <button type="button" onClick={() => void load(true)}>
                {t('notifications.retry')}
              </button>
            </div>
          )}
          <div className="notification-popover-list">
            {loading && !items.length ? (
              <div className="notification-state">
                <LoaderCircle className="notification-spin" size={19} />
              </div>
            ) : items.length ? (
              items.map((item) => (
                <button type="button" key={item.id} className={`notification-item ${item.is_read ? 'read' : 'unread'}`} onClick={() => void markRead(item)}>
                  <EventIcon type={item.notification_type} />
                  <span className="notification-item-copy">
                    <span className="notification-item-title">
                      {localizeNotificationText(item.title, i18n.language, true)}
                      <small className={`notification-severity ${item.severity.toLowerCase()}`}>{localizeNotificationText(item.severity, i18n.language)}</small>
                    </span>
                    <span className="notification-item-message">
                      {localizeNotificationText(item.message, i18n.language, false, item.notification_type, item.severity)}
                    </span>
                    <span className="notification-time">
                      <Clock3 size={12} />
                      {timeAgo(item.created_at, i18n.language)}
                    </span>
                  </span>
                  {!item.is_read && <i className="notification-unread-dot" />}
                </button>
              ))
            ) : (
              <div className="notification-state">
                <Bell size={20} />
                {t('notifications.empty')}
              </div>
            )}
          </div>
          <button
            type="button"
            className="notification-view-all"
            onClick={() => {
              setOpen(false)
              onNavigate(admin ? '/admin/notifications' : '/notifications')
            }}
          >
            {t('notifications.viewAll')}
            <ChevronDown size={15} className="notification-view-arrow" />
          </button>
        </section>
      )}
    </div>
  )
}

export function NotificationCenterPage({ admin }: { admin: boolean }) {
  const { t, i18n } = useTranslation()
  const reduced = useReducedMotion()
  const [filter, setFilter] = useState<'all' | 'unread' | 'read'>('all')
  const [data, setData] = useState<PageResponse | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState(false)
  const [page, setPage] = useState(1)
  const [selectedIds, setSelectedIds] = useState<string[]>([])
  const [deleteDialogOpen, setDeleteDialogOpen] = useState(false)
  const [deleting, setDeleting] = useState(false)
  const pageSize = 10
  const base = endpoint(admin)

  const refresh = useCallback(
    async (requestedPage = 1) => {
      setLoading(true)
      setError(false)
      try {
        const response = await api.get<PageResponse>(base, { params: { filter, limit: pageSize, offset: (requestedPage - 1) * pageSize } })
        const totalPages = Math.max(1, Math.ceil(response.data.total / pageSize))
        const validPage = Math.min(requestedPage, totalPages)
        if (validPage !== requestedPage) {
          setPage(validPage)
          const lastPage = await api.get<PageResponse>(base, { params: { filter, limit: pageSize, offset: (validPage - 1) * pageSize } })
          setData(lastPage.data)
        } else {
          setData(response.data)
        }
      } catch {
        setError(true)
      } finally {
        setLoading(false)
      }
    },
    [base, filter],
  )

  useEffect(() => {
    void refresh(page)
  }, [refresh, page])

  useEffect(() => {
    setSelectedIds([])
  }, [page, filter])

  function changeFilter(next: 'all' | 'unread' | 'read') {
    setSelectedIds([])
    setPage(1)
    setFilter(next)
  }

  async function markRead(item: NotificationItem) {
    if (item.is_read) return
    try {
      await api.patch(markEndpoint(admin, item.id))
      await refresh(page)
    } catch {
      setError(true)
    }
  }

  async function markAll() {
    try {
      await api.patch(`${base}/read-all`)
      await refresh(page)
    } catch {
      setError(true)
    }
  }

  const visibleItems = data?.items ?? []
  const allVisibleSelected = visibleItems.length > 0 && visibleItems.every((item) => selectedIds.includes(item.id))
  function toggleSelected(id: string) {
    setSelectedIds((current) => (current.includes(id) ? current.filter((value) => value !== id) : [...current, id]))
  }
  function toggleAllVisible() {
    setSelectedIds(allVisibleSelected ? [] : visibleItems.map((item) => item.id))
  }

  async function deleteSelected() {
    const ids = [...selectedIds]
    if (!ids.length) return
    setDeleting(true)
    setError(false)
    try {
      await api.delete(base, { data: { ids } })
      setSelectedIds([])
      setDeleteDialogOpen(false)
      const remainingOnPage = visibleItems.length - ids.filter((id) => visibleItems.some((item) => item.id === id)).length
      await refresh(remainingOnPage === 0 && page > 1 ? page - 1 : page)
    } catch {
      setError(true)
    } finally {
      setDeleting(false)
    }
  }

  const total = data?.total ?? 0
  const totalPages = Math.ceil(total / pageSize)
  const visiblePages =
    totalPages <= 5
      ? Array.from({ length: totalPages }, (_, index) => index + 1)
      : Array.from(new Set([1, page - 1, page, page + 1, totalPages].filter((value) => value >= 1 && value <= totalPages))).sort((a, b) => a - b)

  const severityTone = (severity: string) => {
    const s = severity.toLowerCase()
    if (s === 'critical') return 'critical' as const
    if (s === 'high') return 'high' as const
    if (s === 'warning' || s === 'medium') return 'guarded' as const
    return 'info' as const
  }

  return (
    <section className="fg-card fg-notif-card">
      {/* Single Unified Toolbar */}
      <div className="fg-notif-bar">
        <div className="fg-notif-bar-left">
          <Tabs
            items={[
              { id: 'all', label: t('notifications.all'), badge: data?.total ?? 0 },
              { id: 'unread', label: t('notifications.unread'), badge: data?.unread_count ?? 0 },
              { id: 'read', label: t('notifications.read') },
            ]}
            activeId={filter}
            onChange={(id) => changeFilter(id as 'all' | 'unread' | 'read')}
          />
          <strong className="fg-notif-big-count">{data?.unread_count ?? 0}</strong>
        </div>

        <div className="fg-notif-bar-actions">
          <label className="fg-select-all">
            <input type="checkbox" checked={allVisibleSelected} disabled={loading || deleting || !visibleItems.length} onChange={toggleAllVisible} />
            <span>{t('notifications.selectAll')}</span>
          </label>
          {Boolean(data?.unread_count) && (
            <Button size="sm" variant="secondary" icon={<CheckCheck size={14} />} onClick={() => void markAll()}>
              {t('notifications.markAll')}
            </Button>
          )}
          {selectedIds.length > 0 && (
            <Button size="sm" variant="danger" icon={<Trash2 size={14} />} loading={deleting} onClick={() => setDeleteDialogOpen(true)}>
              {selectedIds.length}
            </Button>
          )}
        </div>
      </div>

      {error && (
        <div className="notification-page-error" role="alert">
          <span>{t('notifications.failed')}</span>
          <button type="button" onClick={() => void refresh(page)}>
            <RefreshCw size={14} />
            {t('notifications.retry')}
          </button>
        </div>
      )}

      {loading ? (
        <Skeleton variant="row" count={5} />
      ) : !visibleItems.length ? (
        <EmptyState title={filter === 'unread' ? t('notifications.noUnread') : t('notifications.empty')} />
      ) : (
        <div className="fg-notif-list">
          <AnimatePresence>
            {visibleItems.map((item) => (
              <motion.article
                layout={!reduced}
                key={item.id}
                initial={reduced ? false : { opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={reduced ? undefined : { opacity: 0, x: 24 }}
                transition={{ duration: 0.22 }}
                className={`fg-notif-item ${item.is_read ? 'is-read' : 'is-unread'}`}
              >
                <label className="notification-select">
                  <input aria-label={t('notifications.selectItem')} type="checkbox" checked={selectedIds.includes(item.id)} disabled={deleting} onChange={() => toggleSelected(item.id)} />
                </label>
                <EventIcon type={item.notification_type} />
                <div className="fg-notif-copy">
                  <div className="fg-notif-title">
                    <strong>{localizeNotificationText(item.title, i18n.language, true)}</strong>
                    <Badge tone={severityTone(item.severity)}>{localizeNotificationText(item.severity, i18n.language)}</Badge>
                  </div>
                  <p className="fg-one-line">{localizeNotificationText(item.message, i18n.language, false, item.notification_type, item.severity)}</p>
                  <span className="notification-time">
                    <Clock3 size={12} />
                    {timeAgo(item.created_at, i18n.language)}
                  </span>
                </div>
                {!item.is_read && (
                  <Button size="sm" variant="ghost" icon={<Check size={14} />} onClick={() => void markRead(item)}>
                    {t('notifications.markRead')}
                  </Button>
                )}
              </motion.article>
            ))}
          </AnimatePresence>
        </div>
      )}

      {totalPages > 1 && (
        <nav className="notification-pagination" aria-label={t('notifications.pagination')}>
          <div className="notification-page-controls">
            <button type="button" className="notification-page-arrow" disabled={loading || page <= 1} onClick={() => setPage((v) => Math.max(1, v - 1))}>
              {t('notifications.previous')}
            </button>
            {visiblePages.map((number, index) => (
              <span className="notification-page-slot" key={number}>
                {index > 0 && number - visiblePages[index - 1] > 1 && <span className="notification-ellipsis">…</span>}
                <button
                  type="button"
                  aria-current={page === number ? 'page' : undefined}
                  className={`notification-page-number ${page === number ? 'active' : ''}`}
                  disabled={loading}
                  onClick={() => setPage(number)}
                >
                  {number}
                </button>
              </span>
            ))}
            <button type="button" className="notification-page-arrow" disabled={loading || page >= totalPages} onClick={() => setPage((v) => Math.min(totalPages, v + 1))}>
              {t('notifications.next')}
            </button>
          </div>
        </nav>
      )}

      <Modal open={deleteDialogOpen && selectedIds.length > 0} onClose={() => !deleting && setDeleteDialogOpen(false)} title={t('notifications.confirmDeleteTitle')} icon={<AlertTriangle size={18} />} maxWidth={400}>
        <div className="fg-form-stack">
          <div className="fg-revoke-target">
            <strong>{t('notifications.selectedCount', { count: selectedIds.length })}</strong>
          </div>
          <div className="fg-modal-actions">
            <Button variant="ghost" disabled={deleting} onClick={() => setDeleteDialogOpen(false)}>
              {t('notifications.cancelDelete')}
            </Button>
            <Button variant="danger" loading={deleting} onClick={() => void deleteSelected()}>
              {t('notifications.confirmDelete')}
            </Button>
          </div>
        </div>
      </Modal>
    </section>
  )
}
