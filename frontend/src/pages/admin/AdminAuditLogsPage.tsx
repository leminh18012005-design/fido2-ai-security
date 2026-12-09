import { useState } from 'react'
import { Eye } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Drawer, EmptyState, Skeleton } from '../../components/ui'
import { formatRelativeTime } from '../../utils/security'

type AdminAuditLogsPageProps = {
  loading: boolean
  rows: Record<string, unknown>[]
}

export function AdminAuditLogsPage({ loading, rows }: AdminAuditLogsPageProps) {
  const { t } = useTranslation()
  const [selected, setSelected] = useState<Record<string, unknown> | null>(null)

  if (loading) {
    return <Skeleton variant="row" count={6} />
  }

  if (rows.length === 0) {
    return <EmptyState title={t('pages.noData')} />
  }

  const actionTone = (action: string) => {
    const a = action.toLowerCase()
    if (a.includes('lock') || a.includes('revok') || a.includes('block') || a.includes('fail')) return 'critical' as const
    if (a.includes('update') || a.includes('change')) return 'guarded' as const
    return 'info' as const
  }

  return (
    <>
      <div className="table-scroll">
        <table>
          <thead>
            <tr>
              <th>{t('sec.time')}</th>
              <th>{t('pages.column_actor_id')}</th>
              <th>{t('pages.column_action')}</th>
              <th>{t('pages.column_ip_address')}</th>
              <th>{t('pages.tableActions')}</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((row, idx) => {
              const action = String(row.action ?? '—')
              const actor = row.actor_id ? `${String(row.actor_id).slice(0, 8)}…` : 'system'
              return (
                <tr key={String(row.id ?? idx)}>
                  <td>{formatRelativeTime(row.created_at)}</td>
                  <td>
                    <code>{actor}</code>
                  </td>
                  <td>
                    <Badge tone={actionTone(action)}>{action}</Badge>
                  </td>
                  <td>{String(row.ip_address ?? '—')}</td>
                  <td>
                    <button
                      type="button"
                      className="fg-icon-action"
                      aria-label={t('pages.viewDetails')}
                      title={t('pages.viewDetails')}
                      onClick={() => setSelected(row)}
                    >
                      <Eye size={14} />
                    </button>
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </div>

      <Drawer open={Boolean(selected)} onClose={() => setSelected(null)} title={t('pages.viewDetails')}>
        {selected && (
          <div className="fg-drawer-kv">
            {Object.entries(selected).map(([k, v]) => (
              <div key={k} className="fg-drawer-row">
                <span>{k}</span>
                {typeof v === 'object' && v !== null ? (
                  <details open className="fg-json-collapse">
                    <summary>{t('pages.viewDetails')}</summary>
                    <pre className="fg-json-pretty">{JSON.stringify(v, null, 2)}</pre>
                  </details>
                ) : (
                  <b>{String(v ?? '—')}</b>
                )}
              </div>
            ))}
          </div>
        )}
      </Drawer>
    </>
  )
}
