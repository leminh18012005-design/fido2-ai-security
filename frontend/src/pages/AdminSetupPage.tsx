import { useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { errorMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'

export function AdminSetupPage({ onBack }: { onBack: () => void }) {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const [setupToken, setSetupToken] = useState('')
  const [busy, setBusy] = useState(false)

  async function setup() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/register/options', { username: 'admin', setup_token: setupToken })
      const credential = await startRegistration({ optionsJSON: options.data })
      const verified = await api.post('/auth/passkey/register/verify', { username: 'admin', credential })
      pushToast(
        verified.data.recovery_code
          ? `${t('ui.adminPasskeyRegistered')} ${t('pages.saveRecovery')}: ${verified.data.recovery_code}`
          : t('ui.adminPasskeySignIn'),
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
        <h1>{t('ui.registerAdministrator')}</h1>
        <section className="auth-card recovery-card">
          <label htmlFor="adminSetupToken">{t('ui.setupTokenLabel')}</label>
          <input id="adminSetupToken" type="password" autoComplete="off" value={setupToken} onChange={(event) => setSetupToken(event.target.value)} />
          <button className="primary-button" onClick={() => void setup()} disabled={busy || !setupToken}>
            {busy ? t('ui.pleaseWait') : t('ui.registerAdminPasskey')}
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
