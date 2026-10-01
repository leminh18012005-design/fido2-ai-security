import { useEffect, useState } from 'react'
import { startAuthentication, startRegistration } from '@simplewebauthn/browser'
import axios from 'axios'
import { api } from './api'

type RiskResult = {
  success: boolean
  authentication: 'verified'
  risk_score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  session_id?: string
  access_token?: string
  step_up_required?: boolean
  step_up_challenge_id?: string
  demo_otp?: string
  role?: 'user' | 'admin'
  message: string
}

type SimulationResult = {
  login_attempt_id: string
  risk_score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  explanation: string
  engine: 'MOCK AI'
}

function errorMessage(error: unknown): string {
  if (axios.isAxiosError(error)) {
    const detail: unknown = error.response?.data?.detail ?? error.response?.data?.message
    if (typeof detail === 'string') return detail
    if (Array.isArray(detail)) return detail.map((item) => item.msg ?? 'Invalid request').join('; ')
    return error.message
  }
  return error instanceof Error ? error.message : 'Something went wrong.'
}

export default function App() {
  const [path, setPath] = useState(window.location.pathname)
  const [mode, setMode] = useState<'login' | 'register'>('login')
  const [username, setUsername] = useState('')
  const [email, setEmail] = useState('')
  const [displayName, setDisplayName] = useState('')
  const [userId, setUserId] = useState('')
  const [recoveryCode, setRecoveryCode] = useState('')
  const [stepUpId, setStepUpId] = useState('')
  const [demoScenario, setDemoScenario] = useState('')
  const [otp, setOtp] = useState('')
  const [result, setResult] = useState<RiskResult | null>(null)
  const [message, setMessage] = useState('Ready when you are.')
  const [busy, setBusy] = useState(false)
  const [activeSession, setActiveSession] = useState(sessionStorage.getItem('session_id') ?? '')

  useEffect(() => {
    const onPopState = () => setPath(window.location.pathname)
    window.addEventListener('popstate', onPopState)
    return () => window.removeEventListener('popstate', onPopState)
  }, [])

  function navigate(nextPath: string) {
    window.history.pushState({}, '', nextPath)
    setPath(nextPath)
  }

  async function registerPasskey() {
    setBusy(true)
    setMessage('Creating your account...')
    setResult(null)
    try {
      let createdUserId = userId
      if (!createdUserId) {
        const account = await api.post('/auth/users', { username, email, display_name: displayName })
        createdUserId = account.data.user_id
        setUserId(createdUserId)
        setRecoveryCode(account.data.recovery_code)
      }
      setMessage('Waiting for your authenticator...')
      const options = await api.post('/auth/passkey/register/options', { user_id: createdUserId })
      const credential = await startRegistration({ optionsJSON: options.data })
      setMessage('Verifying your new passkey...')
      const verified = await api.post('/auth/passkey/register/verify', { user_id: createdUserId, credential })
      if (verified.data.recovery_code) setRecoveryCode(verified.data.recovery_code)
      setMode('login')
      setMessage('Passkey registered successfully. You can sign in now.')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  async function loginWithPasskey() {
    setBusy(true)
    setMessage('Preparing passkey authentication...')
    setResult(null)
    try {
      const options = await api.post('/auth/passkey/login/options', { username })
      setMessage('Waiting for your authenticator...')
      const credential = await startAuthentication({ optionsJSON: options.data })
      setMessage('Verifying FIDO2 response and evaluating risk...')
      const response = await api.post<RiskResult>('/auth/passkey/login/verify', { username, credential, demo_risk_scenario: demoScenario || undefined })
      setResult(response.data)
      setMessage(response.data.message)
      if (response.data.access_token && response.data.session_id) {
        sessionStorage.setItem('session_token', response.data.access_token)
        sessionStorage.setItem('session_id', response.data.session_id)
        setActiveSession(response.data.session_id)
        navigate(response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
      }
      if (response.data.step_up_challenge_id) setStepUpId(response.data.step_up_challenge_id)
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  async function verifyOtp() {
    setBusy(true)
    try {
      const response = await api.post('/auth/step-up/verify', { step_up_challenge_id: stepUpId, code: otp })
      const token: string = response.data.access_token
      const sessionId: string = response.data.session_id
      sessionStorage.setItem('session_token', token)
      sessionStorage.setItem('session_id', sessionId)
      setActiveSession(sessionId)
      setStepUpId('')
      setOtp('')
      setMessage('Additional verification complete. Session created.')
      navigate(response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  async function logout() {
    if (!activeSession) return
    setBusy(true)
    try {
      await api.post('/auth/passkey/logout', { session_id: activeSession })
      sessionStorage.removeItem('session_token')
      sessionStorage.removeItem('session_id')
      setActiveSession('')
      setMessage('Session revoked. You are signed out.')
      navigate('/login')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  if (path === '/tester/simulation') return <TesterPanel onBack={() => navigate('/login')} />
  if (path === '/recovery') return <RecoveryPanel onBack={() => navigate('/login')} />
  if (path === '/admin/setup') return <AdminSetupPanel onBack={() => navigate('/login')} />
  if (path.startsWith('/admin/')) return <AdminConsole path={path} onNavigate={navigate} onSignOut={logout} />
  if (['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/alerts', '/profile'].includes(path)) {
    return <UserConsole path={path} onNavigate={navigate} onSignOut={logout} />
  }

  const riskClass = result?.risk_level.toLowerCase() ?? ''
  return (
    <div className="app-shell">
      <header className="topbar">
        <a className="brand" href="#home" aria-label="FIDO2 Security home"><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a>
        <div className="topbar-right"><button className="quiet-button" onClick={() => navigate('/tester/simulation')}>Risk simulation</button><span className="demo-chip"><span className="pulse-dot" /> DEMO / MOCK AI</span><button className="quiet-button" onClick={logout} disabled={!activeSession || busy}>{activeSession ? 'Sign out' : 'No active session'}</button></div>
      </header>

      <main className="layout" id="home">
        <section className="hero-column">
          <div className="eyebrow"><span className="eyebrow-line" /> PASSWORDLESS SECURITY</div>
          <h1>One tap.<br /><span>One trusted identity.</span></h1>
          <p className="hero-copy">Sign in with a passkey protected by your device. Every verified login gets a risk check before a session is created.</p>
          <div className="flow-card" aria-label="Authentication flow">
            <div className="flow-step"><span className="flow-icon">01</span><span><b>Verify your passkey</b><small>Origin, challenge and signature</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">02</span><span><b>Assess login risk</b><small>DEMO / MOCK AI engine</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">03</span><span><b>Protect the session</b><small>Allow, verify more, or block</small></span><i>✓</i></div>
          </div>
          <div className="trust-note"><span className="lock-icon">⌑</span><span>Your private key stays on your authenticator.<br /><b>This server stores only its public key.</b></span></div>
        </section>

        <section className="auth-column">
          <div className="auth-card">
            <div className="card-heading"><div><div className="section-kicker">SECURE ACCESS</div><h2>{mode === 'login' ? 'Welcome back' : 'Create your account'}</h2><p>{mode === 'login' ? 'Use your passkey to continue.' : 'Set up your account and register a real passkey.'}</p></div><div className="shield-icon">✳</div></div>
            <div className="mode-tabs" role="tablist" aria-label="Authentication mode"><button className={mode === 'login' ? 'selected' : ''} onClick={() => { setMode('login'); setMessage('Ready when you are.') }} role="tab" aria-selected={mode === 'login'}>Sign in</button><button className={mode === 'register' ? 'selected' : ''} onClick={() => { setMode('register'); setMessage('Create an account, then add a passkey.') }} role="tab" aria-selected={mode === 'register'}>Register</button></div>
            <form className="auth-form" onSubmit={(event) => { event.preventDefault(); void (mode === 'login' ? loginWithPasskey() : registerPasskey()) }}>
              <label htmlFor="username">Username</label><input id="username" autoComplete="username webauthn" value={username} onChange={(event) => setUsername(event.target.value)} placeholder="e.g. minh.nguyen" required />
              {mode === 'login' && <><label htmlFor="riskScenario">Risk scenario <span className="field-hint">DEMO / MOCK AI</span></label><select id="riskScenario" value={demoScenario} onChange={(event) => setDemoScenario(event.target.value)}><option value="">Automatic (localhost → LOW)</option><option value="LOW">LOW · ALLOW</option><option value="MEDIUM">MEDIUM · STEP_UP</option><option value="HIGH">HIGH · BLOCK</option></select></>}
              {mode === 'register' && <><label htmlFor="email">Email</label><input id="email" type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required /><label htmlFor="displayName">Display name</label><input id="displayName" autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder="Your name" required /></>}
              <button className="primary-button" type="submit" disabled={busy || (mode === 'login' ? !username : !username || !email || !displayName)}><span>{busy ? 'Please wait…' : mode === 'login' ? 'Continue with passkey' : 'Create account & passkey'}</span><span aria-hidden="true">↗</span></button>
            </form>
            <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
            {userId && <div className="account-note">Account ID <code>{userId}</code></div>}
            {recoveryCode && <div className="recovery-code-note"><b>Save this one-time recovery code</b><code>{recoveryCode}</code><small>The database stores only its hash. This code is shown only now.</small><button type="button" className="recovery-link" onClick={() => setRecoveryCode('')}>I saved it · hide code</button></div>}
            {mode === 'login' && <button className="recovery-link" type="button" onClick={() => navigate('/recovery')}>Lost access to your passkey? Recover account</button>}
            {mode === 'login' && <button className="recovery-link admin-setup-link" type="button" onClick={() => navigate('/admin/setup')}>First-time local admin passkey setup</button>}
            {result && <div className={`risk-panel ${riskClass}`}>
              <div className="risk-topline"><span>RISK ASSESSMENT</span><span className="risk-level">{result.risk_level}</span></div>
              <div className="risk-score-row"><strong>{Math.round(result.risk_score * 100)}<small>%</small></strong><div><span>Decision</span><b>{result.action}</b></div></div>
              <div className="risk-meter"><span style={{ width: `${result.risk_score * 100}%` }} /></div><p>Demo risk engine · {result.message}</p>
              {result.action === 'STEP_UP' && <div className="otp-box"><label htmlFor="otp">Additional verification code</label>{result.demo_otp && <div className="demo-code">Demo OTP <strong>{result.demo_otp}</strong></div>}<div className="otp-row"><input id="otp" inputMode="numeric" autoComplete="one-time-code" value={otp} onChange={(event) => setOtp(event.target.value)} placeholder="000000" maxLength={6} /><button onClick={() => void verifyOtp()} disabled={busy || otp.length < 6}>Verify</button></div></div>}
              {(result.session_id || activeSession) && <div className="session-note"><span className="session-dot" /> Session active · {(result.session_id ?? activeSession).slice(0, 8)}…</div>}
            </div>}
          </div>
          <div className="card-foot"><span>Protected by WebAuthn</span><span>LOCALHOST · FIDO2</span></div>
        </section>
      </main>
      <footer className="footer"><span>FIDO GUARD <i>·</i> PASSKEY SECURITY CONSOLE</span><span>BUILT FOR TRUST, DESIGNED FOR PEOPLE</span></footer>
    </div>
  )
}

function TesterPanel({ onBack }: { onBack: () => void }) {
  const [username, setUsername] = useState('demo')
  const [customIp, setCustomIp] = useState('203.0.113.77')
  const [customCountry, setCustomCountry] = useState('US')
  const [customCity, setCustomCity] = useState('Unknown')
  const [customLatitude, setCustomLatitude] = useState('')
  const [customLongitude, setCustomLongitude] = useState('')
  const [previousCountry, setPreviousCountry] = useState('VN')
  const [previousLatitude, setPreviousLatitude] = useState('')
  const [previousLongitude, setPreviousLongitude] = useState('')
  const [loginTime, setLoginTime] = useState('')
  const [knownDevice, setKnownDevice] = useState(false)
  const [scenario, setScenario] = useState<'LOW' | 'MEDIUM' | 'HIGH' | 'CUSTOM'>('LOW')
  const [result, setResult] = useState<SimulationResult | null>(null)
  const [message, setMessage] = useState('Choose a scenario to record a simulated risk assessment.')
  const [busy, setBusy] = useState(false)

  async function run(nextScenario: typeof scenario) {
    setScenario(nextScenario)
    setBusy(true)
    setMessage('Saving simulated login attempt and evaluating the mock engine...')
    try {
      const response = await api.post<SimulationResult>('/tester/simulate', {
        username,
        scenario: nextScenario,
        ip_address: nextScenario === 'CUSTOM' ? customIp : undefined,
        user_agent: navigator.userAgent,
        location: nextScenario === 'LOW' ? 'Local network' : nextScenario === 'MEDIUM' ? 'Unusual location' : customCity,
        country_code: nextScenario === 'LOW' ? 'VN' : nextScenario === 'MEDIUM' ? 'US' : customCountry,
        city: nextScenario === 'LOW' ? 'Hai Phong' : nextScenario === 'MEDIUM' ? 'Unknown' : customCity,
        latitude: customLatitude ? Number(customLatitude) : undefined,
        longitude: customLongitude ? Number(customLongitude) : undefined,
        previous_country: previousCountry,
        previous_latitude: previousLatitude ? Number(previousLatitude) : undefined,
        previous_longitude: previousLongitude ? Number(previousLongitude) : undefined,
        login_time: loginTime ? new Date(loginTime).toISOString() : undefined,
        known_device: nextScenario === 'LOW' || knownDevice,
      })
      setResult(response.data)
      setMessage(response.data.explanation)
    } catch (error) {
      setMessage(errorMessage(error))
      setResult(null)
    } finally {
      setBusy(false)
    }
  }

  return <div className="app-shell">
    <header className="topbar"><a className="brand" href="/login" onClick={(event) => { event.preventDefault(); onBack() }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><span className="demo-chip"><span className="pulse-dot" /> DEMO / MOCK AI</span></header>
    <main className="simulation-layout">
      <div className="eyebrow"><span className="eyebrow-line" /> UC17 · TESTER WORKSPACE</div>
      <h1>Risk context<br /><span>simulation.</span></h1>
      <p className="hero-copy">Run a mock assessment that records a simulated login attempt. It never creates an authenticated session.</p>
      <section className="simulation-card">
        <div className="simulation-title"><div><div className="section-kicker">QUICK SCENARIO</div><h2>Choose an outcome</h2></div><span className="simulation-tag">MOCK ONLY</span></div>
        <label htmlFor="sim-user">Demo account</label><input id="sim-user" value={username} onChange={(event) => setUsername(event.target.value)} placeholder="demo" />
        <div className="scenario-buttons"><button className="scenario-low" onClick={() => void run('LOW')} disabled={busy}>LOW RISK<span>127.0.0.1 · ALLOW</span></button><button className="scenario-medium" onClick={() => void run('MEDIUM')} disabled={busy}>MEDIUM RISK<span>192.168.1.20 · STEP_UP</span></button><button className="scenario-high" onClick={() => void run('HIGH')} disabled={busy}>HIGH RISK<span>Abnormal context · BLOCK</span></button></div>
        <div className="custom-row"><label htmlFor="custom-ip">Custom IP</label><input id="custom-ip" value={customIp} onChange={(event) => setCustomIp(event.target.value)} /><button onClick={() => void run('CUSTOM')} disabled={busy}>Simulate custom</button></div>
        <div className="custom-context-grid"><label>Country<input value={customCountry} maxLength={2} onChange={(event) => setCustomCountry(event.target.value.toUpperCase())} /></label><label>City<input value={customCity} onChange={(event) => setCustomCity(event.target.value)} /></label><label>Latitude<input type="number" value={customLatitude} onChange={(event) => setCustomLatitude(event.target.value)} placeholder="Optional" /></label><label>Longitude<input type="number" value={customLongitude} onChange={(event) => setCustomLongitude(event.target.value)} placeholder="Optional" /></label><label>Previous country<input value={previousCountry} maxLength={2} onChange={(event) => setPreviousCountry(event.target.value.toUpperCase())} /></label><label>Previous latitude<input type="number" value={previousLatitude} onChange={(event) => setPreviousLatitude(event.target.value)} placeholder="Optional" /></label><label>Previous longitude<input type="number" value={previousLongitude} onChange={(event) => setPreviousLongitude(event.target.value)} placeholder="Optional" /></label><label>Login time<input type="datetime-local" value={loginTime} onChange={(event) => setLoginTime(event.target.value)} /></label></div><label className="known-device-toggle"><input type="checkbox" checked={knownDevice} onChange={(event) => setKnownDevice(event.target.checked)} /> Known device</label>
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        {result && <div className={`risk-panel ${result.risk_level.toLowerCase()}`}><div className="risk-topline"><span>RISK ASSESSMENT</span><span className="risk-level">{result.risk_level}</span></div><div className="risk-score-row"><strong>{Math.round(result.risk_score * 100)}<small>%</small></strong><div><span>Decision</span><b>{result.action}</b></div></div><div className="risk-meter"><span style={{ width: `${result.risk_score * 100}%` }} /></div><p>DEMO / MOCK AI · attempt {result.login_attempt_id.slice(0, 8)}…</p></div>}
      </section>
      <button className="back-link" onClick={onBack}>← Back to passkey login</button>
    </main>
    <footer className="footer"><span>UC17 · SIMULATED ATTEMPTS ARE MARKED IN THE DATABASE</span><span>NO SESSION IS CREATED</span></footer>
  </div>
}

function RecoveryPanel({ onBack }: { onBack: () => void }) {
  const [username, setUsername] = useState('')
  const [code, setCode] = useState('')
  const [message, setMessage] = useState('Recovery will register a new passkey and will not create a session.')
  const [busy, setBusy] = useState(false)
  async function recover() {
    setBusy(true)
    try {
      const response = await api.post('/auth/recovery', { username, code })
      const credential = await startRegistration({ optionsJSON: response.data.options })
      const verified = await api.post('/auth/passkey/register/verify', { user_id: response.data.user_id, credential })
      setMessage(verified.data.recovery_code ? `New passkey registered. Save this new recovery code: ${verified.data.recovery_code}` : 'New passkey registered. Sign in with it to create a session.')
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <div className="app-shell"><header className="topbar"><a className="brand" href="/login" onClick={(event) => { event.preventDefault(); onBack() }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><span className="demo-chip"><span className="pulse-dot" /> ACCOUNT RECOVERY</span></header><main className="recovery-layout"><div className="eyebrow"><span className="eyebrow-line" /> RECOVERY · NO SESSION CREATED</div><h1>Prove it’s<br /><span>your account.</span></h1><p className="hero-copy">Use your saved one-time recovery code to register a new passkey. The old passkey is not reactivated.</p><section className="auth-card recovery-card"><label htmlFor="recoveryUser">Username or email</label><input id="recoveryUser" value={username} onChange={(event) => setUsername(event.target.value)} autoComplete="username" /><label htmlFor="recoveryCode">Recovery code</label><input id="recoveryCode" value={code} onChange={(event) => setCode(event.target.value)} autoComplete="off" /><button className="primary-button" onClick={() => void recover()} disabled={busy || !username || !code}>{busy ? 'Please wait…' : 'Verify code & create a new passkey'}<span>↗</span></button><div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div><button className="back-link" onClick={onBack}>← Back to sign in</button></section></main><footer className="footer"><span>RECOVERY CODE IS HASHED AT REST</span><span>PASSKEY REQUIRED BEFORE SIGN IN</span></footer></div>
}

function AdminSetupPanel({ onBack }: { onBack: () => void }) {
  const [setupToken, setSetupToken] = useState('')
  const [message, setMessage] = useState('Enter the local ADMIN_SETUP_TOKEN configured in backend/.env.')
  const [busy, setBusy] = useState(false)
  async function setup() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/register/options', { username: 'admin', setup_token: setupToken })
      const credential = await startRegistration({ optionsJSON: options.data })
      const verified = await api.post('/auth/passkey/register/verify', { username: 'admin', credential })
      setMessage(verified.data.recovery_code ? `Admin passkey registered. Save this one-time recovery code: ${verified.data.recovery_code}` : 'Admin passkey registered. Sign in with the admin account.')
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <div className="app-shell"><header className="topbar"><a className="brand" href="/login" onClick={(event) => { event.preventDefault(); onBack() }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><span className="demo-chip"><span className="pulse-dot" /> ADMIN ENROLLMENT</span></header><main className="recovery-layout"><div className="eyebrow"><span className="eyebrow-line" /> ONE-TIME LOCAL SETUP</div><h1>Enroll the<br /><span>administrator.</span></h1><p className="hero-copy">This setup token is checked by the backend and is never stored in the browser.</p><section className="auth-card recovery-card"><label htmlFor="adminSetupToken">Admin setup token</label><input id="adminSetupToken" type="password" autoComplete="off" value={setupToken} onChange={(event) => setSetupToken(event.target.value)} /><button className="primary-button" onClick={() => void setup()} disabled={busy || !setupToken}>{busy ? 'Please wait…' : 'Register admin passkey'}<span>↗</span></button><div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div><button className="back-link" onClick={onBack}>← Back to sign in</button></section></main><footer className="footer"><span>ADMIN ROLE IS ASSIGNED ONLY BY DATABASE SEED</span><span>REAL WEBAUTHN CREDENTIAL REQUIRED</span></footer></div>
}

function UserConsole({ path, onNavigate, onSignOut }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void> }) {
  const [data, setData] = useState<Record<string, unknown>[]>([])
  const [summary, setSummary] = useState<Record<string, unknown> | null>(null)
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [history, setHistory] = useState<Record<string, unknown>[]>([])
  const [message, setMessage] = useState('Loading your security data...')
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage('Loading your security data...')
      try {
        const profileResponse = await api.get('/auth/me')
        if (alive) setProfile(profileResponse.data)
        if (path === '/dashboard' || path === '/profile') {
          const summaryResponse = await api.get('/dashboard')
          if (alive) { setSummary(summaryResponse.data); setMessage('Your account security overview.') }
        } else if (path === '/passkeys') {
          const response = await api.get('/auth/passkeys')
          if (alive) { setData(response.data); setMessage(`${response.data.length} passkey(s) on this account.`) }
        } else if (path === '/devices') {
          const response = await api.get('/devices')
          if (alive) { setData(response.data); setMessage(`${response.data.length} registered device(s).`) }
        } else if (path === '/sessions') {
          const response = await api.get('/sessions')
          if (alive) { setData(response.data); setMessage(`${response.data.filter((item: Record<string, unknown>) => item.active).length} active session(s).`) }
        } else {
          const [historyResponse, alertResponse] = await Promise.all([api.get('/security/login-history'), api.get('/security/alerts')])
          if (alive) { setHistory(historyResponse.data); setData(alertResponse.data); setMessage('Recent sign-ins and security alerts.') }
        }
      } catch (error) {
        if (alive) setMessage(errorMessage(error))
      }
    }
    void load()
    return () => { alive = false }
  }, [path, reload])

  async function addPasskey() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/add/options')
      const credential = await startRegistration({ optionsJSON: options.data })
      await api.post('/auth/passkey/add/verify', { user_id: profile?.id, credential })
      setMessage('Additional passkey registered successfully.')
      setReload((value) => value + 1)
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }

  async function doAction(action: () => Promise<unknown>, success: string) {
    setBusy(true)
    try { await action(); setMessage(success); setReload((value) => value + 1) }
    catch (error) { setMessage(errorMessage(error)) }
    finally { setBusy(false) }
  }

  const title: Record<string, string> = { '/dashboard': 'Security overview', '/profile': 'Your account', '/passkeys': 'Passkey management', '/devices': 'Devices', '/sessions': 'Sessions', '/security': 'Login history & alerts', '/alerts': 'Login history & alerts' }
  const navItems = [['/dashboard', 'Overview'], ['/passkeys', 'Passkeys'], ['/devices', 'Devices'], ['/sessions', 'Sessions'], ['/security', 'Security history']] as const

  return <div className="app-shell console-shell">
    <header className="topbar"><a className="brand" href="/dashboard" onClick={(event) => { event.preventDefault(); onNavigate('/dashboard') }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><div className="topbar-right"><span className="demo-chip"><span className="pulse-dot" /> DEMO / MOCK AI</span><button className="quiet-button" onClick={() => void onSignOut()}>Sign out</button></div></header>
    <div className="console-layout"><aside className="console-nav"><div className="section-kicker">ACCOUNT</div>{navItems.map(([href, label]) => <button key={href} className={path === href || (href === '/security' && path === '/alerts') ? 'active' : ''} onClick={() => onNavigate(href)}>{label}</button>)}<div className="console-nav-divider" /><button onClick={() => onNavigate('/tester/simulation')}>Risk simulation</button></aside>
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">FIDO2 SECURITY CONSOLE</div><h1>{title[path] ?? 'Security overview'}</h1><p>{profile ? `Signed in as ${String(profile.display_name)} · ${String(profile.role)}` : 'Your authentication activity and account protections.'}</p></div>{path === '/passkeys' && <button className="primary-button compact" onClick={() => void addPasskey()} disabled={busy}>+ Add passkey</button>}{path === '/sessions' && <button className="danger-button" onClick={() => void doAction(() => api.post('/sessions/logout-all'), 'All sessions revoked.')} disabled={busy}>Logout all</button>}</div>
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        {(path === '/dashboard' || path === '/profile') && summary && <><div className="metric-grid">{[['Passkeys', summary.passkeys], ['Devices', summary.devices], ['Active sessions', summary.active_sessions], ['Unread alerts', summary.unread_alerts]].map(([label, value]) => <div className="metric-card" key={String(label)}><span>{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}</div><section className="data-card"><div className="data-card-heading">Account details</div><div className="profile-row"><span>Username</span><b>{String(profile?.username ?? '')}</b></div><div className="profile-row"><span>Email</span><b>{String(profile?.email ?? '')}</b></div><div className="profile-row"><span>Account status</span><b>{String(profile?.status ?? '')}</b></div><div className="profile-row"><span>Last successful login</span><b>{String(summary.last_successful_login ?? 'No successful login recorded')}</b></div></section></>}
        {path === '/passkeys' && <DataTable rows={data} columns={['nickname', 'device', 'attachment', 'device_type', 'status', 'created_at', 'last_used_at']} renderActions={(row) => <><button className="table-action" onClick={() => { const nickname = window.prompt('New passkey name', String(row.nickname ?? 'Passkey')); if (nickname) void doAction(() => api.patch(`/auth/passkeys/${row.id}`, { nickname }), 'Passkey name updated.') }}>Rename</button><button className="table-action danger-text" disabled={row.status !== 'active'} onClick={() => void doAction(() => api.delete(`/auth/passkeys/${row.id}`), 'Passkey revoked.')}>Revoke</button></>} />}
        {path === '/devices' && <DataTable rows={data} columns={['device_name', 'device_type', 'os', 'browser', 'is_trusted', 'last_ip', 'last_seen_at', 'login_count']} renderActions={(row) => <><button className="table-action" onClick={() => void doAction(() => api.patch(`/devices/${row.id}/trust`, { is_trusted: !row.is_trusted }), 'Device trust updated.')}>{row.is_trusted ? 'Untrust' : 'Trust'}</button><button className="table-action danger-text" onClick={() => void doAction(() => api.delete(`/devices/${row.id}`), 'Device sessions revoked.')}>Revoke sessions</button></>} />}
        {path === '/sessions' && <DataTable rows={data} columns={['ip_address', 'user_agent', 'risk_level', 'step_up_completed', 'created_at', 'last_active_at', 'expires_at', 'active', 'current']} renderActions={(row) => <button className="table-action danger-text" disabled={!row.active} onClick={() => void doAction(() => api.delete(`/sessions/${row.id}`), 'Session revoked.')}>Revoke</button>} />}
        {(path === '/security' || path === '/alerts') && <><section className="data-card"><div className="data-card-heading">Login history</div><DataTable rows={history} columns={['created_at', 'ip_address', 'city', 'method', 'status', 'risk_level', 'decision', 'is_simulated']} /></section><section className="data-card"><div className="data-card-heading">Security alerts</div><DataTable rows={data} columns={['type', 'severity', 'message', 'created_at', 'is_read']} renderActions={(row) => row.is_read ? null : <button className="table-action" onClick={() => void doAction(() => api.patch(`/security/alerts/${row.id}/read`), 'Alert marked as read.')}>Mark read</button>} /></section></>}
      </main></div>
    <footer className="footer"><span>ACCOUNT SECURITY · PUBLIC KEYS ONLY</span><span>SESSION STATUS IS VERIFIED BY THE API</span></footer>
  </div>
}

function DataTable({ rows, columns, renderActions }: { rows: Record<string, unknown>[]; columns: string[]; renderActions?: (row: Record<string, unknown>) => React.ReactNode }) {
  if (!rows.length) return <div className="empty-state">Nothing to show yet.</div>
  return <div className="table-scroll"><table><thead><tr>{columns.map((column) => <th key={column}>{column.replaceAll('_', ' ')}</th>)}{renderActions && <th>Actions</th>}</tr></thead><tbody>{rows.map((row, index) => <tr key={String(row.id ?? index)}>{columns.map((column) => <td key={column}>{row[column] == null || row[column] === '' ? '—' : String(row[column])}</td>)}{renderActions && <td className="actions-cell">{renderActions(row)}</td>}</tr>)}</tbody></table></div>
}

function AdminConsole({ path, onNavigate, onSignOut }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void> }) {
  const [rows, setRows] = useState<Record<string, unknown>[]>([])
  const [dashboard, setDashboard] = useState<Record<string, unknown> | null>(null)
  const [message, setMessage] = useState('Loading administrator data...')
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [search, setSearch] = useState('')
  const names: Record<string, string> = { '/admin/dashboard': 'Monitoring dashboard', '/admin/users': 'User management', '/admin/risk-policies': 'Risk policies', '/admin/audit-logs': 'Audit logs', '/admin/feedback': 'Risk feedback', '/admin/ai-models': 'AI model metadata' }

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage('Loading administrator data...')
      try {
        const profile = await api.get('/auth/me')
        if (profile.data.role !== 'admin') throw new Error('Administrator access is required')
        if (path === '/admin/dashboard') {
          const response = await api.get('/admin/dashboard')
          if (alive) { setDashboard(response.data); setMessage('Live figures from the PostgreSQL database.') }
        } else if (path === '/admin/users') {
          const response = await api.get('/admin/users', { params: { search: search || undefined } })
          if (alive) { setRows(response.data); setMessage(`${response.data.length} user(s) shown.`) }
        } else {
          const endpoint = path === '/admin/risk-policies' ? '/admin/risk-policies' : path === '/admin/audit-logs' ? '/admin/audit-logs' : path === '/admin/feedback' ? '/admin/risk-assessments' : '/admin/ai-models'
          const response = await api.get(endpoint)
          if (alive) { setRows(response.data); setMessage(`${response.data.length} record(s) shown.`) }
        }
      } catch (error) { if (alive) setMessage(errorMessage(error)) }
    }
    void load()
    return () => { alive = false }
  }, [path, reload, search])

  async function action(operation: () => Promise<unknown>, success: string) {
    setBusy(true)
    try { await operation(); setMessage(success); setReload((value) => value + 1) }
    catch (error) { setMessage(errorMessage(error)) }
    finally { setBusy(false) }
  }

  async function createModel() {
    const name = window.prompt('Model name', 'Risk model')
    if (!name) return
    const version = window.prompt('Version', '1.0')
    if (!version) return
    void action(() => api.post('/admin/ai-models', { name, version, algorithm: 'external-service', artifact_path: 'metadata-only', feature_schema: {}, status: 'training' }), 'Model metadata saved.')
  }

  const nav = [['/admin/dashboard', 'Dashboard'], ['/admin/users', 'Users'], ['/admin/risk-policies', 'Risk policies'], ['/admin/audit-logs', 'Audit logs'], ['/admin/feedback', 'Risk feedback'], ['/admin/ai-models', 'AI models']] as const
  const riskCounts = dashboard?.risk_distribution as Record<string, unknown> | undefined
  const userCounts = dashboard?.users as Record<string, unknown> | undefined
  const recent = dashboard?.recent_logins as Record<string, unknown>[] | undefined
  const alerts = dashboard?.recent_alerts as Record<string, unknown>[] | undefined

  return <div className="app-shell console-shell"><header className="topbar"><a className="brand" href="/admin/dashboard" onClick={(event) => { event.preventDefault(); onNavigate('/admin/dashboard') }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><div className="topbar-right"><span className="demo-chip"><span className="pulse-dot" /> ADMIN · MOCK AI</span><button className="quiet-button" onClick={() => void onSignOut()}>Sign out</button></div></header>
    <div className="console-layout"><aside className="console-nav"><div className="section-kicker">ADMINISTRATION</div>{nav.map(([href, label]) => <button key={href} className={path === href ? 'active' : ''} onClick={() => onNavigate(href)}>{label}</button>)}</aside>
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">ROLE-PROTECTED · ADMIN</div><h1>{names[path] ?? 'Admin'}</h1><p>Management actions are checked by the backend on every request.</p></div>{path === '/admin/ai-models' && <button className="primary-button compact" onClick={() => void createModel()} disabled={busy}>+ Add model metadata</button>}</div>
        {path === '/admin/users' && <input className="admin-search" aria-label="Search users" placeholder="Search username, email or display name" value={search} onChange={(event) => setSearch(event.target.value)} />}
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        {path === '/admin/dashboard' && dashboard && <><div className="metric-grid">{[['Total users', userCounts?.total], ['Active users', userCounts?.active], ['Locked users', userCounts?.locked], ['Passkeys', dashboard.passkeys], ['Active sessions', dashboard.active_sessions], ['Blocked logins', dashboard.blocked_logins], ['Step-up events', dashboard.step_up_events], ['LOW assessments', riskCounts?.low], ['MEDIUM assessments', riskCounts?.medium], ['HIGH assessments', riskCounts?.high]].map(([label, value]) => <div className="metric-card" key={String(label)}><span>{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}</div><section className="data-card"><div className="data-card-heading">Recent login activity</div><DataTable rows={recent ?? []} columns={['username', 'ip_address', 'status', 'risk_level', 'decision', 'created_at']} /></section><section className="data-card"><div className="data-card-heading">Recent security alerts</div><DataTable rows={alerts ?? []} columns={['user_id', 'type', 'severity', 'message', 'created_at']} /></section></>}
        {path === '/admin/users' && <DataTable rows={rows} columns={['username', 'email', 'display_name', 'role', 'status', 'email_verified', 'failed_attempts', 'last_login_at', 'created_at']} renderActions={(row) => <select className="table-select" aria-label={`Change status for ${row.username}`} value={String(row.status)} onChange={(event) => void action(() => api.patch(`/admin/users/${row.id}/status`, { status: event.target.value }), 'User status updated.')}><option value="active">Active</option><option value="locked">Locked</option><option value="disabled">Disabled</option><option value="pending">Pending</option></select>} />}
        {path === '/admin/risk-policies' && <DataTable rows={rows} columns={['name', 'allow_threshold', 'deny_threshold', 'max_failed_attempts', 'lockout_minutes', 'step_up_methods', 'otp_ttl_seconds', 'session_ttl_minutes', 'blocked_countries', 'is_active']} renderActions={(row) => <button className="table-action" onClick={() => { const allow = window.prompt('Allow threshold (0-1)', String(row.allow_threshold)); const deny = window.prompt('Deny threshold (0-1)', String(row.deny_threshold)); if (allow && deny) void action(() => api.patch(`/admin/risk-policies/${row.id}`, { allow_threshold: Number(allow), deny_threshold: Number(deny) }), 'Risk policy thresholds updated.') }}>Edit thresholds</button>} />}
        {path === '/admin/audit-logs' && <DataTable rows={rows} columns={['id', 'actor_id', 'action', 'entity_type', 'entity_id', 'ip_address', 'details', 'created_at']} />}
        {path === '/admin/feedback' && <DataTable rows={rows} columns={['username', 'risk_level', 'decision', 'risk_score', 'is_simulated', 'created_at']} renderActions={(row) => <><button className="table-action" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: row.id, label: 'legitimate' }), 'Assessment labeled legitimate.')}>Legitimate</button><button className="table-action danger-text" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: row.id, label: 'fraud' }), 'Assessment labeled fraud.')}>Fraud</button></>} />}
        {path === '/admin/ai-models' && <DataTable rows={rows} columns={['name', 'version', 'algorithm', 'artifact_path', 'training_samples', 'status', 'activated_at', 'created_at']} />}
      </main></div><footer className="footer"><span>ADMIN OPERATIONS ARE AUDITED</span><span>ROLE CHECKED BY FASTAPI</span></footer></div>
}
