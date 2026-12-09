import { useState } from 'react'
import { startRegistration } from '@simplewebauthn/browser'
import { motion, useReducedMotion } from 'framer-motion'
import { ArrowLeft, CheckCircle2, Copy, KeyRound, Shield } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import LanguageSwitcher from '../LanguageSwitcher'
import { ThemeSwitcher } from '../components/ThemeSwitcher'
import { Button } from '../components/ui'
import { useToast } from '../context/ToastContext'
import { errorMessage, localizeRuntimeMessage } from '../utils/security'

export function RecoveryPage({ onBack }: { onBack: () => void }) {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const reduced = useReducedMotion()
  const [username, setUsername] = useState('')
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  const [doneCode, setDoneCode] = useState<string | null>(null)
  const [done, setDone] = useState(false)

  async function recover(event: React.FormEvent) {
    event.preventDefault()
    if (!username || !code) return
    setBusy(true)
    try {
      const response = await api.post('/auth/recovery', { username, code })
      const credential = await startRegistration({ optionsJSON: response.data.options })
      const verified = await api.post('/auth/passkey/register/verify', { user_id: response.data.user_id, credential })
      setDone(true)
      if (verified.data.recovery_code) setDoneCode(String(verified.data.recovery_code))
      pushToast(localizeRuntimeMessage('New passkey registered. Sign in with it to create a session.'), 'success')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="fg-pub-shell">
      <div className="fg-ambient-bg" aria-hidden="true">
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-ambient-mesh" />
        <div className="fg-ambient-orb fg-ambient-orb-1" />
        <div className="fg-ambient-orb fg-ambient-orb-2" />
      </div>

      <header className="fg-topbar">
        <a
          className="fg-brand"
          href="/login"
          onClick={(e) => {
            e.preventDefault()
            onBack()
          }}
        >
          <span className="fg-brand-mark">
            <Shield size={16} />
          </span>
          <span className="fg-brand-text">
            FIDO<span>GUARD</span>
          </span>
        </a>
        <div className="fg-topbar-right">
          <LanguageSwitcher />
          <ThemeSwitcher />
        </div>
      </header>

      <main className="fg-center-stage">
        <motion.div
          className="fg-center-card"
          initial={reduced ? false : { opacity: 0, y: 16, scale: 0.98 }}
          animate={{ opacity: 1, y: 0, scale: 1 }}
          transition={{ duration: 0.3, ease: 'easeOut' }}
        >
          <motion.div
            className="fg-float-art"
            animate={reduced ? undefined : { y: [0, -7, 0] }}
            transition={reduced ? undefined : { duration: 4.5, repeat: Infinity, ease: 'easeInOut' }}
          >
            <img src="/images/recovery-shield.webp" alt="" />
          </motion.div>

          <div className="fg-auth-card-head">
            <h1>{t('authShort.recovery')}</h1>
          </div>

          {done ? (
            <motion.div
              className="fg-success-state"
              initial={reduced ? false : { opacity: 0, scale: 0.86 }}
              animate={{ opacity: 1, scale: 1 }}
              transition={{ type: 'spring', stiffness: 260, damping: 20 }}
            >
              <span className="fg-success-ring">
                <CheckCircle2 size={38} />
              </span>
              <strong>{t('authShort.success')}</strong>
              {doneCode && (
                <div className="fg-code-pill">
                  <code>{doneCode}</code>
                  <button
                    type="button"
                    aria-label={t('authShort.copied')}
                    onClick={() => {
                      void navigator.clipboard?.writeText(doneCode)
                      pushToast(t('authShort.copied'), 'info')
                    }}
                  >
                    <Copy size={14} />
                  </button>
                </div>
              )}
              <Button variant="primary" size="lg" onClick={onBack} icon={<ArrowLeft size={16} />}>
                {t('authShort.back')}
              </Button>
            </motion.div>
          ) : (
            <form className="fg-form-stack" onSubmit={(e) => void recover(e)}>
              <label className="fg-field">
                <span>{t('auth.username')}</span>
                <input value={username} onChange={(e) => setUsername(e.target.value)} autoComplete="username" required />
              </label>
              <label className="fg-field">
                <span>{t('pages.recoveryCode')}</span>
                <input value={code} onChange={(e) => setCode(e.target.value)} autoComplete="off" required />
              </label>
              <Button type="submit" variant="primary" size="lg" loading={busy} disabled={!username || !code} icon={<KeyRound size={16} />}>
                {t('authShort.verifyCode')}
              </Button>
              <button type="button" className="fg-back-icon-btn" onClick={onBack}>
                <ArrowLeft size={14} />
                <span>{t('authShort.back')}</span>
              </button>
            </form>
          )}
        </motion.div>
      </main>
    </div>
  )
}
