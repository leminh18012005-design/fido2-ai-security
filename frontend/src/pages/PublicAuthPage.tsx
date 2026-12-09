import { useState, type ReactNode } from 'react'
import { startAuthentication, startRegistration } from '@simplewebauthn/browser'
import axios from 'axios'
import { AnimatePresence, motion, useMotionValue, useReducedMotion, useSpring, useTransform } from 'framer-motion'
import {
  Ban,
  CheckCircle2,
  Copy,
  Eye,
  EyeOff,
  Fingerprint,
  KeyRound,
  Lock,
  LogOut,
  Shield,
  ShieldAlert,
  ShieldCheck,
  UserPlus,
  LogIn,
} from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import LanguageSwitcher from '../LanguageSwitcher'
import { ThemeSwitcher } from '../components/ThemeSwitcher'
import { Badge, Button, RiskGauge, Tabs } from '../components/ui'
import { useToast } from '../context/ToastContext'
import type { FailedLoginRiskResult, RiskChatContext, RiskResult } from '../types'
import { errorMessage, localizeRuntimeMessage, normalizeRiskTone, toRiskChatContext } from '../utils/security'

type AuthMethod = 'passkey' | 'password' | 'google'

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

function GoogleMark() {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" aria-hidden="true">
      <path fill="#EA4335" d="M12 10.2v3.9h5.5c-.2 1.3-1.5 3.8-5.5 3.8-3.3 0-6-2.7-6-6s2.7-6 6-6c1.9 0 3.1.8 3.8 1.5l2.6-2.5C16.8 3.3 14.6 2.4 12 2.4 6.7 2.4 2.4 6.7 2.4 12s4.3 9.6 9.6 9.6c5.5 0 9.2-3.9 9.2-9.4 0-.6-.1-1.1-.2-1.6H12z" />
    </svg>
  )
}

export function PublicAuthPage({
  googleAvailable,
  activeSession,
  onSessionChange,
  onRequiresPasswordSetup,
  onChatContext,
  onNavigate,
  onLogout,
}: PublicAuthPageProps) {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const reduced = useReducedMotion()

  const [mode, setMode] = useState<'login' | 'register'>('login')
  const [method, setMethod] = useState<AuthMethod>('passkey')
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

  // Subtle mouse parallax for hero artwork
  const mx = useMotionValue(0)
  const my = useMotionValue(0)
  const sx = useSpring(mx, { stiffness: 120, damping: 20 })
  const sy = useSpring(my, { stiffness: 120, damping: 20 })
  const imgX = useTransform(sx, [-0.5, 0.5], [-14, 14])
  const imgY = useTransform(sy, [-0.5, 0.5], [-10, 10])

  function handleHeroMove(event: React.PointerEvent<HTMLElement>) {
    if (reduced) return
    const rect = event.currentTarget.getBoundingClientRect()
    mx.set((event.clientX - rect.left) / rect.width - 0.5)
    my.set((event.clientY - rect.top) / rect.height - 0.5)
  }

  function resetHeroMove() {
    mx.set(0)
    my.set(0)
  }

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
          // Handled via main toast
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
    setResult(null)
    try {
      const response = registering
        ? await api.post('/auth/password/register', { username, email, display_name: displayName, password, confirm_password: confirmPassword })
        : await api.post('/auth/password/login', { identifier: username, password })
      const data = response.data
      if (registering) {
        setMode('login')
        setPassword('')
        setConfirmPassword('')
        pushToast(t('authShort.success'), 'success')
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
      pushToast(t('authShort.success'), 'success')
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
      pushToast(t('authShort.success'), 'success')
      onNavigate(needsSetup ? (response.data.role === 'admin' ? '/admin/profile' : '/profile') : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  const methods: { id: AuthMethod; label: string; icon: ReactNode; disabled?: boolean }[] = [
    { id: 'passkey', label: t('authShort.passkey'), icon: <Fingerprint size={22} /> },
    { id: 'password', label: t('authShort.password'), icon: <Lock size={22} /> },
    { id: 'google', label: t('authShort.google'), icon: <GoogleMark />, disabled: !googleAvailable },
  ]

  const formDisabled =
    busy ||
    (method === 'password'
      ? !username || !password || (mode === 'register' && (!email || !displayName || !confirmPassword))
      : mode === 'login'
        ? !username
        : !username || !email || !displayName)

  const actionIcon = (action: RiskResult['action']) => {
    if (action === 'ALLOW') return <CheckCircle2 size={14} />
    if (action === 'STEP_UP') return <ShieldAlert size={14} />
    return <Ban size={14} />
  }

  return (
    <div className="fg-pub-shell">
      <div className="fg-ambient-bg" aria-hidden="true">
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-ambient-mesh" />
        <div className="fg-ambient-orb fg-ambient-orb-1" />
        <div className="fg-ambient-orb fg-ambient-orb-2" />
      </div>

      <header className="fg-topbar">
        <a className="fg-brand" href="#home" aria-label={t('ui.securityHome')}>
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
          {activeSession && (
            <button type="button" className="fg-icon-pill" onClick={() => void onLogout()} disabled={busy} title={t('common.signOut')}>
              <LogOut size={15} />
            </button>
          )}
        </div>
      </header>

      <main className="fg-login-grid" id="home">
        {/* Left Hero Visual Column (hidden on mobile) */}
        <section className="fg-login-hero" onPointerMove={handleHeroMove} onPointerLeave={resetHeroMove} aria-hidden="true">
          <div className="fg-hero-frame">
            <motion.img
              src="/images/hero-login.webp"
              alt=""
              className="fg-hero-bg-img"
              style={reduced ? undefined : { x: imgX, y: imgY, scale: 1.06 }}
            />
            <div className="fg-hero-gradient" />
            <div className="fg-hero-grid" />
            <div className="fg-hero-particles">
              <span />
              <span />
              <span />
              <span />
              <span />
            </div>

            <motion.div
              className="fg-hero-float fg-hero-float-1"
              animate={reduced ? undefined : { y: [0, -10, 0] }}
              transition={reduced ? undefined : { duration: 4.4, repeat: Infinity, ease: 'easeInOut' }}
            >
              <ShieldCheck size={20} />
            </motion.div>

            <motion.div
              className="fg-hero-float fg-hero-float-2"
              animate={reduced ? undefined : { y: [0, 9, 0] }}
              transition={reduced ? undefined : { duration: 5.2, repeat: Infinity, ease: 'easeInOut', delay: 0.6 }}
            >
              <KeyRound size={20} />
            </motion.div>

            <motion.div
              className="fg-hero-float fg-hero-float-3"
              animate={reduced ? undefined : { y: [0, -8, 0] }}
              transition={reduced ? undefined : { duration: 4.8, repeat: Infinity, ease: 'easeInOut', delay: 1.2 }}
            >
              <Fingerprint size={22} />
            </motion.div>
          </div>
        </section>

        {/* Right Auth Card Column */}
        <section className="fg-login-card-col">
          <motion.div
            className="fg-auth-glass-card"
            initial={reduced ? false : { opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.3, ease: 'easeOut' }}
          >
            <div className="fg-auth-brand-row">
              <span className="fg-brand-mark">
                <Shield size={18} />
              </span>
              <strong>FIDO GUARD</strong>
            </div>

            <Tabs
              className="fg-auth-mode-tabs"
              items={[
                { id: 'login', label: t('auth.signIn'), icon: <LogIn size={14} /> },
                { id: 'register', label: t('auth.register'), icon: <UserPlus size={14} /> },
              ]}
              activeId={mode}
              onChange={(id) => {
                setMode(id as 'login' | 'register')
                setResult(null)
              }}
            />

            <div className="fg-method-grid" role="tablist" aria-label={t('auth.method')}>
              {methods.map((item) => {
                const active = method === item.id
                return (
                  <button
                    key={item.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    disabled={item.disabled}
                    onClick={() => setMethod(item.id)}
                    className={`fg-method-tile ${active ? 'is-active' : ''}`}
                  >
                    {active && (
                      <motion.span
                        layoutId="fg-auth-method-pill"
                        className="fg-method-pill"
                        transition={{ duration: reduced ? 0 : 0.24, ease: 'easeOut' }}
                      />
                    )}
                    <span className="fg-method-icon">{item.icon}</span>
                    <span className="fg-method-label">{item.label}</span>
                  </button>
                )
              })}
            </div>

            <AnimatePresence mode="wait">
              {method === 'google' ? (
                <motion.div
                  key="google"
                  initial={reduced ? false : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={reduced ? undefined : { opacity: 0, y: -8 }}
                  transition={{ duration: 0.2 }}
                  className="fg-google-stage"
                >
                  <Button
                    variant="primary"
                    size="lg"
                    disabled={!googleAvailable || busy}
                    icon={<GoogleMark />}
                    onClick={() => {
                      window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/start`
                    }}
                  >
                    {t('authShort.google')}
                  </Button>
                </motion.div>
              ) : (
                <motion.form
                  key={`${mode}-${method}`}
                  initial={reduced ? false : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={reduced ? undefined : { opacity: 0, y: -8 }}
                  transition={{ duration: 0.2 }}
                  className="fg-form-stack"
                  onSubmit={(event) => {
                    event.preventDefault()
                    void (method === 'password' ? submitPassword() : mode === 'login' ? loginWithPasskey() : registerPasskey())
                  }}
                >
                  <label className="fg-field">
                    <span>{t('auth.username')}</span>
                    <input
                      autoComplete="username webauthn"
                      value={username}
                      onChange={(e) => setUsername(e.target.value)}
                      placeholder={mode === 'login' ? t('auth.usernameEmail') : 'minh.nguyen'}
                      required
                    />
                  </label>

                  {mode === 'register' && (
                    <div className="fg-field-pair">
                      <label className="fg-field">
                        <span>{t('auth.email')}</span>
                        <input type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="you@mail.com" required />
                      </label>
                      <label className="fg-field">
                        <span>{t('auth.displayName')}</span>
                        <input autoComplete="name" value={displayName} onChange={(e) => setDisplayName(e.target.value)} required />
                      </label>
                    </div>
                  )}

                  {method === 'password' && (
                    <>
                      <label className="fg-field">
                        <span>{t('auth.password')}</span>
                        <div className="fg-input-wrap">
                          <input
                            type={showPassword ? 'text' : 'password'}
                            autoComplete={mode === 'register' ? 'new-password' : 'current-password'}
                            value={password}
                            onChange={(e) => setPassword(e.target.value)}
                            minLength={mode === 'register' ? 12 : 1}
                            maxLength={128}
                            required
                          />
                          <button
                            type="button"
                            className="fg-eye-btn"
                            aria-label={showPassword ? t('auth.hidePassword') : t('auth.showPassword')}
                            onClick={() => setShowPassword((s) => !s)}
                          >
                            {showPassword ? <EyeOff size={15} /> : <Eye size={15} />}
                          </button>
                        </div>
                      </label>

                      {mode === 'register' && (
                        <label className="fg-field">
                          <span>{t('auth.confirmPassword')}</span>
                          <input
                            type={showPassword ? 'text' : 'password'}
                            autoComplete="new-password"
                            value={confirmPassword}
                            onChange={(e) => setConfirmPassword(e.target.value)}
                            minLength={12}
                            maxLength={128}
                            required
                          />
                        </label>
                      )}
                    </>
                  )}

                  <Button
                    type="submit"
                    variant="primary"
                    size="lg"
                    loading={busy}
                    disabled={formDisabled}
                    icon={method === 'passkey' ? <Fingerprint size={17} /> : <Lock size={16} />}
                  >
                    {mode === 'login' ? t('auth.signIn') : t('auth.register')}
                  </Button>
                </motion.form>
              )}
            </AnimatePresence>

            {/* One-time recovery code generated on Passkey registration */}
            {recoveryCode && (
              <motion.div
                className="fg-code-pill"
                initial={reduced ? false : { opacity: 0, scale: 0.94 }}
                animate={{ opacity: 1, scale: 1 }}
              >
                <code>{recoveryCode}</code>
                <button
                  type="button"
                  aria-label={t('authShort.copied')}
                  onClick={() => {
                    void navigator.clipboard?.writeText(recoveryCode)
                    pushToast(t('authShort.copied'), 'info')
                  }}
                >
                  <Copy size={14} />
                </button>
              </motion.div>
            )}

            {/* Risk Assessment Card */}
            <AnimatePresence>
              {result && (
                <motion.section
                  key="risk-result"
                  initial={reduced ? false : { opacity: 0, y: 10, scale: 0.95 }}
                  animate={{ opacity: 1, y: 0, scale: 1 }}
                  exit={reduced ? undefined : { opacity: 0, scale: 0.95 }}
                  transition={{ duration: 0.28, ease: 'easeOut' }}
                  className={`fg-auth-risk-box fg-auth-risk-${normalizeRiskTone(result.risk_level)}`}
                >
                  <RiskGauge
                    score={result.risk_v2?.score_available === true ? result.score : null}
                    max={result.risk_v2?.score_max ?? 100}
                    level={result.risk_level}
                    size={150}
                  />
                  <div className="fg-auth-risk-badges">
                    <Badge tone={normalizeRiskTone(result.risk_level)}>
                      {t(`pages.riskLevel_${result.risk_level.toLowerCase()}`, { defaultValue: result.risk_level })}
                    </Badge>
                    <Badge
                      tone={result.action === 'ALLOW' ? 'low' : result.action === 'STEP_UP' ? 'guarded' : 'critical'}
                      icon={actionIcon(result.action)}
                    >
                      {t(`pages.riskDecision_${result.action}`)}
                    </Badge>
                  </div>
                  {(result.explanation || result.message) && (
                    <p className="fg-one-line">{result.explanation ?? localizeRuntimeMessage(result.message)}</p>
                  )}
                  {result.action === 'STEP_UP' && result.step_up_challenge_id && result.step_up_options && (
                    <Button variant="primary" size="md" loading={busy} onClick={() => void verifyPasskeyStepUp()} icon={<Fingerprint size={15} />}>
                      {t('ui.verifyWithPasskey')}
                    </Button>
                  )}
                </motion.section>
              )}

              {failedLoginRisk && (
                <motion.section
                  key="failed-risk"
                  initial={reduced ? false : { opacity: 0, y: 10, scale: 0.95 }}
                  animate={{ opacity: 1, y: 0, scale: 1 }}
                  className="fg-auth-risk-box fg-auth-risk-critical"
                >
                  <RiskGauge score={failedLoginRisk.score_available ? failedLoginRisk.score : null} max={failedLoginRisk.score_max} level="CRITICAL" size={140} />
                  <div className="fg-auth-risk-badges">
                    <Badge tone="critical" icon={<Ban size={13} />}>
                      {t('pages.riskDecision_BLOCK')}
                    </Badge>
                    <Badge tone="neutral">
                      {t('authShort.attempts')}: {failedLoginRisk.failed_attempts_window}
                    </Badge>
                  </div>
                  {failedLoginRisk.explanation && <p className="fg-one-line">{failedLoginRisk.explanation}</p>}
                </motion.section>
              )}

              {passkeyGateFailure && (
                <motion.section
                  key="gate-failure"
                  initial={reduced ? false : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  className="fg-auth-risk-box fg-auth-risk-critical"
                  role="alert"
                >
                  <Badge tone="critical" icon={<Ban size={13} />}>
                    {t('pages.riskDecision_BLOCK')}
                  </Badge>
                  <p className="fg-one-line">{passkeyGateFailure}</p>
                </motion.section>
              )}
            </AnimatePresence>

            {mode === 'login' && (
              <div className="fg-auth-footer-links">
                <button type="button" className="fg-mini-icon-link" onClick={() => onNavigate('/recovery')}>
                  <KeyRound size={13} />
                  <span>{t('authShort.recovery')}</span>
                </button>
                <button type="button" className="fg-mini-icon-link" onClick={() => onNavigate('/admin/setup')}>
                  <Shield size={13} />
                  <span>{t('authShort.adminSetup')}</span>
                </button>
              </div>
            )}
          </motion.div>
        </section>
      </main>
    </div>
  )
}
