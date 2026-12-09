import { type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import i18n from '../i18n'
import { EmptyState } from './ui'
import { formatRelativeTime } from '../utils/security'

export function DataTable({
  rows,
  columns,
  renderActions,
  compact = false,
  variant = 'default',
  userLoginHistory = false,
  onRowClick,
}: {
  rows: Record<string, unknown>[]
  columns: string[]
  renderActions?: (row: Record<string, unknown>) => ReactNode
  compact?: boolean
  variant?: 'default' | 'users'
  userLoginHistory?: boolean
  onRowClick?: (row: Record<string, unknown>) => void
}) {
  const { t } = useTranslation()
  if (!rows.length) return <EmptyState title={t('pages.noData')} />

  const displayValue = (value: unknown) => {
    if (typeof value === 'boolean') return t(`pages.status_${value}`)
    if (typeof value === 'string') {
      const normalized = value.toLowerCase().replaceAll('-', '_').replaceAll(' ', '_')
      const key = `pages.status_${normalized}`
      return i18n.exists(key) ? t(key) : value
    }
    return String(value)
  }

  const statusClass = (column: string, value: unknown) => {
    if (value == null) return ''
    const normalized = String(value).toLowerCase().replaceAll('-', '_').replaceAll(' ', '_')
    if (column === 'risk_level' || column === 'severity') return `table-badge ${normalized}`
    if (column === 'status' && variant === 'users') {
      return `table-badge status-badge ${
        ['active'].includes(normalized)
          ? 'positive'
          : ['disabled', 'locked'].includes(normalized)
            ? 'negative'
            : normalized === 'pending'
              ? 'warning'
              : 'neutral'
      }`
    }
    if (['status', 'decision', 'active', 'is_read', 'recognized', 'step_up_completed'].includes(column)) {
      return `table-badge ${
        ['success', 'active', 'allow', 'true', 'verified', 'read'].includes(normalized)
          ? 'positive'
          : ['failed', 'blocked', 'deny', 'false', 'locked', 'critical'].includes(normalized)
            ? 'negative'
            : ['pending', 'step_up', 'step_up_required', 'warning'].includes(normalized)
              ? 'warning'
              : 'neutral'
      }`
    }
    return ''
  }

  const formatCell = (column: string, value: unknown, row: Record<string, unknown>) => {
    if (value == null || value === '') return '—'
    if (column === 'location_score' && typeof value === 'number') return `${value} / 15`
    if (column === 'score' && row.score_available !== true) return '—'
    if (typeof value === 'object') return t('pages.viewDetails')
    if (['created_at', 'last_seen_at', 'last_active_at', 'last_used_at', 'last_login_at', 'expires_at', 'activated_at', 'lookup_timestamp'].includes(column)) {
      return formatRelativeTime(value)
    }
    const rendered = column === 'score' && typeof value === 'number' ? `${Math.round(value)}/${String(row.score_max ?? 100)}` : displayValue(value)
    const normalizedUserLoginStatus = userLoginHistory && column === 'status' ? String(value).toLowerCase().replaceAll('-', '_').replaceAll(' ', '_') : ''
    const userLoginStatusBadge = normalizedUserLoginStatus === 'success' || normalizedUserLoginStatus === 'failed'
    const badge = compact || (variant === 'users' && column === 'status') || userLoginStatusBadge || ['risk_level', 'severity', 'decision'].includes(column) ? statusClass(column, value) : ''
    return badge ? <span className={badge}>{rendered}</span> : rendered
  }

  return (
    <div className={`table-scroll${compact ? ' table-scroll-compact' : ''}${variant === 'users' ? ' users-table' : ''}`}>
      <table>
        <thead>
          <tr>
            {columns.map((column) => (
              <th key={column}>{i18n.exists(`pages.column_${column}`) ? t(`pages.column_${column}`) : column.replaceAll('_', ' ')}</th>
            ))}
            {renderActions && <th>{t('pages.tableActions')}</th>}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, index) => (
            <tr
              key={String(row.id ?? index)}
              className={onRowClick ? 'fg-table-row-clickable' : undefined}
              onClick={onRowClick ? () => onRowClick(row) : undefined}
            >
              {columns.map((column) => (
                <td
                  key={column}
                  className={`${['created_at', 'last_seen_at', 'last_active_at'].includes(column) ? 'table-date-cell ' : ''}${
                    variant === 'users' && column === 'username' ? 'users-table-username' : ''
                  }${variant === 'users' && column === 'email' ? 'users-table-email' : ''}`}
                >
                  {formatCell(column, row[column], row)}
                </td>
              ))}
              {renderActions && (
                <td className="actions-cell" onClick={(e) => e.stopPropagation()}>
                  {renderActions(row)}
                </td>
              )}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}
