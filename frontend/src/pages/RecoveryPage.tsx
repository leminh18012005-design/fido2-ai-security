import { useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import i18n from '../i18n'
import { errorMessage, localizeRuntimeMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'

export function RecoveryPage({ onBack }: { onBack: () => void }) {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const [username, setUsername] = useState('')
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)

  async function recover() {
    setBusy(true)
    try {
      const response = await api.post('/auth/recovery', { username, code })
      const credential = await startRegistration({ optionsJSON: response.data.options })
      const verified = await api.post('/auth/passkey/register/verify', { user_id: response.data.user_id, credential })
      pushToast(
        verified.data.recovery_code
          ? `${i18n.t('ui.newPasskeyRecovery')}: ${verified.data.recovery_code}`
          : localizeRuntimeMessage('New passkey registered. Sign in with it to create a session.'),
        'success',
      )
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="app-shell">
      <header className="topbar">
        <a
          className="brand"
          href="/login"
          onClick={(event) => {
            event.preventDefault()
            onBack()
          }}
        >
          <span className="brand-mark">F</span>
          <span>
            FIDO<span className="brand-muted">GUARD</span>
          </span>
        </a>
      </header>
      <main className="recovery-layout">
        <img src="/images/recovery-shield.webp" alt="" className="fg-recovery-art" />
        <h1>{t('pages.recoveryTitle')}</h1>
        <section className="auth-card recovery-card">
          <label htmlFor="recoveryUser">{t('ui.usernameEmail')}</label>
          <input id="recoveryUser" value={username} onChange={(event) => setUsername(event.target.value)} autoComplete="username" />
          <label htmlFor="recoveryCode">{t('ui.recoveryCode')}</label>
          <input id="recoveryCode" value={code} onChange={(event) => setCode(event.target.value)} autoComplete="off" />
          <button className="primary-button" onClick={() => void recover()} disabled={busy || !username || !code}>
            {busy ? t('ui.pleaseWait') : t('ui.verifyCreatePasskey')}
            <span>↗</span>
          </button>
          <button className="back-link" onClick={onBack}>
            {t('ui.backSignIn')}
          </button>
        </section>
      </main>
    </div>
  )
}
