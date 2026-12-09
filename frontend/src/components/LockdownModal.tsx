import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { ShieldAlert } from 'lucide-react'
import { api } from '../api'
import { errorMessage } from '../utils/security'
import { Button, Modal } from './ui'

export function LockdownModal({
  device,
  onClose,
  onComplete,
}: {
  device: { id?: string; name?: string }
  onClose: () => void
  onComplete: (reauthenticationRequired: boolean) => void
}) {
  const { t } = useTranslation()
  const [scope, setScope] = useState<'device' | 'account'>(device.id ? 'device' : 'account')
  const [reason, setReason] = useState('')
  const [confirmation, setConfirmation] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  async function submit(event: React.FormEvent) {
    event.preventDefault()
    setBusy(true)
    setError('')
    try {
      const response = await api.post('/security/lockdown', {
        scope,
        ...(scope === 'device' && device.id ? { device_id: device.id } : {}),
        reason,
      })
      if (response.data.reauthentication_required) {
        sessionStorage.removeItem('session_token')
        sessionStorage.removeItem('session_id')
      }
      onComplete(Boolean(response.data.reauthentication_required))
    } catch (failure) {
      setError(errorMessage(failure))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal open onClose={onClose} title={t('pages.lockdownTitle')} icon={<ShieldAlert size={18} />} maxWidth={500}>
      <form className="fg-form-stack" onSubmit={(e) => void submit(e)}>
        <label className="fg-field">
          <span>{t('pages.lockdownScope')}</span>
          <select value={scope} onChange={(e) => setScope(e.target.value as 'device' | 'account')}>
            <option value="device" disabled={!device.id}>
              {device.id ? t('pages.lockdownDevice', { name: device.name ?? device.id }) : t('pages.lockdownDeviceUnavailable')}
            </option>
            <option value="account">{t('pages.lockdownAllAccount')}</option>
          </select>
        </label>
        <label className="fg-field">
          <span>{t('pages.lockdownReason')}</span>
          <textarea
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            minLength={5}
            maxLength={300}
            required
            placeholder={t('pages.lockdownReasonPlaceholder')}
          />
        </label>
        <label className="fg-field">
          <span>{t('pages.lockdownConfirmLabel')}</span>
          <input value={confirmation} onChange={(e) => setConfirmation(e.target.value)} autoComplete="off" required />
        </label>
        {error && (
          <p className="fg-inline-error" role="alert">
            {error}
          </p>
        )}
        <div className="fg-modal-actions">
          <Button variant="ghost" onClick={onClose} disabled={busy}>
            {t('pages.cancel')}
          </Button>
          <Button type="submit" variant="danger" loading={busy} disabled={confirmation !== 'LOCK DOWN' || reason.trim().length < 5}>
            {t('pages.revokeSessionsPasskeys')}
          </Button>
        </div>
      </form>
    </Modal>
  )
}
