import { useCallback, useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { AlertTriangle, Bell, Check, CheckCheck, ChevronDown, CircleAlert, Clock3, KeyRound, Laptop, LoaderCircle, RefreshCw, ShieldAlert, X } from 'lucide-react'
import { api } from './api'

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

function endpoint(admin: boolean) { return admin ? '/notifications/admin' : '/notifications' }
function markEndpoint(admin: boolean, id: string) { return `${admin ? '/notifications/admin' : '/notifications'}/${id}/read` }

function EventIcon({ type }: { type: string }) {
  const value = type.toLowerCase()
  const Icon = value.includes('passkey') ? KeyRound : value.includes('device') ? Laptop : value.includes('risk') || value.includes('brute') || value.includes('alert') ? ShieldAlert : CircleAlert
  return <span className="notification-event-icon"><Icon size={17} /></span>
}

function timeAgo(value: string, language: string) {
  const seconds = Math.max(0, Math.floor((Date.now() - new Date(value).getTime()) / 1000))
  const units: [number, Intl.RelativeTimeFormatUnit][] = [[31536000, 'year'], [2592000, 'month'], [86400, 'day'], [3600, 'hour'], [60, 'minute']]
  const rtf = new Intl.RelativeTimeFormat(language, { numeric: 'auto' })
  for (const [size, unit] of units) if (seconds >= size) return rtf.format(-Math.floor(seconds / size), unit)
  return rtf.format(-seconds, 'second')
}

const viNotificationPhrases: Record<string, string> = {
  'Successful sign-in': 'Đăng nhập thành công', 'Successful Sign-In': 'Đăng nhập thành công', 'Login Success': 'Đăng nhập thành công',
  'Brute Force': 'Tấn công dò mật khẩu', 'High Risk Login': 'Đăng nhập rủi ro cao',
  'New Device': 'Thiết bị mới', 'Impossible Travel': 'Di chuyển bất khả thi',
  'Passkey Added': 'Đã thêm Passkey', 'Passkey Revoked': 'Đã thu hồi Passkey',
  'Recovery Used': 'Đã dùng khôi phục tài khoản', 'Account Locked': 'Tài khoản bị khóa',
  'Repeated authentication failures were detected for this account.': 'Phát hiện nhiều lần xác thực thất bại trên tài khoản này.',
  'The risk policy required additional verification or blocked authentication.': 'Chính sách rủi ro yêu cầu xác minh bổ sung hoặc đã chặn đăng nhập.',
  'A new device was observed for this account.': 'Phát hiện thiết bị mới truy cập tài khoản này.',
  'The account activity matched the impossible-travel detection rule.': 'Hoạt động tài khoản khớp với quy tắc phát hiện di chuyển bất khả thi.',
  'A passkey was registered on this account.': 'Một Passkey mới đã được đăng ký cho tài khoản này.',
  'A new passkey was added to your account.': 'Một Passkey mới đã được thêm vào tài khoản của bạn.',
  'A passkey was revoked on this account.': 'Một Passkey đã bị thu hồi khỏi tài khoản này.',
  'An account recovery method was used.': 'Phương thức khôi phục tài khoản đã được sử dụng.',
  'A security lockdown or account protection action was applied.': 'Đã áp dụng biện pháp khóa khẩn cấp hoặc bảo vệ tài khoản.',
  'A security event was recorded for this account.': 'Đã ghi nhận một sự kiện bảo mật trên tài khoản này.',
  'A new sign-in to your account succeeded using Passkey. If this was not you, review your account security.': 'Tài khoản của bạn vừa đăng nhập thành công bằng Passkey. Nếu không phải bạn, hãy kiểm tra bảo mật tài khoản.',
  'A new sign-in to your account succeeded using Password. If this was not you, review your account security.': 'Tài khoản của bạn vừa đăng nhập thành công bằng mật khẩu. Nếu không phải bạn, hãy kiểm tra bảo mật tài khoản.',
  'info': 'Thông tin', 'warning': 'Cảnh báo', 'critical': 'Nghiêm trọng', 'high': 'Cao', 'medium': 'Trung bình',
  'resolved': 'đã xử lý', 'open': 'đang mở', 'unknown': 'không xác định',
}

function localizeNotificationText(value: string, language: string, title = false, type?: string, severity?: string) {
  if (language !== 'vi') return value
  const kind = type?.replace(/^ADMIN_/, '').toUpperCase()
  if (!title && !type?.startsWith('ADMIN_') && kind === 'HIGH_RISK_LOGIN') return severity?.toLowerCase() === 'critical'
    ? 'Đăng nhập đã bị chặn do điểm rủi ro vượt ngưỡng. Hãy kiểm tra hoạt động tài khoản nếu đây không phải bạn.'
    : 'Chính sách rủi ro yêu cầu xác minh Passkey bổ sung trước khi đăng nhập.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'BRUTE_FORCE') {
    const count = value.match(/\((\d+) in the recent security window\)/i)?.[1]
    return `Phát hiện nhiều lần đăng nhập thất bại gần đây${count ? ` (${count} lần)` : ''}. Nếu không phải bạn, hãy kiểm tra và bảo vệ tài khoản.`
  }
  if (!title && !type?.startsWith('ADMIN_') && kind === 'ACCOUNT_LOCKED') return 'Quyền truy cập tài khoản đã bị khóa theo yêu cầu bảo vệ bảo mật.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'LOGIN_SUCCESS') return 'Tài khoản của bạn vừa đăng nhập thành công. Nếu không phải bạn, hãy kiểm tra hoạt động bảo mật.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'NEW_DEVICE') return 'Tài khoản vừa được truy cập từ một thiết bị mới. Nếu không phải bạn, hãy kiểm tra bảo mật tài khoản.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'IMPOSSIBLE_TRAVEL') return 'Phát hiện hoạt động đăng nhập có vị trí hoặc thời gian di chuyển bất thường. Hãy kiểm tra tài khoản.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'PASSKEY_ADDED') return 'Một Passkey mới đã được thêm vào tài khoản. Nếu không phải bạn, hãy thu hồi Passkey này.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'PASSKEY_REVOKED') return 'Một Passkey đã bị thu hồi khỏi tài khoản.'
  if (!title && !type?.startsWith('ADMIN_') && kind === 'RECOVERY_USED') return 'Phương thức khôi phục tài khoản đã được sử dụng. Nếu không phải bạn, hãy bảo vệ tài khoản ngay.'
  let result = viNotificationPhrases[value] ?? value
  if (title && result === value) {
    const match = value.match(/^(CRITICAL|WARNING|INFO)\s+-\s+(.+)$/i)
    if (match) {
      const severity = match[1].toLowerCase() === 'critical' ? 'Nghiêm trọng' : match[1].toLowerCase() === 'warning' ? 'Cảnh báo' : 'Thông tin'
      result = `${severity} · ${localizeNotificationText(match[2], language, true)}`
    } else if (value.startsWith('User signed in - ')) result = `Người dùng ${value.slice('User signed in - '.length)} đã đăng nhập`
    else {
      result = value.replace(/^ADMIN_/, '').replace(/_/g, ' ').replace(/\b\w/g, (letter) => letter.toUpperCase())
      result = viNotificationPhrases[result] ?? result
    }
  }
  const labels: Record<string, string> = {
    'Account:': 'Tài khoản:', 'Occurred:': 'Thời điểm:', 'Event:': 'Sự kiện:', 'Severity:': 'Mức độ:',
    'Details:': 'Chi tiết:', 'Status:': 'Trạng thái:', 'Method:': 'Phương thức:', 'IP address:': 'Địa chỉ IP:',
    'Device/browser:': 'Thiết bị/trình duyệt:', 'Login attempt:': 'Lần đăng nhập:',
    'BRUTE_FORCE': 'TẤN CÔNG DÒ MẬT KHẨU', 'HIGH_RISK_LOGIN': 'ĐĂNG NHẬP RỦI RO CAO',
    'NEW_DEVICE': 'THIẾT BỊ MỚI', 'IMPOSSIBLE_TRAVEL': 'DI CHUYỂN BẤT KHẢ THI',
    'PASSKEY_ADDED': 'ĐÃ THÊM PASSKEY', 'PASSKEY_REVOKED': 'ĐÃ THU HỒI PASSKEY',
    'RECOVERY_USED': 'ĐÃ DÙNG KHÔI PHỤC TÀI KHOẢN', 'ACCOUNT_LOCKED': 'TÀI KHOẢN BỊ KHÓA',
    'Emergency account lockdown completed.': 'Đã khóa khẩn cấp tài khoản.',
    'Emergency device lockdown completed.': 'Đã khóa khẩn cấp thiết bị.',
    'Additional Passkey verification required by Risk Engine V4:': 'Risk Engine V4 yêu cầu xác minh Passkey bổ sung:',
    'Additional verification required by Risk Engine V4:': 'Risk Engine V4 yêu cầu xác minh bổ sung:',
    'High-risk login blocked by Risk Engine V4:': 'Risk Engine V4 đã chặn đăng nhập rủi ro cao:',
    'Passkey login blocked by Risk Engine V4:': 'Risk Engine V4 đã chặn đăng nhập bằng Passkey do rủi ro cao:',
    'Password login blocked by Risk Engine V4:': 'Risk Engine V4 đã chặn đăng nhập bằng mật khẩu do rủi ro cao:',
    'Additional Passkey verification required by Risk Engine V2:': 'Risk Engine V4 yêu cầu xác minh Passkey bổ sung:',
    'Additional verification required by Risk Engine V2:': 'Risk Engine V4 yêu cầu xác minh bổ sung:',
    'High-risk login blocked by Risk Engine V2:': 'Risk Engine V4 đã chặn đăng nhập rủi ro cao:',
    'Passkey login blocked by Risk Engine V2:': 'Risk Engine V4 đã chặn đăng nhập bằng Passkey do rủi ro cao:',
    'Password login blocked by Risk Engine V2:': 'Risk Engine V4 đã chặn đăng nhập bằng mật khẩu do rủi ro cao:',
    'Passkey': 'Passkey', 'Password': 'Mật khẩu', 'Google': 'Google',
  }
  for (const [english, vietnamese] of Object.entries(labels)) result = result.replaceAll(english, vietnamese)
  return result.replace(/\bCRITICAL\b/g, 'NGHIÊM TRỌNG').replace(/\bWARNING\b/g, 'CẢNH BÁO').replace(/\bINFO\b/g, 'THÔNG TIN').replace(/\bresolved\b/gi, 'đã xử lý').replace(/\bopen\b/gi, 'đang mở')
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

  const load = useCallback(async (withItems: boolean) => {
    if (!sessionStorage.getItem('session_token') || document.hidden) return
    setError(false)
    try {
      if (withItems) setLoading(true)
      const response = await api.get<PageResponse>(base, { params: { limit: 6, offset: 0 } })
      setCount(response.data.unread_count)
      if (withItems) setItems(response.data.items)
    } catch { setError(true) } finally { if (withItems) setLoading(false) }
  }, [base])

  useEffect(() => {
    void load(false)
    const timer = window.setInterval(() => void load(false), 30000)
    const visible = () => { if (!document.hidden) void load(false) }
    document.addEventListener('visibilitychange', visible)
    return () => { window.clearInterval(timer); document.removeEventListener('visibilitychange', visible) }
  }, [load])

  useEffect(() => {
    if (!open) return
    void load(true)
    const outside = (event: PointerEvent) => { if (!root.current?.contains(event.target as Node)) setOpen(false) }
    const escape = (event: KeyboardEvent) => { if (event.key === 'Escape') setOpen(false) }
    document.addEventListener('pointerdown', outside)
    document.addEventListener('keydown', escape)
    return () => { document.removeEventListener('pointerdown', outside); document.removeEventListener('keydown', escape) }
  }, [open, load])

  async function markRead(item: NotificationItem) {
    if (item.is_read) return
    try { await api.patch(markEndpoint(admin, item.id)); await load(true) } catch { setError(true) }
  }
  async function markAll() {
    try { await api.patch(`${base}/read-all`); setCount(0); await load(true) } catch { setError(true) }
  }

  return <div className="notification-bell-wrap" ref={root}>
    <button className={`notification-bell ${open ? 'is-open' : ''}`} type="button" aria-label={t('notifications.title')} aria-expanded={open} onClick={() => setOpen(value => !value)}>
      <Bell size={19} />{count > 0 && <span className="notification-badge">{count > 99 ? '99+' : count}</span>}
    </button>
    {open && <section className="notification-popover" aria-label={t('notifications.title')}>
      <header className="notification-popover-head"><div><strong>{t('notifications.title')}</strong><span>{t('notifications.unreadCount', { count })}</span></div><button type="button" className="notification-icon-button" aria-label={t('notifications.close')} onClick={() => setOpen(false)}><X size={17} /></button></header>
      {count > 0 && <button type="button" className="notification-mark-all" onClick={() => void markAll()}><CheckCheck size={15} />{t('notifications.markAll')}</button>}
      {error && <div className="notification-inline-error" role="alert"><span>{t('notifications.failed')}</span><button type="button" onClick={() => void load(true)}>{t('notifications.retry')}</button></div>}
      <div className="notification-popover-list">
        {loading && !items.length ? <div className="notification-state"><LoaderCircle className="notification-spin" size={19} />{t('notifications.loading')}</div> : items.length ? items.map(item => <button type="button" key={item.id} className={`notification-item ${item.is_read ? 'read' : 'unread'}`} onClick={() => void markRead(item)}><EventIcon type={item.notification_type} /><span className="notification-item-copy"><span className="notification-item-title">{localizeNotificationText(item.title, i18n.language, true)}<small className={`notification-severity ${item.severity.toLowerCase()}`}>{localizeNotificationText(item.severity, i18n.language)}</small></span><span className="notification-item-message">{localizeNotificationText(item.message, i18n.language, false, item.notification_type, item.severity)}</span><span className="notification-time"><Clock3 size={12} />{timeAgo(item.created_at, i18n.language)}</span></span>{!item.is_read && <i className="notification-unread-dot" />}</button>) : <div className="notification-state"><Bell size={20} />{t('notifications.empty')}</div>}
      </div>
      <button type="button" className="notification-view-all" onClick={() => { setOpen(false); onNavigate(admin ? '/admin/notifications' : '/notifications') }}>{t('notifications.viewAll')}<ChevronDown size={15} className="notification-view-arrow" /></button>
    </section>}
  </div>
}

export function NotificationCenterPage({ admin }: { admin: boolean }) {
  const { t, i18n } = useTranslation()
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
  const refresh = useCallback(async (requestedPage = 1) => {
    setLoading(true); setError(false)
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
    } catch { setError(true) } finally { setLoading(false) }
  }, [base, filter])
  useEffect(() => { void refresh(page) }, [refresh, page])
  useEffect(() => { setSelectedIds([]) }, [page, filter])
  function changeFilter(next: 'all' | 'unread' | 'read') { setSelectedIds([]); setData(null); setPage(1); setFilter(next) }
  async function markRead(item: NotificationItem) {
    if (item.is_read) return
    try { await api.patch(markEndpoint(admin, item.id)); await refresh(page) } catch { setError(true) }
  }
  async function markAll() {
    try { await api.patch(`${base}/read-all`); await refresh(page) } catch { setError(true) }
  }
  const visibleItems = data?.items ?? []
  const allVisibleSelected = visibleItems.length > 0 && visibleItems.every(item => selectedIds.includes(item.id))
  function toggleSelected(id: string) { setSelectedIds(current => current.includes(id) ? current.filter(value => value !== id) : [...current, id]) }
  function toggleAllVisible() { setSelectedIds(allVisibleSelected ? [] : visibleItems.map(item => item.id)) }
  async function deleteSelected() {
    const ids = [...selectedIds]
    if (!ids.length) return
    setDeleting(true); setError(false)
    try {
      await api.delete(base, { data: { ids } })
      setSelectedIds([])
      setDeleteDialogOpen(false)
      const remainingOnPage = visibleItems.length - ids.filter(id => visibleItems.some(item => item.id === id)).length
      await refresh(remainingOnPage === 0 && page > 1 ? page - 1 : page)
    } catch { setError(true) } finally { setDeleting(false) }
  }
  const total = data?.total ?? 0
  const totalPages = Math.ceil(total / pageSize)
  const firstItem = total ? (page - 1) * pageSize + 1 : 0
  const lastItem = Math.min(page * pageSize, total)
  const visiblePages = totalPages <= 5 ? Array.from({ length: totalPages }, (_, index) => index + 1) : Array.from(new Set([1, page - 1, page, page + 1, totalPages].filter(value => value >= 1 && value <= totalPages))).sort((a, b) => a - b)
  return <section className="notification-center">
    <div className="notification-center-top"><div><span className="section-kicker">{admin ? t('notifications.adminSpace') : t('notifications.accountSpace')}</span><h2>{t('notifications.title')}</h2><p>{t('notifications.subtitle')}</p></div><div className="notification-center-count"><strong>{data?.total ?? '—'}</strong><span>{t('notifications.total')}</span></div></div>
    <div className="notification-toolbar"><div className="notification-filter" role="group" aria-label={t('notifications.filters')}><button className={filter === 'all' ? 'active' : ''} onClick={() => changeFilter('all')}>{t('notifications.all')}</button><button className={filter === 'unread' ? 'active' : ''} onClick={() => changeFilter('unread')}>{t('notifications.unread')}</button><button className={filter === 'read' ? 'active' : ''} onClick={() => changeFilter('read')}>{t('notifications.read')}</button></div><span className="notification-unread-summary">{t('notifications.unreadCount', { count: data?.unread_count ?? 0 })}</span>{Boolean(data?.unread_count) && <button className="notification-mark-all page-mark-all" onClick={() => void markAll()}><CheckCheck size={15} />{t('notifications.markAll')}</button>}</div>
    <div className="notification-bulk-toolbar"><label><input type="checkbox" checked={allVisibleSelected} disabled={loading || deleting || !visibleItems.length} onChange={toggleAllVisible} />{t('notifications.selectAll')}</label>{selectedIds.length > 0 && <><span>{t('notifications.selectedCount', { count: selectedIds.length })}</span><button type="button" className="notification-delete-selected" disabled={deleting} onClick={() => setDeleteDialogOpen(true)}>{t('notifications.deleteSelected')}</button></>}</div>
    {error && <div className="notification-page-error" role="alert"><span>{t('notifications.failed')}</span><button type="button" onClick={() => void refresh(page)}><RefreshCw size={15} />{t('notifications.retry')}</button></div>}
    <div className="notification-page-list">{data?.items.map(item => <article key={item.id} className={`notification-page-item ${item.is_read ? 'read' : 'unread'}`}><label className="notification-select"><input aria-label={t('notifications.selectItem')} type="checkbox" checked={selectedIds.includes(item.id)} disabled={deleting} onChange={() => toggleSelected(item.id)} /></label><EventIcon type={item.notification_type} /><div className="notification-page-copy"><div className="notification-page-title"><strong>{localizeNotificationText(item.title, i18n.language, true)}</strong><small className={`notification-severity ${item.severity.toLowerCase()}`}>{localizeNotificationText(item.severity, i18n.language)}</small></div><p>{localizeNotificationText(item.message, i18n.language, false, item.notification_type, item.severity)}</p><span className="notification-time"><Clock3 size={13} />{timeAgo(item.created_at, i18n.language)}</span></div>{!item.is_read && <button className="notification-read-button" type="button" onClick={() => void markRead(item)}><Check size={15} />{t('notifications.markRead')}</button>}</article>)}
      {loading && <div className="notification-state"><LoaderCircle className="notification-spin" size={20} />{t('notifications.loading')}</div>}
      {!loading && !error && !data?.items.length && <div className="notification-empty"><span><Bell size={25} /></span><strong>{filter === 'unread' ? t('notifications.noUnread') : t('notifications.empty')}</strong><p>{t('notifications.emptyCopy')}</p></div>}
    </div>
    {totalPages > 1 && <nav className="notification-pagination" aria-label={t('notifications.pagination')}>
      <span className="notification-range">{t('notifications.showing', { from: firstItem, to: lastItem, total })}</span>
      <div className="notification-page-controls">
        <button type="button" className="notification-page-arrow" disabled={loading || page <= 1} onClick={() => setPage(value => Math.max(1, value - 1))}>{t('notifications.previous')}</button>
        {visiblePages.map((number, index) => <span className="notification-page-slot" key={number}>{index > 0 && number - visiblePages[index - 1] > 1 && <span className="notification-ellipsis">…</span>}<button type="button" aria-current={page === number ? 'page' : undefined} aria-label={t('notifications.goToPage', { page: number })} className={`notification-page-number ${page === number ? 'active' : ''}`} disabled={loading} onClick={() => setPage(number)}>{number}</button></span>)}
        <button type="button" className="notification-page-arrow" disabled={loading || page >= totalPages} onClick={() => setPage(value => Math.min(totalPages, value + 1))}>{t('notifications.next')}</button>
      </div>
    </nav>}
    {deleteDialogOpen && selectedIds.length > 0 && <div className="notification-delete-overlay" onMouseDown={event => { if (event.target === event.currentTarget && !deleting) setDeleteDialogOpen(false) }}><section className="notification-delete-dialog" role="dialog" aria-modal="true" aria-labelledby="notification-delete-title" aria-describedby="notification-delete-description"><span className="notification-delete-icon"><AlertTriangle size={22} /></span><h2 id="notification-delete-title">{t('notifications.confirmDeleteTitle')}</h2><p className="notification-delete-message">{t('notifications.confirmDeleteMessage', { count: selectedIds.length })}</p><p id="notification-delete-description" className="notification-delete-description">{t('notifications.confirmDeleteDescription')}</p>{error && <p className="notification-delete-error" role="alert">{t('notifications.failed')}</p>}<div className="notification-delete-actions"><button type="button" className="notification-delete-cancel" disabled={deleting} onClick={() => setDeleteDialogOpen(false)}>{t('notifications.cancelDelete')}</button><button type="button" className="notification-delete-confirm" disabled={deleting || selectedIds.length === 0} onClick={() => void deleteSelected()}>{deleting ? t('notifications.deleting') : t('notifications.confirmDelete')}</button></div></section></div>}
  </section>
}
