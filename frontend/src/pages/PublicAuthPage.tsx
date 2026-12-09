import { useState } from 'react'
import { startAuthentication, startRegistration } from '@simplewebauthn/browser'
import axios from 'axios'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import LanguageSwitcher from '../LanguageSwitcher'
import { ThemeSwitcher } from '../components/ThemeSwitcher'
import type { FailedLoginRiskResult, RiskChatContext, RiskResult } from '../types'
import { errorMessage, localizeRuntimeMessage, toRiskChatContext } from '../utils/security'
import { useToast } from '../context/ToastContext'

type PublicAuthPageProps = {
  googleAvailable: boolean
  riskEngine: 'GEMINI AI'
  activeSession: string
  onSessionChange: (sessionId: string) => void
  onRequiresPasswordSetup: (required: boolean) => void
  onChatContext: (ctx: RiskChatContext | null) => void
  onNavigate: (path: string) => void
  onLogout: () => Promise<void>
}

export function PublicAuthPage({
  googleAvailable,
  riskEngine,
  activeSession,
  onSessionChange,
  onRequiresPasswordSetup,
  onChatContext,
  onNavigate,
  onLogout,
}: PublicAuthPageProps) {
  const { t, i18n } = useTranslation()
  const { pushToast } = useToast()
  const [mode, setMode] = useState<'login' | 'register'>('login')
  const [method, setMethod] = useState<'passkey' | 'password'>('password')
  const [password, setPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [showPassword, setShowPassword] = useState(false)
  const [username, setUsername] = useState('')
  const [email, setEmail] = useState('')
  const [displayName, setDisplayName] = useState('')
  const [userId, setUserId] = useState('')
  const [recoveryCode, setRecoveryCode] = useState('')
  const [stepUpId, setStepUpId] = useState('')
  const [result, setResult] = useState<RiskResult | null>(null)
  const [failedLoginRisk, setFailedLoginRisk] = useState<FailedLoginRiskResult | null>(null)
  const [passkeyGateFailure, setPasskeyGateFailure] = useState('')
  const [busy, setBusy] = useState(false)

  function passkeyEnvironmentError(): string | null {
    if (!window.isSecureContext) return t('ui.passkeysRequireHttps')
    if (!('PublicKeyCredential' in window)) return t('ui.browserNoWebauthn')
    return null
  }

  async function registerPasskey() {
    const environmentError = passkeyEnvironmentError()
    if (environmentError) {
      pushToast(environmentError, 'error')
      return
    }
    setBusy(true)
    setResult(null)
    onChatContext(null)
    try {
      let createdUserId = userId
      if (!createdUserId) {
        const account = await api.post('/auth/users', { username, email, display_name: displayName })
        createdUserId = account.data.user_id
        setUserId(createdUserId)
        setRecoveryCode(account.data.recovery_code)
      }
      const options = await api.post('/auth/passkey/register/options', { user_id: createdUserId })
      const credential = await startRegistration({ optionsJSON: options.data })
      const verified = await api.post('/auth/passkey/register/verify', { user_id: createdUserId, credential })
      if (verified.data.recovery_code) setRecoveryCode(verified.data.recovery_code)
      setMode('login')
      pushToast(localizeRuntimeMessage('Passkey registered successfully. You can sign in now.'), 'success')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function loginWithPasskey() {
    const environmentError = passkeyEnvironmentError()
    if (environmentError) {
      pushToast(environmentError, 'error')
      return
    }
    setBusy(true)
    setResult(null)
    setFailedLoginRisk(null)
    setPasskeyGateFailure('')
    onChatContext(null)
    let browserChallenge: string | null = null
    let awaitingAuthenticator = false
    try {
      const options = await api.post('/auth/passkey/login/options', { username })
      if (typeof options.data.challenge !== 'string') throw new Error('Passkey challenge is missing.')
      browserChallenge = options.data.challenge
      awaitingAuthenticator = true
      const credential = await startAuthentication({ optionsJSON: options.data })
      awaitingAuthenticator = false
      const response = await api.post<RiskResult>('/auth/passkey/login/verify', { username, credential })
      sessionStorage.setItem('login_risk_data', JSON.stringify(response.data))
      setResult(response.data)
      onChatContext(toRiskChatContext(response.data))
      if (response.data.access_token && response.data.session_id) {
        sessionStorage.setItem('session_token', response.data.access_token)
        sessionStorage.setItem('session_id', response.data.session_id)
        onSessionChange(response.data.session_id)
        const needsSetup = Boolean(response.data.requires_password_setup)
        onRequiresPasswordSetup(needsSetup)
        pushToast(localizeRuntimeMessage(response.data.message), 'success')
        onNavigate(needsSetup ? (response.data.role === 'admin' ? '/admin/profile' : '/profile') : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
      }
      if (response.data.step_up_challenge_id) setStepUpId(response.data.step_up_challenge_id)
    } catch (error) {
      if (browserChallenge && awaitingAuthenticator) {
        try {
          const failureResponse = await api.post<{ risk_v2?: Omit<FailedLoginRiskResult, 'failed_attempts_window'>; failed_attempts_window?: number }>(
            '/auth/passkey/login/failure',
            { username, challenge: browserChallenge },
          )
          if (failureResponse.data.risk_v2) {
            setFailedLoginRisk({
              ...failureResponse.data.risk_v2,
              failed_attempts_window: failureResponse.data.failed_attempts_window ?? 0,
            })
          }
        } catch {
          // Handled via main error toast below
        }
      }
      pushToast(errorMessage(error), 'error')
      const errorCode = axios.isAxiosError(error) ? error.response?.data?.error_code : undefined
      const passkeyFailureKeys: Record<string, string> = {
        INVALID_SIGNATURE: 'pages.passkeyErrorInvalidSignature',
        INVALID_CHALLENGE: 'pages.passkeyErrorInvalidChallenge',
        CHALLENGE_ALREADY_USED: 'pages.passkeyErrorChallengeUsed',
        CHALLENGE_EXPIRED: 'pages.passkeyErrorChallengeExpired',
        CREDENTIAL_REVOKED_OR_UNKNOWN: 'pages.passkeyErrorCredential',
        INVALID_CREDENTIAL: 'pages.passkeyErrorCredential',
      }
      if (typeof errorCode === 'string' && passkeyFailureKeys[errorCode]) {
        setPasskeyGateFailure(t(passkeyFailureKeys[errorCode]))
      }
    } finally {
      setBusy(false)
    }
  }

  async function submitPassword() {
    const registering = mode === 'register'
    setBusy(true)
    try {
      const response = registering
        ? await api.post('/auth/password/register', { username, email, display_name: displayName, password, confirm_password: confirmPassword })
        : await api.post('/auth/password/login', { identifier: username, password })
      const data = response.data
      if (registering) {
        setMode('login')
        setPassword('')
        setConfirmPassword('')
        pushToast(t('auth.createAccount'), 'success')
        return
      }
      if (data.score !== undefined && data.risk_level) {
        sessionStorage.setItem(
          'login_risk_data',
          JSON.stringify({
            score: data.score,
            risk_level: data.risk_level,
            action: data.action,
            explanation: data.explanation,
            engine: data.engine ?? 'GEMINI AI',
            risk_v2: data.risk_v2,
          }),
        )
      }
      if (data.action === 'BLOCK') {
        setResult(data)
        pushToast(localizeRuntimeMessage(data.message), 'error')
        return
      }
      if (data.action === 'STEP_UP') {
        setResult(data)
        if (data.step_up_challenge_id) setStepUpId(data.step_up_challenge_id)
        pushToast(localizeRuntimeMessage(data.message), 'warning')
        return
      }
      if (data.access_token) sessionStorage.setItem('session_token', data.access_token)
      sessionStorage.setItem('session_id', data.session_id)
      onSessionChange(data.session_id)
      onRequiresPasswordSetup(Boolean(data.requires_password_setup))
      pushToast(t('pages.success'), 'success')
      onNavigate(data.requires_password_setup ? '/profile' : data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function verifyPasskeyStepUp() {
    if (!result?.step_up_options || !stepUpId) return
    setBusy(true)
    try {
      const credential = await startAuthentication({ optionsJSON: result.step_up_options })
      const response = await api.post('/auth/step-up/passkey/verify', { step_up_challenge_id: stepUpId, credential })
      sessionStorage.setItem('session_token', response.data.access_token)
      sessionStorage.setItem('session_id', response.data.session_id)
      onSessionChange(response.data.session_id)
      const needsSetup = Boolean(response.data.requires_password_setup)
      onRequiresPasswordSetup(needsSetup)
      setStepUpId('')
      pushToast(localizeRuntimeMessage('Additional verification complete. Session created.'), 'success')
      onNavigate(needsSetup ? (response.data.role === 'admin' ? '/admin/profile' : '/profile') : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  const riskClass = result?.risk_level.toLowerCase() ?? ''

  return (
    <div className="app-shell">
      <header className="topbar">
        <a className="brand" href="#home" aria-label={t('ui.securityHome')}>
          <span className="brand-mark">F</span>
          <span>
            FIDO<span className="brand-muted">GUARD</span>
          </span>
        </a>
        <div className="topbar-right">
          <LanguageSwitcher />
          <ThemeSwitcher />
          {activeSession && (
            <button className="quiet-button" onClick={() => void onLogout()} disabled={busy}>
              {t('common.signOut')}
            </button>
          )}
        </div>
      </header>

      <main className="layout" id="home">
        <section className="hero-column">
          <img src="/images/hero-login.webp" alt="" className="fg-hero-preview" />
          <h1>
            {t('pages.hero')}
            <br />
            <span>{t('pages.trustedIdentity')}</span>
          </h1>
        </section>

        <section className="auth-column">
          <div className="auth-card">
            <div className="card-heading">
              <div>
                <h2>{mode === 'login' ? t('auth.signIn') : t('auth.register')}</h2>
              </div>
              <div className="shield-icon">✳</div>
            </div>
            <div className="mode-tabs" role="tablist" aria-label={t('auth.method')}>
              <button className={mode === 'login' ? 'selected' : ''} onClick={() => setMode('login')} role="tab" aria-selected={mode === 'login'}>
                {t('auth.signIn')}
              </button>
              <button className={mode === 'register' ? 'selected' : ''} onClick={() => setMode('register')} role="tab" aria-selected={mode === 'register'}>
                {t('auth.register')}
              </button>
            </div>
            <div className="mode-tabs" role="tablist" aria-label={t('auth.method')}>
              <button className={method === 'password' ? 'selected' : ''} onClick={() => setMethod('password')} role="tab" aria-selected={method === 'password'}>
                {t('auth.password')}
              </button>
              <button className={method === 'passkey' ? 'selected' : ''} onClick={() => setMethod('passkey')} role="tab" aria-selected={method === 'passkey'}>
                {t('auth.passkey')}
              </button>
            </div>
            <form
              className="auth-form"
              onSubmit={(event) => {
                event.preventDefault()
                void (method === 'password' ? submitPassword() : mode === 'login' ? loginWithPasskey() : registerPasskey())
              }}
            >
              <label htmlFor="username">{mode === 'login' ? t('auth.usernameEmail') : t('auth.username')}</label>
              <input
                id="username"
                autoComplete="username webauthn"
                value={username}
                onChange={(event) => setUsername(event.target.value)}
                placeholder={mode === 'login' ? t('auth.enterUsername') : 'minh.nguyen'}
                required
              />
              {mode === 'register' && (
                <>
                  <label htmlFor="email">{t('auth.email')}</label>
                  <input id="email" type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required />
                  <label htmlFor="displayName">{t('auth.displayName')}</label>
                  <input id="displayName" autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} required />
                </>
              )}
              {method === 'password' && (
                <>
                  <label htmlFor="password">{t('auth.password')}</label>
                  <input
                    id="password"
                    type={showPassword ? 'text' : 'password'}
                    autoComplete={mode === 'register' ? 'new-password' : 'current-password'}
                    value={password}
                    onChange={(event) => setPassword(event.target.value)}
                    minLength={mode === 'register' ? 12 : 1}
                    maxLength={128}
                    required
                  />
                  <button type="button" className="recovery-link" aria-pressed={showPassword} onClick={() => setShowPassword((shown) => !shown)}>
                    {showPassword ? t('auth.hidePassword') : t('auth.showPassword')}
                  </button>
                  {mode === 'register' && (
                    <>
                      <label htmlFor="confirmPassword">{t('auth.confirmPassword')}</label>
                      <input
                        id="confirmPassword"
                        type={showPassword ? 'text' : 'password'}
                        autoComplete="new-password"
                        value={confirmPassword}
                        onChange={(event) => setConfirmPassword(event.target.value)}
                        minLength={12}
                        maxLength={128}
                        required
                      />
                    </>
                  )}
                </>
              )}
              <button
                className="primary-button"
                type="submit"
                disabled={
                  busy ||
                  (method === 'password'
                    ? !username || !password || (mode === 'register' && (!email || !displayName || !confirmPassword))
                    : mode === 'login'
                      ? !username
                      : !username || !email || !displayName)
                }
              >
                <span>
                  {busy
                    ? t('auth.pleaseWait')
                    : method === 'password'
                      ? mode === 'login'
                        ? t('auth.signIn')
                        : t('auth.createPasswordAccount')
                      : mode === 'login'
                        ? t('auth.continuePasskey')
                        : t('auth.createPasskey')}
                </span>
                <span aria-hidden="true">↗</span>
              </button>
            </form>
            {googleAvailable && (
              <button
                className="recovery-link"
                type="button"
                onClick={() => {
                  window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/start`
                }}
              >
                {t('pages.google')}
              </button>
            )}
            {passkeyGateFailure && (
              <section className="risk-panel high login-risk-panel" role="alert">
                <div className="risk-topline">
                  <span>{t('pages.securityGateBlocked')}</span>
                  <span className="risk-level">{t('pages.riskDecision_BLOCK')}</span>
                </div>
                <p>{passkeyGateFailure}</p>
              </section>
            )}
            {failedLoginRisk && (
              <section className="risk-panel high login-risk-panel" role="status">
                <div className="risk-topline">
                  <span>{t('ui.riskAssessment')}</span>
                  <span className="risk-level">{t('pages.riskDecision_BLOCK')}</span>
                </div>
                <div className="risk-score-row">
                  <strong>
                    {failedLoginRisk.score_available ? (
                      <>
                        {failedLoginRisk.score}
                        <small>/{failedLoginRisk.score_max}</small>
                      </>
                    ) : (
                      '—'
                    )}
                  </strong>
                  <div>
                    <b>{i18n.language.startsWith('vi') ? `Lỗi: ${failedLoginRisk.failed_attempts_window}` : `Failed: ${failedLoginRisk.failed_attempts_window}`}</b>
                  </div>
                </div>
              </section>
            )}
            {recoveryCode && (
              <div className="recovery-code-note">
                <b>{t('pages.saveRecovery')}</b>
                <code>{recoveryCode}</code>
                <button type="button" className="recovery-link" onClick={() => setRecoveryCode('')}>
                  {t('pages.savedHide')}
                </button>
              </div>
            )}
            {mode === 'login' && (
              <div className="fg-auth-links">
                <button className="recovery-link" type="button" onClick={() => onNavigate('/recovery')}>
                  {t('pages.recoveryTitle')}
                </button>
                <button className="recovery-link admin-setup-link" type="button" onClick={() => onNavigate('/admin/setup')}>
                  {t('pages.adminEnroll')}
                </button>
              </div>
            )}
            {result && (
              <section className={`risk-panel ${riskClass} login-risk-panel`}>
                <div className="risk-topline">
                  <span>{riskEngine}</span>
                  <span className="risk-level">{t(`pages.riskLevel_${result.risk_level.toLowerCase()}`)}</span>
                </div>
                <div className="risk-score-row">
                  <strong>
                    {result.risk_v2?.score_available === true ? (
                      <>
                        {Math.round(result.score)}
                        <small>/{result.risk_v2?.score_max ?? 100}</small>
                      </>
                    ) : (
                      '—'
                    )}
                  </strong>
                  <div>
                    <b>{t(`pages.riskDecision_${result.action}`)}</b>
                  </div>
                </div>
                {result.action === 'STEP_UP' && result.step_up_challenge_id && result.step_up_options && (
                  <div className="otp-box">
                    <button className="primary-button compact" onClick={() => void verifyPasskeyStepUp()} disabled={busy}>
                      {busy ? t('ui.verifying') : t('ui.verifyWithPasskey')}
                    </button>
                  </div>
                )}
              </section>
            )}
          </div>
        </section>
      </main>
    </div>
  )
}
