import { useState } from 'react'
import { Clock3, Cpu, Plus } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card, EmptyState, Modal, Skeleton } from '../../components/ui'
import { formatRelativeTime } from '../../utils/security'

type AdminModelsPageProps = {
  loading: boolean
  busy: boolean
  rows: Record<string, unknown>[]
  modalOpen: boolean
  onCloseModal: () => void
  onCreate: (payload: { name: string; version: string; algorithm: string }) => Promise<void>
}

export function AdminModelsPage({ loading, busy, rows, modalOpen, onCloseModal, onCreate }: AdminModelsPageProps) {
  const { t } = useTranslation()
  const [name, setName] = useState('')
  const [version, setVersion] = useState('1.0')
  const [algorithm, setAlgorithm] = useState('external-service')

  async function submit(e: React.FormEvent) {
    e.preventDefault()
    if (!name.trim()) return
    await onCreate({
      name: name.trim(),
      version: version.trim() || '1.0',
      algorithm: algorithm.trim() || 'external-service',
    })
    setName('')
    setVersion('1.0')
    setAlgorithm('external-service')
  }

  if (loading) {
    return <Skeleton variant="card" count={3} />
  }

  return (
    <>
      {rows.length === 0 ? (
        <EmptyState title={t('pages.noData')} />
      ) : (
        <div className="fg-visual-grid">
          {rows.map((row, idx) => {
            const status = String(row.status ?? 'training').toLowerCase()
            return (
              <Card key={String(row.id ?? idx)} hover delay={idx * 0.04} className="fg-model-card">
                <div className="fg-card-head-row">
                  <span className="fg-visual-title">
                    <Cpu size={16} />
                    <strong>{String(row.name ?? '—')}</strong>
                  </span>
                  <Badge tone={status === 'active' ? 'low' : 'guarded'}>{status}</Badge>
                </div>
                <div className="fg-model-meta">
                  <span>v{String(row.version ?? '1.0')}</span>
                  <span>{String(row.algorithm ?? '—')}</span>
                </div>
                <div className="fg-visual-meta">
                  <span>
                    <Clock3 size={12} /> {formatRelativeTime(row.activated_at ?? row.created_at)}
                  </span>
                </div>
              </Card>
            )
          })}
        </div>
      )}

      <Modal open={modalOpen} onClose={onCloseModal} title={t('pages.addModel')} icon={<Plus size={18} />} maxWidth={420}>
        <form className="fg-form-stack" onSubmit={(e) => void submit(e)}>
          <label className="fg-field">
            <span>{t('ui.modelName')}</span>
            <input value={name} onChange={(e) => setName(e.target.value)} required autoFocus />
          </label>
          <label className="fg-field">
            <span>{t('ui.version')}</span>
            <input value={version} onChange={(e) => setVersion(e.target.value)} required />
          </label>
          <label className="fg-field">
            <span>{t('pages.column_algorithm')}</span>
            <input value={algorithm} onChange={(e) => setAlgorithm(e.target.value)} required />
          </label>
          <div className="fg-modal-actions">
            <Button variant="ghost" onClick={onCloseModal}>
              {t('common.cancel')}
            </Button>
            <Button type="submit" variant="primary" loading={busy} disabled={!name.trim()}>
              {t('common.save')}
            </Button>
          </div>
        </form>
      </Modal>
    </>
  )
}
