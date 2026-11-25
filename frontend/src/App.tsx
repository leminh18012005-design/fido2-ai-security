import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from 'react'
import { Activity, Bell, KeyRound, Monitor, Moon, ShieldAlert, ShieldCheck, Users, Sun } from 'lucide-react'
import { startAuthentication, startRegistration, type PublicKeyCredentialRequestOptionsJSON } from '@simplewebauthn/browser'
import axios from 'axios'
import { api } from './api'
import { useTranslation } from 'react-i18next'
import { NotificationBell, NotificationCenterPage } from './NotificationCenter'
import { Area, AreaChart, Bar, BarChart, CartesianGrid, Cell, Legend, Pie, PieChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts'
import LanguageSwitcher from './LanguageSwitcher'
import i18n from './i18n'

type RiskResult = {
  success: boolean
  authentication: 'verified'
  risk_score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  engine?: 'GEMINI AI'
  explanation?: string
  session_id?: string
  access_token?: string
  step_up_required?: boolean
  manual_review_pending?: boolean
  step_up_challenge_id?: string
  step_up_options?: PublicKeyCredentialRequestOptionsJSON
  role?: 'user' | 'admin'
  message: string
  requires_password_setup?: boolean
}

function readLoginRiskData(): RiskResult | null {
  try {
    const raw = sessionStorage.getItem('login_risk_data')
    if (!raw) return null
    const value: unknown = JSON.parse(raw)
    if (!value || typeof value !== 'object') return null
    const risk = value as Partial<RiskResult>
    if (typeof risk.risk_score !== 'number' || !Number.isFinite(risk.risk_score)) return null
    if (!['LOW', 'MEDIUM', 'HIGH'].includes(String(risk.risk_level))) return null
    if (!['ALLOW', 'STEP_UP', 'BLOCK'].includes(String(risk.action))) return null
    return risk as RiskResult
  } catch { return null }
}

function HeaderRiskBadge({ riskData }: { riskData: RiskResult | null }) {
  const [open, setOpen] = useState(false)
  const rootRef = useRef<HTMLDivElement>(null)
  useEffect(() => {
    if (!open) return
    const onPointerDown = (event: PointerEvent) => { if (!rootRef.current?.contains(event.target as Node)) setOpen(false) }
    const onKeyDown = (event: KeyboardEvent) => { if (event.key === 'Escape') setOpen(false) }
    document.addEventListener('pointerdown', onPointerDown)
    document.addEventListener('keydown', onKeyDown)
    return () => { document.removeEventListener('pointerdown', onPointerDown); document.removeEventListener('keydown', onKeyDown) }
  }, [open])
  if (!riskData) return null
  const level = riskData.risk_level.toLowerCase()
  const score = Math.round(Math.min(1, Math.max(0, riskData.risk_score)) * 100)
  const action = riskData.action === 'ALLOW' ? 'Allowed' : riskData.action === 'STEP_UP' ? 'Step-up authentication' : 'Blocked'
  return <div className="header-risk-wrap" ref={rootRef}>
    <button type="button" className={`header-risk-badge ${level}`} aria-haspopup="dialog" aria-expanded={open} aria-controls="header-risk-popover" onClick={() => setOpen(value => !value)}>
      <ShieldCheck size={14} aria-hidden="true" /><span>Risk {level}</span><strong>{score}</strong>
    </button>
    {open && <section className={`header-risk-popover risk-panel ${level}`} id="header-risk-popover" role="dialog" aria-label="Login risk details">
      <div className="risk-topline"><span>LOGIN RISK ASSESSMENT</span><span className="risk-level">{riskData.risk_level}</span></div>
      <div className="risk-score-row"><div><b>{score}</b><span> / 100 risk score</span></div><span>{riskData.risk_level}</span></div>
      <div className="risk-meter" role="meter" aria-label="Risk score" aria-valuemin={0} aria-valuemax={100} aria-valuenow={score}><span style={{ width: `${score}%` }} /></div>
      <p><strong>Action:</strong> {action}</p>
      {riskData.explanation && <p>{riskData.explanation}</p>}
      <p className="header-risk-engine">{riskData.engine ?? 'GEMINI AI'}</p>
    </section>}
  </div>
}

function MetricIcon({ label, admin = false, user = false }: { label: string; admin?: boolean; user?: boolean }) {
  const value = label.toLowerCase()
  const Icon = value.includes('passkey') ? KeyRound
    : value.includes('device') ? Monitor
    : value.includes('session') ? Activity
    : value.includes('alert') ? Bell
    : value.includes('risk') || value.includes('assessment') || value.includes('blocked') || value.includes('locked') ? ShieldAlert
    : value.includes('active') || value.includes('trusted') ? ShieldCheck
    : Users
  const tone = value.includes('total users') ? 'blue'
    : value.includes('high') || value.includes('blocked') || value.includes('locked') ? 'danger'
    : value.includes('suspicious') || value.includes('medium') ? 'warning'
    : value.includes('active') || value.includes('trusted') || value.includes('low') ? 'positive'
    : value.includes('passkey') ? 'violet'
    : value.includes('device') ? 'cyan'
    : value.includes('session') ? 'indigo'
    : 'blue'
  return <span className={`metric-icon ${tone}${admin ? ' admin-metric-icon' : user ? ' user-metric-icon' : ''}`} aria-hidden="true"><Icon size={15} strokeWidth={1.8} /></span>
}

type DashboardChartData = { users: number; passkeys: number; devices: number; sessions: number; unreadAlerts: number; risk: { name: string; value: number }[]; logins: { name: string; success: number; failed: number; blocked: number }[]; deviceStates: { name: string; value: number }[]; alertSeverities: { name: string; value: number }[] }
const chartColors = ['#38bdf8', '#818cf8', '#34d399', '#fbbf24', '#fb7185']
export function AnalyticsCharts({ title, data, demo, loading, error, onRetry }: { title: string; data: DashboardChartData | null; demo: boolean; loading: boolean; error: string; onRetry?: () => void }) {
  if (loading) return <div className="analytics-loading">Loading analytics…</div>
  if (error) return <div className="analytics-error" role="alert">{error}{onRetry && <button onClick={onRetry}>Retry</button>}</div>
  if (!data) return null
  const pie = (heading: string, rows: DashboardChartData['risk']) => <section className="data-card analytics-card"><header>{heading}</header>{rows.length ? <><div className="analytics-plot donut"><ResponsiveContainer width="100%" height="100%"><PieChart><Pie data={rows} dataKey="value" nameKey="name" innerRadius="55%" outerRadius="78%" paddingAngle={3} animationDuration={450}>{rows.map((row,index)=><Cell key={row.name} fill={chartColors[index%chartColors.length]}/>)}</Pie><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Legend/></PieChart></ResponsiveContainer></div></> : <p className="analytics-empty">No data available</p>}</section>
  const totals = [{name:'Passkeys',value:data.passkeys},{name:'Devices',value:data.devices},{name:'Active sessions',value:data.sessions},{name:'Unread alerts',value:data.unreadAlerts}].filter(item=>item.value>0)
  return <div className="analytics-section"><div className="analytics-heading"><h2>{title}</h2>{demo && <span className="analytics-demo">DEMO DATA</span>}</div><div className="analytics-grid"><section className="data-card analytics-card"><header>Security resources · current totals</header>{totals.length ? <div className="analytics-plot"><ResponsiveContainer width="100%" height="100%"><BarChart data={totals}><CartesianGrid stroke="var(--chart-grid)" vertical={false}/><XAxis dataKey="name" tick={{fill:'var(--chart-label)',fontSize:11}}/><YAxis allowDecimals={false} tick={{fill:'var(--chart-label)',fontSize:11}}/><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Bar dataKey="value" name="Current total" radius={[5,5,0,0]} animationDuration={450}>{totals.map((row,index)=><Cell key={row.name} fill={chartColors[index]}/>)}</Bar></BarChart></ResponsiveContainer></div>:<p className="analytics-empty">No data available</p>}</section>{pie('Risk assessment distribution',data.risk)}<section className="data-card analytics-card"><header>Login activity · recorded attempts</header>{data.logins.length ? <div className="analytics-plot"><ResponsiveContainer width="100%" height="100%"><AreaChart data={data.logins}><CartesianGrid stroke="var(--chart-grid)"/><XAxis dataKey="name" tick={{fill:'var(--chart-label)',fontSize:10}}/><YAxis allowDecimals={false} tick={{fill:'var(--chart-label)',fontSize:10}}/><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Legend/><Area dataKey="success" name="Success" stroke="#34d399" fill="#34d399" fillOpacity={.16} animationDuration={450}/><Area dataKey="failed" name="Failed" stroke="#fb7185" fill="#fb7185" fillOpacity={.12}/><Area dataKey="blocked" name="Blocked" stroke="#fbbf24" fill="#fbbf24" fillOpacity={.1}/></AreaChart></ResponsiveContainer></div>:<p className="analytics-empty">No data available</p>}</section>{pie('Device states',data.deviceStates)}{pie('Security alert severity',data.alertSeverities)}</div></div>
}

type RiskChatContext = {
  risk_score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  explanation: string
  engine: 'GEMINI AI'
}

function toRiskChatContext(result: RiskChatContext | (Pick<RiskResult, 'risk_score' | 'risk_level' | 'action'> & Partial<Pick<RiskResult, 'explanation' | 'message' | 'engine'>>)): RiskChatContext {
  return {
    risk_score: result.risk_score,
    risk_level: result.risk_level,
    action: result.action,
    explanation: result.explanation ?? ('message' in result ? result.message : undefined) ?? 'Risk assessment completed.',
    engine: result.engine ?? 'GEMINI AI',
  }
}

function errorMessage(error: unknown): string {
  const messages: Record<string, string> = {
    ACCOUNT_MIGRATION_REQUIRED: 'Cần áp dụng migration tài khoản trước khi dùng chức năng này.',
    GOOGLE_LOGIN_NOT_CONFIGURED: 'Đăng nhập Google chưa được cấu hình trên máy chủ.',
    GOOGLE_AUTHENTICATION_FAILED: 'Không thể xác thực với Google. Hãy thử lại.',
    GOOGLE_EMAIL_NOT_VERIFIED: 'Google chưa xác minh địa chỉ email này.',
    GOOGLE_LINK_SESSION_REQUIRED: 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại rồi liên kết Google.',
    ACCOUNT_LINK_REQUIRED_SIGN_IN_WITH_EXISTING_METHOD: 'Tài khoản đã tồn tại. Hãy đăng nhập bằng phương thức hiện có rồi liên kết Google trong Hồ sơ.',
    GOOGLE_EMAIL_BELONGS_TO_ANOTHER_ACCOUNT: 'Email Google này đang thuộc tài khoản khác.',
    GOOGLE_ACCOUNT_ALREADY_LINKED: 'Tài khoản Google này đã liên kết với người dùng khác.',
    EMAIL_VERIFICATION_REQUIRED: 'Cần xác minh email trước khi tiếp tục.',
    PASSWORD_SETUP_REQUIRED: 'Hãy thiết lập mật khẩu trong mục Hồ sơ trước khi tiếp tục.',
    CSRF_ORIGIN_REJECTED: 'Yêu cầu bị từ chối do nguồn gửi không hợp lệ. Tải lại trang rồi thử lại.',
    GEMINI_TIMEOUT: 'Gemini không phản hồi trong thời gian chờ. Hệ thống chưa thể đánh giá rủi ro; hãy thử lại sau.',
    GEMINI_SERVICE_UNAVAILABLE: 'Gemini đang tạm thời không khả dụng (HTTP 503). Hệ thống chưa thể đánh giá rủi ro; hãy thử lại sau.',
    GEMINI_RATE_LIMITED: 'Gemini đang giới hạn số yêu cầu (HTTP 429). Hãy chờ một lúc rồi thử lại.',
    GEMINI_CONNECTION_ERROR: 'Backend không kết nối được với Gemini. Hãy kiểm tra kết nối mạng/API rồi thử lại.',
    GEMINI_PROVIDER_ERROR: 'Gemini từ chối yêu cầu. Hãy kiểm tra cấu hình model và API key ở backend.',
    GEMINI_INVALID_RESPONSE: 'Gemini trả về dữ liệu không hợp lệ. Hãy thử lại sau.',
    GEMINI_API_KEY_MISSING: 'Gemini chưa được cấu hình API key ở backend.',
    RISK_EVALUATION_UNAVAILABLE: 'AI đánh giá rủi ro hiện không khả dụng. Chưa thể đánh giá lần đăng nhập này; hãy thử lại sau.',
  }
  if (axios.isAxiosError(error)) {
    const detail: unknown = error.response?.data?.detail ?? error.response?.data?.message
    if (typeof detail === 'string') return messages[detail] ?? detail
    if (Array.isArray(detail)) return detail.map((item) => item.msg ?? 'Invalid request').join('; ')
    return error.message
  }
  return error instanceof Error ? error.message : 'Something went wrong.'
}

function AppPage({ children, chatContext, engine }: { children: React.ReactNode; chatContext: RiskChatContext | null; engine: 'GEMINI AI' }) {
  return <>{children}<RiskChatWidget context={chatContext} engine={engine} /></>
}

function RiskChatWidget({ context, engine }: { context: RiskChatContext | null; engine: 'GEMINI AI' }) {
  const [open, setOpen] = useState(false)
  const [input, setInput] = useState('')
  const [messages, setMessages] = useState<{ role: 'user' | 'assistant'; text: string }[]>([])
  const [thinking, setThinking] = useState(false)
  const generation = useRef(0)
  const chatLogRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    if (open && chatLogRef.current) {
      chatLogRef.current.scrollTop = chatLogRef.current.scrollHeight
    }
  }, [messages, thinking, open])

  async function sendMessage(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!input.trim() || thinking) return

    const question = input.trim()
    const requestGeneration = ++generation.current
    setMessages((current) => [...current.slice(-98), { role: 'user', text: question }])
    setInput('')
    setThinking(true)
    try {
      const response = await api.post<{ answer: string }>('/risk/chat', {
        question,
        history: messages.slice(-12).map(({ role, text }) => ({ role, content: text })),
      })
      if (requestGeneration === generation.current) {
        setMessages((current) => [...current.slice(-99), { role: 'assistant', text: response.data.answer }])
      }
    } catch (error) {
      if (requestGeneration === generation.current) {
        setMessages((current) => [...current.slice(-99), { role: 'assistant', text: `Không thể nhận câu trả lời AI: ${errorMessage(error)}` }])
      }
    } finally {
      if (requestGeneration === generation.current) setThinking(false)
    }
  }

  function closeChat() {
    generation.current += 1
    setThinking(false)
    setOpen(false)
  }

  if (!sessionStorage.getItem('session_token')) return null

  return <>
    {!open && <button type="button" className="login-risk-chat-launcher" aria-label="Open risk assistant chat" onClick={() => setOpen(true)}>
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 11.5a7.5 7.5 0 0 1-7.5 7.5H6l-3 2v-6a7.5 7.5 0 1 1 17-3.5Z" /></svg>
    </button>}
    {open && <aside className="login-risk-chat-widget" aria-label="Risk assessment chat">
      <div className="login-risk-chat-heading"><div><strong>Security Copilot</strong><span>{context ? `Hỗ trợ dựa trên đánh giá rủi ro · ${engine}` : `Trợ lý FIDO2 và bảo mật tài khoản · ${engine}`}</span></div><button type="button" aria-label="Close risk assistant" onClick={closeChat}>×</button></div>
      <div ref={chatLogRef} className="login-risk-chat-log" role="log" aria-live="polite">
        {messages.length === 0 && <p className="risk-chat-welcome">{context ? 'Hãy hỏi về điểm số, mức rủi ro hoặc quyết định đăng nhập.' : 'Xin chào! Hãy hỏi về FIDO2, passkey hoặc bảo mật tài khoản.'}</p>}
        {messages.map((chatMessage, index) => <p key={`${index}-${chatMessage.role}`} className={`risk-chat-message ${chatMessage.role}`}><strong>{chatMessage.role === 'user' ? 'Bạn' : 'Trợ lý'}</strong>{chatMessage.text}</p>)}
        {thinking && <p className="risk-chat-message assistant thinking" role="status"><strong>Trợ lý</strong><span>Đang phân tích<span className="thinking-dots">...</span></span></p>}
      </div>
      <form className="risk-chat-form" onSubmit={sendMessage}>
        <input aria-label="Ask the security assistant" value={input} onChange={(event) => setInput(event.target.value)} placeholder="Nhập câu hỏi…" maxLength={1000} disabled={thinking} />
        <button type="submit" disabled={!input.trim() || thinking}>Gửi</button>
      </form>
    </aside>}
  </>
}

function isProtectedPath(path: string): boolean {
  return ['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/security-center', '/alerts', '/profile'].includes(path)
    || (path.startsWith('/admin/') && path !== '/admin/setup')
}

type Theme = 'light' | 'dark'
const ThemeContext = createContext<{ theme: Theme; toggleTheme: () => void }>({ theme: 'light', toggleTheme: () => undefined })
function ThemeProvider({ children }: { children: ReactNode }) {
  const [theme, setTheme] = useState<Theme>(() => document.documentElement.classList.contains('dark') ? 'dark' : 'light')
  const toggleTheme = () => setTheme(current => current === 'light' ? 'dark' : 'light')
  useEffect(() => { document.documentElement.classList.remove('light', 'dark'); document.documentElement.classList.add(theme); localStorage.setItem('fidoguard_theme', theme) }, [theme])
  useEffect(() => {
    if (!window.matchMedia('(pointer: fine)').matches) return
    const root = document.documentElement
    let frame = 0
    const move = (event: PointerEvent) => {
      if (frame) return
      frame = window.requestAnimationFrame(() => {
        root.style.setProperty('--mouse-x', `${event.clientX}px`)
        root.style.setProperty('--mouse-y', `${event.clientY}px`)
        root.classList.add('pointer-glow-active')
        frame = 0
      })
    }
    const leave = () => root.classList.remove('pointer-glow-active')
    window.addEventListener('pointermove', move, { passive: true })
    document.documentElement.addEventListener('pointerleave', leave)
    return () => {
      window.removeEventListener('pointermove', move)
      document.documentElement.removeEventListener('pointerleave', leave)
      if (frame) window.cancelAnimationFrame(frame)
      root.classList.remove('pointer-glow-active')
    }
  }, [])
  return <ThemeContext.Provider value={{ theme, toggleTheme }}>{children}</ThemeContext.Provider>
}
function ThemeSwitcher() {
  const { theme, toggleTheme } = useContext(ThemeContext)
  const { t } = useTranslation()
  const label = theme === 'light' ? t('common.dark') : t('common.light')
  return <button type="button" className="theme-switch" onClick={toggleTheme} aria-label={label} title={label}>{theme === 'light' ? <Moon size={16} /> : <Sun size={16} />}<span>{label}</span></button>
}

function Application() {
  const { t } = useTranslation()
  const [path, setPath] = useState(window.location.pathname)
  const [authChecking, setAuthChecking] = useState(() => isProtectedPath(window.location.pathname))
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
  const [chatContext, setChatContext] = useState<RiskChatContext | null>(null)
  const [loginRiskDetailsOpen, setLoginRiskDetailsOpen] = useState(false)
  const [message, setMessage] = useState('Ready when you are.')
  const [busy, setBusy] = useState(false)
  const [activeSession, setActiveSession] = useState(sessionStorage.getItem('session_id') ?? '')
  const [successPopup, setSuccessPopup] = useState('')
  const [googleAvailable, setGoogleAvailable] = useState(false)
  const [riskEngine, setRiskEngine] = useState<'GEMINI AI'>('GEMINI AI')
  const [geminiConfigured, setGeminiConfigured] = useState(false)
  const [requiresPasswordSetup, setRequiresPasswordSetup] = useState(false)

  function showSuccess(text: string) {
    if (import.meta.env.VITE_SUCCESS_DIALOG_ENABLED !== 'false') setSuccessPopup(text)
  }

  function toggleLoginRiskDetails() {
    setLoginRiskDetailsOpen((open) => !open)
  }

  useEffect(() => {
    api.get('/auth/features').then((response) => {
      setGoogleAvailable(Boolean(response.data.google))
      setRiskEngine('GEMINI AI')
      setGeminiConfigured(Boolean(response.data.gemini_configured))
    }).catch(() => {
      setGoogleAvailable(false)
      setRiskEngine('GEMINI AI')
      setGeminiConfigured(false)
    })
  }, [])

  useEffect(() => {
    const onPopState = () => {
      const nextPath = window.location.pathname
      //setAuthChecking(isProtectedPath(nextPath))
      setPath(nextPath)
    }
    window.addEventListener('popstate', onPopState)
    return () => window.removeEventListener('popstate', onPopState)
  }, [])

  useEffect(() => {
    if (window.location.pathname !== '/auth/callback') return
    api.get('/auth/me').then((response) => {
      if (response.data.session_id) {
        sessionStorage.setItem('session_id', response.data.session_id)
        setActiveSession(response.data.session_id)
      }
      const needsSetup = Boolean(response.data.requires_password_setup)
      setRequiresPasswordSetup(needsSetup)
      const target = needsSetup ? '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard'
      window.history.replaceState({}, '', target)
      setAuthChecking(isProtectedPath(target))
      setPath(target)
      showSuccess(new URLSearchParams(window.location.search).get('linked') ? 'Google đã được liên kết với tài khoản.' : 'Đăng nhập Google thành công.')
    }).catch((error) => { window.history.replaceState({}, '', '/login'); setPath('/login'); setMessage(errorMessage(error)) })
  }, [])

  useEffect(() => {
    if (!isProtectedPath(path)) {
      setAuthChecking(false)
      return
    }

    let alive = true
    setAuthChecking(true)
    api.get('/auth/me').then((response) => {
      if (!alive) return
      if (response.data.session_id) {
        sessionStorage.setItem('session_id', response.data.session_id)
        setActiveSession(response.data.session_id)
      }
      const needsSetup = Boolean(response.data.requires_password_setup)
      setRequiresPasswordSetup(needsSetup)
      if (path.startsWith('/admin/') && response.data.role !== 'admin') {
        window.history.replaceState({}, '', '/dashboard')
        setPath('/dashboard')
        setMessage('Administrator access is required.')
      } else if (needsSetup && path !== '/profile') {
        window.history.replaceState({}, '', '/profile')
        setPath('/profile')
      }
    }).catch((error) => {
      if (!alive) return
      sessionStorage.removeItem('session_token')
      sessionStorage.removeItem('session_id')
      setActiveSession('')
      setRequiresPasswordSetup(false)
      window.history.replaceState({}, '', '/login')
      setPath('/login')
      setMessage(errorMessage(error))
    }).finally(() => {
      if (alive) setAuthChecking(false)
    })

    return () => { alive = false }
  }, [activeSession, path])

  useEffect(() => {
    if (requiresPasswordSetup && path !== '/profile' && path !== '/login') {
      window.history.replaceState({}, '', '/profile')
      setPath('/profile')
    }
  }, [requiresPasswordSetup, path])

  function navigate(nextPath: string) {
    if (requiresPasswordSetup && nextPath !== '/profile' && nextPath !== '/login') nextPath = '/profile'
    window.history.pushState({}, '', nextPath)
    //setAuthChecking(isProtectedPath(nextPath))
    setPath(nextPath)
  }

  function passkeyEnvironmentError(): string | null {
    if (!window.isSecureContext) return 'Passkeys require HTTPS on a trusted domain. localhost is secure only on this device.'
    if (!('PublicKeyCredential' in window)) return 'This browser does not expose WebAuthn. Try an updated browser that supports passkeys.'
    return null
  }

  async function registerPasskey() {
    const environmentError = passkeyEnvironmentError()
    if (environmentError) { setMessage(environmentError); return }
    setBusy(true)
    setMessage('Creating your account...')
    setResult(null)
    setChatContext(null)
    setLoginRiskDetailsOpen(false)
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
      showSuccess('Đăng ký Passkey thành công.')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  async function loginWithPasskey() {
    const environmentError = passkeyEnvironmentError()
    if (environmentError) { setMessage(environmentError); return }
    setBusy(true)
    setMessage('Preparing passkey authentication...')
    setResult(null)
    setChatContext(null)
    setLoginRiskDetailsOpen(false)
    try {
      const options = await api.post('/auth/passkey/login/options', { username })
      setMessage('Waiting for your authenticator...')
      const credential = await startAuthentication({ optionsJSON: options.data })
      setMessage('Verifying FIDO2 response and evaluating risk...')
      const response = await api.post<RiskResult>('/auth/passkey/login/verify', { username, credential })
      sessionStorage.setItem('login_risk_data', JSON.stringify(response.data))
      setResult(response.data)
      setChatContext(toRiskChatContext(response.data))
      setMessage(response.data.message)
      if (response.data.access_token && response.data.session_id) {
        sessionStorage.setItem('session_token', response.data.access_token)
        sessionStorage.setItem('session_id', response.data.session_id)
        setActiveSession(response.data.session_id)
        const needsSetup = Boolean(response.data.requires_password_setup)
        setRequiresPasswordSetup(needsSetup)
        navigate(needsSetup ? '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
        showSuccess('Đăng nhập bằng Passkey thành công.')
      }
      if (response.data.step_up_challenge_id) setStepUpId(response.data.step_up_challenge_id)
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

    async function submitPassword() {
    const registering = mode === 'register'
    setBusy(true)
    setMessage(registering ? 'Creating your account...' : 'Signing in...')
    try {
      const response = registering
        ? await api.post('/auth/password/register', { username, email, display_name: displayName, password, confirm_password: confirmPassword })
        : await api.post('/auth/password/login', { identifier: username, password })
      const data = response.data
      if (registering) {
        setMode('login')
        setPassword('')
        setConfirmPassword('')
        setMessage('Tạo tài khoản thành công. Vui lòng đăng nhập bằng tài khoản vừa tạo.')
        showSuccess('Tạo tài khoản thành công. Vui lòng đăng nhập.')
        return
      }

      // Xử lý kết quả từ AI (nếu có)
      if (data.risk_score !== undefined && data.risk_level) {
        sessionStorage.setItem('login_risk_data', JSON.stringify({
          risk_score: data.risk_score,
          risk_level: data.risk_level,
          action: data.action,
          explanation: data.explanation,
          engine: data.engine ?? 'GEMINI AI'
        }))
      }

      if (data.action === 'BLOCK') {
        setResult(data)
        setMessage(data.message || 'Đăng nhập bị chặn bởi chính sách rủi ro.')
        return
      }
      
      if (data.action === 'STEP_UP') {
        setResult(data)
        if (data.step_up_challenge_id) setStepUpId(data.step_up_challenge_id)
        setMessage(data.message || 'Yêu cầu xác thực bổ sung bằng Passkey.')
        return
      }

      // Trường hợp ALLOW (hoặc không có rủi ro)
      if (data.access_token) sessionStorage.setItem('session_token', data.access_token)
      sessionStorage.setItem('session_id', data.session_id)
      setActiveSession(data.session_id)
      setRequiresPasswordSetup(Boolean(data.requires_password_setup))
      showSuccess('Đăng nhập thành công.')
      const target = data.requires_password_setup ? '/profile' : data.role === 'admin' ? '/admin/dashboard' : '/dashboard'
      navigate(target)
    } catch (error) { setMessage(errorMessage(error)) }
    finally { setBusy(false) }
  }

  async function verifyPasskeyStepUp() {
    if (!result?.step_up_options || !stepUpId) return
    setBusy(true)
    try {
      setMessage('Confirm the additional Passkey verification…')
      const credential = await startAuthentication({ optionsJSON: result.step_up_options })
      const response = await api.post('/auth/step-up/passkey/verify', { step_up_challenge_id: stepUpId, credential })
      const token: string = response.data.access_token
      const sessionId: string = response.data.session_id
      sessionStorage.setItem('session_token', token)
      sessionStorage.setItem('session_id', sessionId)
      setActiveSession(sessionId)
      const needsSetup = Boolean(response.data.requires_password_setup)
      setRequiresPasswordSetup(needsSetup)
      setStepUpId('')
      setMessage('Additional verification complete. Session created.')
      navigate(needsSetup ? '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
      showSuccess('Xác minh bổ sung thành công.')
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
      sessionStorage.removeItem('login_risk_data')
      setActiveSession('')
      setRequiresPasswordSetup(false)
      setChatContext(null)
      setMessage('Session revoked. You are signed out.')
      navigate('/login')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  if (isProtectedPath(path) && authChecking) {
    return <div className="app-shell"><main className="layout"><p role="status">Checking your session...</p></main></div>
  }

  if (path === '/recovery') return <AppPage chatContext={chatContext} engine={riskEngine}><RecoveryPanel onBack={() => navigate('/login')} /></AppPage>
  if (path === '/admin/setup') return <AppPage chatContext={chatContext} engine={riskEngine}><AdminSetupPanel onBack={() => navigate('/login')} /></AppPage>
  if (path.startsWith('/admin/')) return <AppPage chatContext={chatContext} engine={riskEngine}><AdminConsole path={path} onNavigate={navigate} onSignOut={logout} />{successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}</AppPage>
  if (['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/security-center', '/alerts', '/profile', '/notifications'].includes(path)) {
    return <AppPage chatContext={chatContext} engine={riskEngine}><UserConsole path={path} onNavigate={navigate} onSignOut={logout} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={() => setRequiresPasswordSetup(false)} />{successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}</AppPage>
  }

  const riskClass = result?.risk_level.toLowerCase() ?? ''
  return (
    <div className="app-shell">
      <header className="topbar">
        <a className="brand" href="#home" aria-label="FIDO2 Security home"><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a>
        <div className="topbar-right">
          <LanguageSwitcher />
          <ThemeSwitcher />
          <span className="demo-chip"><span className="pulse-dot" /> {riskEngine}</span>
          <button className="quiet-button" onClick={logout} disabled={!activeSession || busy}>{activeSession ? t('common.signOut') : t('common.noSession')}</button>
        </div>
      </header>

      <main className="layout" id="home">
        <section className="hero-column">
          <div className="eyebrow"><span className="eyebrow-line" /> PASSWORDLESS SECURITY</div>
          <h1>{t('pages.hero')}<br /><span>{t('pages.trustedIdentity')}</span></h1>
          <p className="hero-copy">{t('pages.heroCopy')}</p>
          <div className="flow-card" aria-label="Authentication flow">
            <div className="flow-step"><span className="flow-icon">01</span><span><b>Verify your passkey</b><small>Origin, challenge and signature</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">02</span><span><b>Assess login risk</b><small>{riskEngine} engine</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">03</span><span><b>Protect the session</b><small>Allow, verify more, or block</small></span><i>✓</i></div>
          </div>
          <div className="trust-note"><span className="lock-icon">⌑</span><span>Your private key stays on your authenticator.<br /><b>This server stores only its public key.</b></span></div>
        </section>

        <section className="auth-column">
          <div className="auth-card">
            <div className="card-heading"><div><div className="section-kicker">{t('auth.secureAccess')}</div><h2>{mode === 'login' ? t('auth.welcome') : t('auth.create')}</h2><p>{mode === 'login' ? method === 'password' ? t('auth.signInCopy') : t('auth.passkeyCopy') : t('auth.registerCopy')}</p></div><div className="shield-icon">✳</div></div>
            <div className="mode-tabs" role="tablist" aria-label={t('auth.method')}><button className={mode === 'login' ? 'selected' : ''} onClick={() => setMode('login')} role="tab" aria-selected={mode === 'login'}>{t('auth.signIn')}</button><button className={mode === 'register' ? 'selected' : ''} onClick={() => setMode('register')} role="tab" aria-selected={mode === 'register'}>{t('auth.register')}</button></div>
            <div className="mode-tabs" role="tablist" aria-label={t('auth.method')}><button className={method === 'password' ? 'selected' : ''} onClick={() => setMethod('password')} role="tab" aria-selected={method === 'password'}>{t('auth.passwordMethod')}</button><button className={method === 'passkey' ? 'selected' : ''} onClick={() => setMethod('passkey')} role="tab" aria-selected={method === 'passkey'}>{t('auth.passkey')}</button></div>
            <form className="auth-form" onSubmit={(event) => { event.preventDefault(); void (method === 'password' ? submitPassword() : mode === 'login' ? loginWithPasskey() : registerPasskey()) }}>
              <label htmlFor="username">{mode === 'login' ? t('auth.usernameEmail') : t('auth.username')}</label><input id="username" autoComplete="username webauthn" value={username} onChange={(event) => setUsername(event.target.value)} placeholder={mode === 'login' ? t('auth.enterUsername') : 'e.g. minh.nguyen'} required />
              {mode === 'register' && <><label htmlFor="email">{t('auth.email')}</label><input id="email" type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required /></>}
              {mode === 'register' && <><label htmlFor="displayName">{t('auth.displayName')}</label><input id="displayName" autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder={t('auth.displayName')} required /></>}
              {method === 'password' && <><label htmlFor="password">{t('auth.password')}</label><input id="password" type={showPassword ? 'text' : 'password'} autoComplete={mode === 'register' ? 'new-password' : 'current-password'} value={password} onChange={(event) => setPassword(event.target.value)} minLength={mode === 'register' ? 12 : 1} maxLength={128} required /><button type="button" className="recovery-link" aria-pressed={showPassword} onClick={() => setShowPassword((shown) => !shown)}>{showPassword ? t('auth.hidePassword') : t('auth.showPassword')}</button>{mode === 'register' && <><label htmlFor="confirmPassword">{t('auth.confirmPassword')}</label><input id="confirmPassword" type={showPassword ? 'text' : 'password'} autoComplete="new-password" value={confirmPassword} onChange={(event) => setConfirmPassword(event.target.value)} minLength={12} maxLength={128} required /></>}</>}
              
              {method === 'passkey' && mode === 'login' && riskEngine === 'GEMINI AI' && <p className="field-hint">{geminiConfigured ? 'Gemini analyzes risk automatically after Passkey verification.' : 'Gemini is selected, but GEMINI_API_KEY is not configured in the backend.'}</p>}
              
              <button className="primary-button" type="submit" disabled={busy || (method === 'password' ? !username || !password || (mode === 'register' && (!email || !displayName || !confirmPassword)) : mode === 'login' ? !username : !username || !email || !displayName)}><span>{busy ? t('auth.pleaseWait') : method === 'password' ? mode === 'login' ? t('auth.signIn') : t('auth.createPasswordAccount') : mode === 'login' ? t('auth.continuePasskey') : t('auth.createPasskey')}</span><span aria-hidden="true">↗</span></button>
            </form>
            {googleAvailable && <button className="recovery-link" type="button" onClick={() => { window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/start` }}>{t('pages.google')}</button>}
            <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
            {userId && <div className="account-note">Account ID <code>{userId}</code></div>}
            {recoveryCode && <div className="recovery-code-note"><b>{t('pages.saveRecovery')}</b><code>{recoveryCode}</code><small>{t('pages.hashOnly')}</small><button type="button" className="recovery-link" onClick={() => setRecoveryCode('')}>{t('pages.savedHide')}</button></div>}
            {mode === 'login' && <button className="recovery-link" type="button" onClick={() => navigate('/recovery')}>{t('pages.recover')}</button>}
            {mode === 'login' && <button className="recovery-link admin-setup-link" type="button" onClick={() => navigate('/admin/setup')}>{t('pages.adminSetup')}</button>}
            
            {result && <section className={`risk-panel ${riskClass} login-risk-panel`} aria-label="Risk assessment result. Click to view statistics and chat." aria-expanded={loginRiskDetailsOpen} tabIndex={0} onClick={(event) => {
              const target = event.target
              if (target instanceof Element && target.closest('button, input, form, .login-risk-details')) return
              toggleLoginRiskDetails()
            }} onKeyDown={(event) => {
              if ((event.key === 'Enter' || event.key === ' ') && event.target === event.currentTarget) {
                event.preventDefault()
                toggleLoginRiskDetails()
              }
            }}>
              <div className="risk-topline"><span>RISK ASSESSMENT</span><span className="risk-level">{result.risk_level}</span></div>
              <div className="risk-score-row"><strong>{Math.round(result.risk_score * 100)}<small>%</small></strong><div><span>Decision</span><b>{result.action}</b></div></div>
              <div className="risk-meter"><span style={{ width: `${result.risk_score * 100}%` }} /></div><p>{result.engine ?? 'GEMINI AI'} · {result.explanation ?? result.message}</p>
              {result.action === 'STEP_UP' && result.manual_review_pending && <div className="otp-box"><b>Administrator review required</b><p>Sign-in is paused. An administrator can approve this device; then retry Passkey login.</p></div>}
              {result.action === 'STEP_UP' && result.step_up_challenge_id && result.step_up_options && <div className="otp-box"><b>Second Passkey verification required</b><p>Complete another user-verified Passkey assertion to create this session.</p><button className="primary-button compact" onClick={() => void verifyPasskeyStepUp()} disabled={busy}>{busy ? 'Verifying…' : 'Verify with Passkey'}</button></div>}
              {(result.session_id || activeSession) && <div className="session-note"><span className="session-dot" /> Session active · {(result.session_id ?? activeSession).slice(0, 8)}…</div>}
              <span className="risk-click-hint">{loginRiskDetailsOpen ? 'Click to hide details' : 'Click to view statistics and open chat'} ↘</span>
              {loginRiskDetailsOpen && <div className="login-risk-details">
                <div className="assessment-stats">
                  <div><span>Risk score</span><strong>{Math.round(result.risk_score * 100)}%</strong></div>
                  <div><span>Risk level</span><strong>{result.risk_level}</strong></div>
                  <div><span>Decision</span><strong>{result.action}</strong></div>
                  <div><span>Risk engine</span><strong>{result.engine ?? riskEngine}</strong></div>
                  <div><span>Session</span><strong>{result.session_id || activeSession ? 'Active' : 'Not created'}</strong></div>
                  <div><span>Step-up verification</span><strong>{result.step_up_required ? 'Required' : 'Not required'}</strong></div>
                </div>
                <div className="assessment-explanation"><span>Assessment explanation</span><p>{result.explanation ?? result.message}</p></div>
              </div>}
            </section>}
          </div>
          <div className="card-foot"><span>Protected by WebAuthn</span><span>LOCALHOST · FIDO2</span></div>
        </section>
      </main>
      <footer className="footer"><span>FIDO GUARD <i>·</i> PASSKEY SECURITY CONSOLE</span><span>BUILT FOR TRUST, DESIGNED FOR PEOPLE</span></footer>
      <RiskChatWidget context={chatContext} engine={riskEngine} />
      {successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}
    </div>
  )
}

export default function App() { return <ThemeProvider><Application /></ThemeProvider> }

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

function UserConsole({ path, onNavigate, onSignOut, requiresPasswordSetup, onPasswordSetupComplete }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void>; requiresPasswordSetup: boolean; onPasswordSetupComplete: () => void }) {
  const { t } = useTranslation()
  const [data, setData] = useState<Record<string, unknown>[]>([])
  const [summary, setSummary] = useState<Record<string, unknown> | null>(null)
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [history, setHistory] = useState<Record<string, unknown>[]>([])
  const [message, setMessage] = useState('Loading your security data...')
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [securityOverview, setSecurityOverview] = useState<Record<string, any> | null>(null)
  const [lockdownTarget, setLockdownTarget] = useState<{ id?: string; name?: string } | null>(null)

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage('Loading your security data...')
      try {
        const profileResponse = await api.get(path === '/profile' ? '/profile' : '/auth/me')
        if (alive) setProfile(profileResponse.data)
        if (path === '/notifications') {
          if (alive) setMessage(t('notifications.subtitle'))
        } else if (path === '/dashboard') {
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
        } else if (path === '/security-center') {
          const response = await api.get('/security/overview')
          const devices = await Promise.all(response.data.devices.map(async (device: Record<string, any>) => {
            const historyResponse = await api.get(`/security/devices/${String(device.id)}/trust-history`)
            return { ...device, trustHistory: historyResponse.data.items }
          }))
          if (alive) { setSecurityOverview({ ...response.data, devices }); setMessage('Live device trust and security signals from your account.') }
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

  const title: Record<string, string> = { '/dashboard': t('pages.accountDetails'), '/profile': t('pages.profile'), '/passkeys': t('nav.passkeys'), '/devices': t('nav.devices'), '/sessions': t('nav.sessions'), '/security': `${t('pages.loginHistory')} & ${t('pages.alerts')}`, '/security-center': t('nav.securityCenter'), '/alerts': `${t('pages.loginHistory')} & ${t('pages.alerts')}`, '/notifications': t('notifications.title') }
  const navItems = [['/dashboard', t('nav.dashboard')], ['/security-center', t('nav.securityCenter')], ['/notifications', t('notifications.title')], ['/profile', t('nav.profile')], ['/passkeys', t('nav.passkeys')], ['/devices', t('nav.devices')], ['/sessions', t('nav.sessions')], ['/security', t('nav.security')]] as const

  return <div className="app-shell console-shell">
    <header className="topbar"><a className="brand" href="/dashboard" onClick={(event) => { event.preventDefault(); onNavigate('/dashboard') }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><div className="topbar-right"><HeaderRiskBadge riskData={readLoginRiskData()} /><NotificationBell admin={false} onNavigate={onNavigate} /><LanguageSwitcher /><ThemeSwitcher /><span className="demo-chip"><span className="pulse-dot" /> GEMINI AI</span><button className="quiet-button" onClick={() => void onSignOut()}>{t('common.signOut')}</button></div></header>
    <div className="console-layout"><aside className="console-nav"><div className="section-kicker">{t('pages.account')}</div>{navItems.map(([href, label]) => <button key={href} disabled={requiresPasswordSetup && href !== '/profile'} className={path === href || (href === '/security' && path === '/alerts') ? 'active' : ''} onClick={() => onNavigate(href)}>{label}</button>)}</aside>
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">{t('pages.console')}</div><h1>{title[path] ?? t('pages.accountDetails')}</h1><p>{profile ? `${t('pages.signedIn')} ${String(profile.display_name)} · ${String(profile.role)}` : t('pages.protections')}</p></div>{path === '/security-center' && <button className="danger-button" onClick={() => setLockdownTarget({ name: 'Entire account' })}>Emergency lockdown</button>}{path === '/passkeys' && <button className="primary-button compact" onClick={() => void addPasskey()} disabled={busy}>{t('pages.addPasskey')}</button>}{path === '/sessions' && <button className="danger-button" onClick={() => void doAction(() => api.post('/sessions/logout-all'), t('pages.logoutAll'))} disabled={busy}>{t('pages.logoutAll')}</button>}</div>
        {path === '/notifications' && <NotificationCenterPage admin={false} />}
        {requiresPasswordSetup && <div className="password-required-banner" role="alert"><strong>Tài khoản của bạn chưa có mật khẩu!</strong><span>Hãy thiết lập mật khẩu để tiếp tục sử dụng các tính năng.</span><button onClick={() => onNavigate('/profile')}>Thiết lập ngay</button></div>}
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        {path === '/dashboard' && summary && <><div className="metric-grid">{[['Passkeys', summary.passkeys], ['Devices', summary.devices], ['Active sessions', summary.active_sessions], ['Unread alerts', summary.unread_alerts]].map(([label, value]) => <div className="metric-card" key={String(label)}><span className="metric-label"><MetricIcon label={String(label)} user />{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}</div><section className="data-card"><div className="data-card-heading">Account details</div><div className="profile-row"><span>Username</span><b>{String(profile?.username ?? '')}</b></div><div className="profile-row"><span>Email</span><b>{String(profile?.email ?? '')}</b></div><div className="profile-row"><span>Account status</span><b>{String(profile?.status ?? '')}</b></div><div className="profile-row"><span>Last successful login</span><b>{String(summary.last_successful_login ?? 'No successful login recorded')}</b></div></section></>}
        {path === '/profile' && profile && <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />}
        {path === '/passkeys' && <DataTable rows={data} columns={['nickname', 'device', 'attachment', 'device_type', 'status', 'created_at', 'last_used_at']} renderActions={(row) => <><button className="table-action" onClick={() => { const nickname = window.prompt('New passkey name', String(row.nickname ?? 'Passkey')); if (nickname) void doAction(() => api.patch(`/auth/passkeys/${String(row.id)}`, { nickname }), 'Passkey name updated.') }}>Rename</button><button className="table-action danger-text" disabled={row.status !== 'active'} onClick={() => void doAction(() => api.delete(`/auth/passkeys/${String(row.id)}`), 'Passkey revoked.')}>Revoke</button></>} />}
        {path === '/security-center' && securityOverview && <><div className="metric-grid"><div className="metric-card"><span>Recognized devices</span><strong>{securityOverview.devices.length}</strong></div><div className="metric-card"><span>Active sessions</span><strong>{securityOverview.active_sessions}</strong></div><div className="metric-card"><span>Suspicious devices</span><strong>{securityOverview.devices.filter((device: Record<string, any>) => device.lifecycle.suspicious).length}</strong></div><div className="metric-card"><span>Inactive devices</span><strong>{securityOverview.devices.filter((device: Record<string, any>) => device.lifecycle.inactive).length}</strong></div></div><div className="security-device-grid">{securityOverview.devices.map((device: Record<string, any>) => <section className="data-card" key={String(device.id)}><div className="data-card-heading">{device.name || 'Recognized device'} <span className={`risk-level ${device.lifecycle.state}`}>{device.lifecycle.state}</span> <span className={`risk-level ${device.trust.level}`}>{device.trust.level} trust</span></div>{device.lifecycle.recommendation && <p className="lifecycle-recommendation">{device.lifecycle.recommendation}</p>}<div className="profile-row"><span>OS / browser</span><b>{device.os || 'Unknown'} · {device.browser || 'Unknown'}</b></div><div className="profile-row"><span>Identity basis</span><b>{device.identity_method}</b></div><div className="profile-row"><span>Last seen</span><b>{device.last_seen_at ? new Date(device.last_seen_at).toLocaleString() : '—'}</b></div><div className="profile-row"><span>Device trust score</span><b>{device.trust.score} / 100 · {Math.round(device.trust.confidence * 100)}% confidence</b></div><div className="trust-meter"><span style={{ width: `${device.trust.score}%` }} /></div><div className="data-card-heading">Score history</div>{device.trustHistory.length ? <svg className="trust-chart" role="img" aria-label="Device trust score history" viewBox="0 0 300 70" preserveAspectRatio="none"><polyline points={device.trustHistory.map((item: Record<string, any>, index: number) => `${device.trustHistory.length < 2 ? 150 : 8 + index * 284 / (device.trustHistory.length - 1)},${64 - item.score * .58}`).join(' ')} /></svg> : <p className="empty-state">No saved score snapshots yet. A snapshot is recorded after verified Passkey logins.</p>}<ul className="trust-factors">{Object.entries(device.trust.factors).map(([key, value]: [string, any]) => <li key={key}><span>{key.replaceAll('_', ' ')}</span><span>{value.explanation}</span></li>)}</ul><div className="security-action-row"><button className="table-action" onClick={() => { const name = window.prompt('Device name', device.name || 'My device'); if (name?.trim()) void doAction(() => api.patch(`/security/devices/${String(device.id)}`, { device_name: name.trim() }), 'Device renamed.') }}>Rename device</button><button className="table-action danger-text" onClick={() => setLockdownTarget({ id: device.id, name: device.name || 'Selected device' })}>Emergency lockdown</button></div></section>)}</div>{lockdownTarget && <LockdownModal device={lockdownTarget} onClose={() => setLockdownTarget(null)} onComplete={(reauth) => { setLockdownTarget(null); if (reauth) { sessionStorage.removeItem('session_token'); sessionStorage.removeItem('session_id'); window.location.href = '/login' } else setReload(value => value + 1) }} />}</>}
        {path === '/sessions' && <DataTable rows={data} columns={['ip_address', 'user_agent', 'risk_level', 'step_up_completed', 'created_at', 'last_active_at', 'expires_at', 'active', 'current']} renderActions={(row) => <button className="table-action danger-text" disabled={!row.active} onClick={() => void doAction(() => api.delete(`/sessions/${String(row.id)}`), 'Session revoked.')}>Revoke</button>} />}
        {(path === '/security' || path === '/alerts') && <><section className="data-card"><div className="data-card-heading">Login history</div><DataTable rows={history} columns={['created_at', 'ip_address', 'city', 'method', 'status', 'risk_level', 'decision', 'is_simulated']} userLoginHistory /></section><section className="data-card"><div className="data-card-heading">Security alerts</div><DataTable rows={data} columns={['type', 'severity', 'message', 'created_at', 'is_read']} renderActions={(row) => row.is_read ? null : <button className="table-action" onClick={() => void doAction(() => api.patch(`/security/alerts/${String(row.id)}/read`), 'Alert marked as read.')}>Mark read</button>} /></section></>}
      </main></div>
    <footer className="footer"><span>ACCOUNT SECURITY · PUBLIC KEYS ONLY</span><span>SESSION STATUS IS VERIFIED BY THE API</span></footer>
  </div>
}

function DeviceTrustPolicyForm({ policy, busy, onSave }: { policy: Record<string, any>; busy: boolean; onSave: (changes: Record<string, unknown>) => void }) {
  const [form, setForm] = useState(() => ({ name: String(policy.name ?? ''), min_device_trust_score: String(policy.min_device_trust_score ?? 40), low_trust_action: String(policy.low_trust_action ?? 'step_up'), high_login_risk_threshold: String(policy.high_login_risk_threshold ?? 0.7), high_risk_action: String(policy.high_risk_action ?? 'block'), inactive_after_days: String(policy.inactive_after_days ?? 30), suspicious_drop_points: String(policy.suspicious_drop_points ?? 20), is_active: Boolean(policy.is_active) }))
  useEffect(() => setForm({ name: String(policy.name ?? ''), min_device_trust_score: String(policy.min_device_trust_score ?? 40), low_trust_action: String(policy.low_trust_action ?? 'step_up'), high_login_risk_threshold: String(policy.high_login_risk_threshold ?? 0.7), high_risk_action: String(policy.high_risk_action ?? 'block'), inactive_after_days: String(policy.inactive_after_days ?? 30), suspicious_drop_points: String(policy.suspicious_drop_points ?? 20), is_active: Boolean(policy.is_active) }), [policy])
  const change = (key: string, value: string | boolean) => setForm(current => ({ ...current, [key]: value }))
  return <section className="data-card policy-editor"><div className="data-card-heading">Adaptive response rules · {form.is_active ? 'Active' : 'Inactive'}</div><p>Gemini provides the login risk score; these server enforced policy rules choose the security response.</p><form className="policy-form" onSubmit={(event) => { event.preventDefault(); onSave({ name: form.name, min_device_trust_score: Number(form.min_device_trust_score), low_trust_action: form.low_trust_action, high_login_risk_threshold: Number(form.high_login_risk_threshold), high_risk_action: form.high_risk_action, inactive_after_days: Number(form.inactive_after_days), suspicious_drop_points: Number(form.suspicious_drop_points), is_active: form.is_active }) }}><label>Policy name<input value={form.name} minLength={3} maxLength={100} onChange={event => change('name', event.target.value)} required /></label><label>Minimum device trust score<input type="number" min="0" max="100" value={form.min_device_trust_score} onChange={event => change('min_device_trust_score', event.target.value)} /></label><label>Action below trust threshold<select value={form.low_trust_action} onChange={event => change('low_trust_action', event.target.value)}><option value="step_up">Require a second Passkey assertion</option><option value="revoke_sessions">Revoke device sessions and block</option></select></label><label>High login risk threshold (0–1)<input type="number" min="0" max="1" step="0.01" value={form.high_login_risk_threshold} onChange={event => change('high_login_risk_threshold', event.target.value)} /></label><label>High risk action<select value={form.high_risk_action} onChange={event => change('high_risk_action', event.target.value)}><option value="block">Block login</option><option value="step_up">Require a second Passkey assertion</option><option value="revoke_sessions">Revoke device sessions and block</option></select></label><label>Inactive after (days)<input type="number" min="1" max="3650" value={form.inactive_after_days} onChange={event => change('inactive_after_days', event.target.value)} /></label><label>Suspicious trust drop (points)<input type="number" min="1" max="100" value={form.suspicious_drop_points} onChange={event => change('suspicious_drop_points', event.target.value)} /></label><label className="policy-active"><input type="checkbox" checked={form.is_active} onChange={event => change('is_active', event.target.checked)} /> Active policy</label><button className="primary-button compact" type="submit" disabled={busy}>{busy ? 'Saving…' : 'Save policy'}</button></form></section>
}

function LockdownModal({ device, onClose, onComplete }: { device: { id?: string; name?: string }; onClose: () => void; onComplete: (reauthenticationRequired: boolean) => void }) {
  const [scope, setScope] = useState<'device' | 'account'>(device.id ? 'device' : 'account')
  const [reason, setReason] = useState('')
  const [confirmation, setConfirmation] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  async function submit(event: React.FormEvent) {
    event.preventDefault()
    setBusy(true); setError('')
    try {
      const response = await api.post('/security/lockdown', { scope, ...(scope === 'device' && device.id ? { device_id: device.id } : {}), reason })
      if (response.data.reauthentication_required) {
        sessionStorage.removeItem('session_token'); sessionStorage.removeItem('session_id')
      }
      onComplete(Boolean(response.data.reauthentication_required))
    } catch (failure) { setError(errorMessage(failure)) } finally { setBusy(false) }
  }
  return <div className="success-overlay lockdown-overlay"><section className="success-dialog lockdown-dialog" role="dialog" aria-modal="true" aria-labelledby="lockdown-title"><button className="lockdown-close" type="button" aria-label="Close" onClick={onClose}>×</button><div className="section-kicker">EMERGENCY SECURITY CONTROL</div><h2 id="lockdown-title">Confirm emergency lockdown</h2><p>This immediately revokes active sessions and active Passkeys in the selected scope. Account-wide lockdown also signs you out; you will need an unused recovery code to register a new Passkey.</p><form onSubmit={(event) => void submit(event)}><label><span>Scope</span><select value={scope} onChange={(event) => setScope(event.target.value as 'device' | 'account')}><option value="device" disabled={!device.id}>{device.id ? `This device · ${device.name ?? device.id}` : 'This device unavailable'}</option><option value="account">Entire account</option></select></label><label><span>Reason for the audit record</span><textarea value={reason} onChange={(event) => setReason(event.target.value)} minLength={5} maxLength={300} required placeholder="Describe why you are locking down access" /></label><label><span>Type LOCK DOWN to confirm</span><input value={confirmation} onChange={(event) => setConfirmation(event.target.value)} autoComplete="off" required /></label>{error && <div className="status-line" role="alert">{error}</div>}<div className="lockdown-actions"><button type="button" className="quiet-button" onClick={onClose} disabled={busy}>Cancel</button><button type="submit" className="danger-button" disabled={busy || confirmation !== 'LOCK DOWN' || reason.trim().length < 5}>{busy ? 'Revoking access…' : 'Revoke sessions and Passkeys'}</button></div></form></section></div>
}

function SuccessDialog({ message, onClose }: { message: string; onClose: () => void }) {
  return <div className="success-overlay"><section className="success-dialog" role="dialog" aria-modal="true" aria-labelledby="success-title"><h2 id="success-title">Thành công</h2><p>{message}</p><button className="primary-button compact" autoFocus onClick={onClose}>Tiếp tục</button></section></div>
}

function ProfileEditor({ profile, requiresPasswordSetup, onPasswordSetupComplete }: { profile: Record<string, unknown>; requiresPasswordSetup: boolean; onPasswordSetupComplete: () => void }) {
  const [googleAvailable, setGoogleAvailable] = useState(false)
  const [securityOpen, setSecurityOpen] = useState(requiresPasswordSetup)
  const [form, setForm] = useState<Record<string, string>>(() => Object.fromEntries(['display_name','contact_email','birth_date','gender','country','city','bio','phone'].map((key) => [key, String(profile[key] ?? '')])))
  const [preview, setPreview] = useState('')
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const [currentPassword, setCurrentPassword] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [newPasswordConfirm, setNewPasswordConfirm] = useState('')
  useEffect(() => { api.get('/auth/features').then((response) => setGoogleAvailable(Boolean(response.data.google))).catch(() => setGoogleAvailable(false)) }, [])
  useEffect(() => { if (requiresPasswordSetup) setSecurityOpen(true) }, [requiresPasswordSetup])
  async function save(event: React.FormEvent) {
    event.preventDefault(); setBusy(true)
    try { await api.patch('/profile', { ...form, birth_date: form.birth_date || null, contact_email: form.contact_email || null, gender: form.gender || null, country: form.country || null, city: form.city || null, bio: form.bio || null, phone: form.phone || null }); setMessage('Đã lưu hồ sơ.') }
    catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  async function upload(file?: File) {
    if (!file) return
    const objectUrl = URL.createObjectURL(file); setPreview(objectUrl); setBusy(true)
    try { const body = new FormData(); body.append('file', file); await api.post('/profile/avatar', body); setMessage('Đã tải ảnh đại diện.') }
    catch (error) { URL.revokeObjectURL(objectUrl); setPreview(''); setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  async function changePassword(event: React.FormEvent) {
    event.preventDefault(); setBusy(true)
    try {
      const response = await api.post('/auth/password/change', { current_password: currentPassword || undefined, new_password: newPassword, confirm_password: newPasswordConfirm })
      setCurrentPassword(''); setNewPassword(''); setNewPasswordConfirm(''); setMessage('Đã thiết lập mật khẩu.')
      if (!response.data.requires_password_setup) onPasswordSetupComplete()
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <section className="data-card profile-card">
    <div className="data-card-heading">Hồ sơ cá nhân</div>
    <div role="status" className="status-line">{message || 'Cập nhật thông tin cá nhân và phương thức bảo mật.'}</div>
    <form className="profile-form" onSubmit={(event) => void save(event)}>
      <div className="profile-avatar-row">
        {(preview || profile.avatar_url) ? <img className="avatar-preview" src={preview || `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}${String(profile.avatar_url)}`} alt="Ảnh đại diện" /> : <div className="avatar-preview" aria-label="Chưa có ảnh đại diện" />}
        <label>Ảnh đại diện<input type="file" accept="image/jpeg,image/png,image/webp" onChange={(event) => void upload(event.target.files?.[0])} /></label>
      </div>
      <fieldset className="profile-group"><legend>Thông tin cá nhân</legend>
        <label>Tên hiển thị<input value={form.display_name} maxLength={100} onChange={(event) => setForm({ ...form, display_name: event.target.value })} required /></label>
        <label>Ngày sinh<input type="date" value={form.birth_date} onChange={(event) => setForm({ ...form, birth_date: event.target.value })} /></label>
        <label>Giới tính<select value={form.gender} onChange={(event) => setForm({ ...form, gender: event.target.value })}><option value="">Chưa chọn</option><option value="female">Nữ</option><option value="male">Nam</option><option value="non_binary">Phi nhị nguyên</option><option value="prefer_not_to_say">Không muốn nêu</option></select></label>
        <label className="profile-wide">Giới thiệu<textarea value={form.bio} maxLength={500} onChange={(event) => setForm({ ...form, bio: event.target.value })} /></label>
        <span>Tuổi: {String(profile.age ?? 'chưa cung cấp')}</span>
      </fieldset>
      <fieldset className="profile-group"><legend>Thông tin liên hệ</legend>
        <label>Email đăng nhập<input value={String(profile.email ?? '')} disabled /></label>
        <label>Email liên hệ<input type="email" value={form.contact_email} onChange={(event) => setForm({ ...form, contact_email: event.target.value })} /></label>
        <label>Số điện thoại<input type="tel" value={form.phone} maxLength={32} onChange={(event) => setForm({ ...form, phone: event.target.value })} /></label>
        <label>Quốc gia<input value={form.country} maxLength={100} onChange={(event) => setForm({ ...form, country: event.target.value })} /></label>
        <label>Thành phố<input value={form.city} maxLength={100} onChange={(event) => setForm({ ...form, city: event.target.value })} /></label>
      </fieldset>
      <button className="primary-button compact profile-save" disabled={busy}>Lưu hồ sơ</button>
    </form>
    <details id="security" className="security-accordion" open={securityOpen} onToggle={(event) => { const open = (event.currentTarget as HTMLDetailsElement).open; if (requiresPasswordSetup && !open) setSecurityOpen(true); else setSecurityOpen(open) }}>
      <summary>{requiresPasswordSetup ? 'Thiết lập mật khẩu bắt buộc' : 'Bảo mật · Đổi hoặc thiết lập mật khẩu'}</summary>
      {requiresPasswordSetup && <p className="security-required-copy">Bạn cần tạo mật khẩu trước khi sử dụng các tính năng khác.</p>}
      <form className="profile-form password-form" onSubmit={(event) => void changePassword(event)}>
        {!requiresPasswordSetup && <label>Mật khẩu hiện tại<input type="password" autoComplete="current-password" value={currentPassword} onChange={(event) => setCurrentPassword(event.target.value)} /></label>}
        <label>Mật khẩu mới<input type="password" autoComplete="new-password" minLength={12} maxLength={128} value={newPassword} onChange={(event) => setNewPassword(event.target.value)} required /></label>
        <label>Xác nhận mật khẩu mới<input type="password" autoComplete="new-password" minLength={12} maxLength={128} value={newPasswordConfirm} onChange={(event) => setNewPasswordConfirm(event.target.value)} required /></label>
        <button className="primary-button compact profile-save" disabled={busy}>{requiresPasswordSetup ? 'Thiết lập mật khẩu' : 'Cập nhật mật khẩu'}</button>
      </form>
    </details>
    {googleAvailable && <button className="recovery-link" disabled={Boolean(profile.google_linked)} onClick={() => { window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/link/start` }}>{profile.google_linked ? 'Google account linked' : 'Link Google account'}</button>}
  </section>
}

function DataTable({ rows, columns, renderActions, compact = false, variant = 'default', userLoginHistory = false }: { rows: Record<string, unknown>[]; columns: string[]; renderActions?: (row: Record<string, unknown>) => React.ReactNode; compact?: boolean; variant?: 'default' | 'users'; userLoginHistory?: boolean }) {
  const { t } = useTranslation()
  if (!rows.length) return <div className="empty-state">{t('pages.noData')}</div>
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
    if (column === 'status' && variant === 'users') return `table-badge status-badge ${['active'].includes(normalized) ? 'positive' : ['disabled', 'locked'].includes(normalized) ? 'negative' : normalized === 'pending' ? 'warning' : 'neutral'}`
    if (['status', 'decision', 'active', 'is_read', 'is_trusted', 'step_up_completed'].includes(column)) return `table-badge ${['success','active','allow','true','verified','read'].includes(normalized) ? 'positive' : ['failed','blocked','deny','false','locked','critical'].includes(normalized) ? 'negative' : ['pending','step_up','step_up_required','warning'].includes(normalized) ? 'warning' : 'neutral'}`
    return ''
  }
  const formatCell = (column: string, value: unknown) => {
    if (value == null || value === '') return '—'
    if (compact && ['created_at','last_seen_at','last_active_at'].includes(column) && typeof value === 'string') { const date = new Date(value); if (!Number.isNaN(date.getTime())) return <time dateTime={date.toISOString()}>{new Intl.DateTimeFormat(undefined,{month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'}).format(date)}</time> }
    const rendered = displayValue(value)
    const normalizedUserLoginStatus = userLoginHistory && column === 'status' ? String(value).toLowerCase().replaceAll('-', '_').replaceAll(' ', '_') : ''
    const userLoginStatusBadge = normalizedUserLoginStatus === 'success' || normalizedUserLoginStatus === 'failed'
    const badge = compact || (variant === 'users' && column === 'status') || userLoginStatusBadge ? statusClass(column, value) : ''
    return badge ? <span className={badge}>{rendered}</span> : rendered
  }
  return <div className={`table-scroll${compact ? ' table-scroll-compact' : ''}${variant === 'users' ? ' users-table' : ''}`}>{compact && <div className="table-compact-meta"><span>Recent records</span><span>{rows.length} shown</span></div>}<table><thead><tr>{columns.map((column) => <th key={column}>{i18n.exists(`pages.column_${column}`) ? t(`pages.column_${column}`) : column.replaceAll('_', ' ')}</th>)}{renderActions && <th>{t('pages.tableActions')}</th>}</tr></thead><tbody>{rows.map((row, index) => <tr key={String(row.id ?? index)}>{columns.map((column) => <td key={column} className={`${compact && ['created_at','last_seen_at','last_active_at'].includes(column) ? 'table-date-cell ' : ''}${variant === 'users' && column === 'username' ? 'users-table-username' : ''}${variant === 'users' && column === 'email' ? 'users-table-email' : ''}`}>{formatCell(column,row[column])}</td>)}{renderActions && <td className="actions-cell">{renderActions(row)}</td>}</tr>)}</tbody></table></div>
}

function AdminConsole({ path, onNavigate, onSignOut }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void> }) {
  const { t } = useTranslation()
  const [rows, setRows] = useState<Record<string, unknown>[]>([])
  const [dashboard, setDashboard] = useState<Record<string, unknown> | null>(null)
  const [message, setMessage] = useState('Loading administrator data...')
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [search, setSearch] = useState('')
  
  const [selectedRiskLevel, setSelectedRiskLevel] = useState<'low' | 'medium' | 'high' | null>(null)
  const [riskAssessments, setRiskAssessments] = useState<Record<string, unknown>[]>([])
  const [riskDetailsLoading, setRiskDetailsLoading] = useState(false)
  const [riskDetailsError, setRiskDetailsError] = useState('')
  const [riskChatInput, setRiskChatInput] = useState('')
  const [riskChatMessages, setRiskChatMessages] = useState<{ role: 'user' | 'assistant'; text: string }[]>([])
  const [policyHistory, setPolicyHistory] = useState<Record<string, unknown>[]>([])
  
  const names: Record<string, string> = { 
    '/admin/dashboard': t('pages.monitoring'), 
    '/admin/users': t('pages.userManagement'), 
    '/admin/risk-policies': t('pages.riskPolicies'),
    '/admin/security-policies': 'Device Trust Policies',
    '/admin/audit-logs': t('pages.auditLogs'), 
    '/admin/feedback': t('pages.riskFeedback'), 
    '/admin/ai-models': t('pages.modelMetadata') 
  }

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage('Loading administrator data...')
      try {
        const profile = await api.get('/auth/me')
        if (profile.data.role !== 'admin') throw new Error('Administrator access is required')
        if (path === '/admin/notifications') {
          if (alive) setMessage(t('notifications.subtitle'))
        } else if (path === '/admin/dashboard') {
          const [response, securityResponse] = await Promise.all([api.get('/admin/dashboard'), api.get('/admin/security-dashboard')])
          if (alive) { setDashboard({ ...response.data, device_security: securityResponse.data.devices }); setMessage('Live figures from the PostgreSQL database.') }
        } else if (path === '/admin/users') {
          const response = await api.get('/admin/users', { params: { search: search || undefined } })
          if (alive) { setRows(response.data); setMessage(`${response.data.length} user(s) shown.`) }
        } else if (path === '/admin/security-policies') {
          const [policyResponse, historyResponse] = await Promise.all([api.get('/admin/device-trust-policies'), api.get('/admin/device-trust-policies/history')])
          if (alive) { setRows(policyResponse.data); setPolicyHistory(historyResponse.data.items); setMessage('Active adaptive policy and immutable change history.') }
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

  async function showRiskAssessments(level: 'low' | 'medium' | 'high') {
    setSelectedRiskLevel(level)
    setRiskDetailsLoading(true)
    setRiskDetailsError('')
    setRiskChatInput('')
    setRiskChatMessages([])
    try {
      const response = await api.get<Record<string, unknown>[]>('/admin/risk-assessments')
      setRiskAssessments(response.data)
    } catch (error) {
      setRiskDetailsError(errorMessage(error))
    } finally {
      setRiskDetailsLoading(false)
    }
  }

  async function sendRiskChatMessage(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!selectedRiskLevel || !riskChatInput.trim()) return

    const question = riskChatInput.trim()
    const history = riskChatMessages.slice(-12)
    const contextQuestion = `For the selected ${selectedRiskLevel.toUpperCase()} risk group in the admin security dashboard, answer using your backend verified admin telemetry. ${question}`
    setRiskChatMessages((messages) => [...messages, { role: 'user', text: question }])
    setRiskChatInput('')
    setRiskDetailsLoading(true)
    try {
      const response = await api.post<{ answer: string }>('/risk/chat', { question: contextQuestion, history: history.map((message) => ({ role: message.role, content: message.text })) })
      setRiskChatMessages((messages) => [...messages, { role: 'assistant', text: response.data.answer }])
    } catch (error) {
      setRiskChatMessages((messages) => [...messages, { role: 'assistant', text: `Copilot unavailable: ${errorMessage(error)}` }])
    } finally { setRiskDetailsLoading(false) }
  }

  async function createModel() {
    const name = window.prompt('Model name', 'Risk model')
    if (!name) return
    const version = window.prompt('Version', '1.0')
    if (!version) return
    void action(() => api.post('/admin/ai-models', { name, version, algorithm: 'external-service', artifact_path: 'metadata-only', feature_schema: {}, status: 'training' }), 'Model metadata saved.')
  }

  const nav = [['/admin/dashboard', t('nav.dashboard')], ['/admin/notifications', t('notifications.title')], ['/admin/users', t('nav.users')], ['/admin/risk-policies', t('nav.policies')], ['/admin/security-policies', t('nav.deviceTrustPolicies')], ['/admin/audit-logs', t('nav.audit')], ['/admin/feedback', t('nav.feedback')], ['/admin/ai-models', t('nav.models')]] as const
  names['/admin/notifications'] = t('notifications.title')
  const riskCounts = dashboard?.risk_distribution as Record<string, unknown> | undefined
  const userCounts = dashboard?.users as Record<string, unknown> | undefined
  const recent = dashboard?.recent_logins as Record<string, unknown>[] | undefined
  const alerts = dashboard?.recent_alerts as Record<string, unknown>[] | undefined
  const deviceSecurity = dashboard?.device_security as Record<string, number> | undefined

  return <div className="app-shell console-shell"><header className="topbar"><a className="brand" href="/admin/dashboard" onClick={(event) => { event.preventDefault(); onNavigate('/admin/dashboard') }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><div className="topbar-right"><HeaderRiskBadge riskData={readLoginRiskData()} /><NotificationBell admin onNavigate={onNavigate} /><LanguageSwitcher /><ThemeSwitcher /><span className="demo-chip"><span className="pulse-dot" /> ADMIN · GEMINI AI</span><button className="quiet-button" onClick={() => void onSignOut()}>{t('common.signOut')}</button></div></header>
    <div className="console-layout"><aside className="console-nav"><div className="section-kicker">{t('nav.admin')}</div>{nav.map(([href, label]) => <button key={href} title={label} aria-label={label} className={path === href ? 'active' : ''} onClick={() => onNavigate(href)}>{label}</button>)}</aside>
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">{t('pages.adminRole')}</div><h1>{names[path] ?? t('nav.admin')}</h1><p>{t('pages.adminCopy')}</p></div>{path === '/admin/ai-models' && <button className="primary-button compact" onClick={() => void createModel()} disabled={busy}>{t('pages.addModel')}</button>}</div>
        {path === '/admin/notifications' && <NotificationCenterPage admin />}
        {path === '/admin/users' && <input className="admin-search" aria-label="Search users" placeholder="Search username, email or display name" value={search} onChange={(event) => setSearch(event.target.value)} />}
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        
        {path === '/admin/dashboard' && dashboard && <><div className="metric-grid">{[['Total users', userCounts?.total], ['Active users', userCounts?.active], ['Locked users', userCounts?.locked], ['Passkeys', dashboard.passkeys], ['Active sessions', dashboard.active_sessions], ['Blocked logins', dashboard.blocked_logins], ['Step-up events', dashboard.step_up_events]].map(([label, value]) => <div className="metric-card" key={String(label)}><span className="metric-label"><MetricIcon label={String(label)} admin />{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}{(['low', 'medium', 'high'] as const).map((level) => <button type="button" className={`metric-card risk-metric-card ${level} ${selectedRiskLevel === level ? 'selected' : ''}`} key={level} onClick={() => void showRiskAssessments(level)} aria-expanded={selectedRiskLevel === level} aria-controls="admin-risk-details"><span className="metric-label"><MetricIcon label={`${level} risk`} admin />{level.toUpperCase()} assessments <small>· click for details</small></span><strong>{String(riskCounts?.[level] ?? 0)}</strong></button>)}</div><div className="metric-grid admin-device-metrics">{[["Total devices", deviceSecurity?.total_devices], ["Trusted devices", deviceSecurity?.trusted_devices], ["Suspicious devices", deviceSecurity?.suspicious_devices], ["Inactive devices", deviceSecurity?.inactive_devices]].map(([label, value]) => <div className="metric-card" key={String(label)}><span className="metric-label"><MetricIcon label={String(label)} admin />{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}</div>{selectedRiskLevel && <section className="data-card admin-risk-details" id="admin-risk-details"><div className="data-card-heading">{selectedRiskLevel.toUpperCase()} risk assessments</div><div className="assessment-stats"><div><span>Total assessments</span><strong>{String(riskCounts?.[selectedRiskLevel] ?? 0)}</strong></div><div><span>Average score · latest loaded results</span><strong>{(() => { const matching = riskAssessments.filter((assessment) => String(assessment.risk_level).toLowerCase() === selectedRiskLevel); return matching.length ? `${Math.round(matching.reduce((total, assessment) => total + Number(assessment.risk_score ?? 0), 0) / matching.length * 100)}%` : '—' })()}</strong></div><div><span>Loaded matching records</span><strong>{riskAssessments.filter((assessment) => String(assessment.risk_level).toLowerCase() === selectedRiskLevel).length}</strong></div><div><span>Displayed record limit</span><strong>100 latest</strong></div></div>{riskDetailsLoading ? <div className="empty-state">Loading risk assessments…</div> : riskDetailsError ? <div className="status-line" role="alert">{riskDetailsError}</div> : <DataTable rows={riskAssessments.filter((assessment) => String(assessment.risk_level).toLowerCase() === selectedRiskLevel)} columns={['username', 'risk_score', 'decision', 'is_simulated', 'created_at']} />}<section className="risk-chat" aria-label="Risk assessment chat"><div className="risk-chat-heading"><div><strong>Risk assistant</strong><span>Backend grounded security copilot</span></div><span className="simulation-tag">GEMINI AI</span></div><div className="risk-chat-log" role="log" aria-live="polite">{riskChatMessages.length === 0 && <p className="risk-chat-welcome">Hỏi về số liệu của nhóm rủi ro {selectedRiskLevel.toUpperCase()} đang được hiển thị.</p>}{riskChatMessages.map((chatMessage, index) => <p key={`${index}-${chatMessage.role}`} className={`risk-chat-message ${chatMessage.role}`}><strong>{chatMessage.role === 'user' ? 'You' : 'Assistant'}</strong>{chatMessage.text}</p>)}</div><form className="risk-chat-form" onSubmit={sendRiskChatMessage}><input aria-label="Ask about risk statistics" value={riskChatInput} onChange={(event) => setRiskChatInput(event.target.value)} placeholder="Hỏi về số liệu rủi ro…" maxLength={500} /><button type="submit" disabled={!riskChatInput.trim() || riskDetailsLoading}>Send</button></form></section></section>}<section className="data-card"><div className="data-card-heading">Recent login activity</div><DataTable rows={recent ?? []} columns={['username', 'ip_address', 'status', 'risk_level', 'decision', 'created_at']} compact /></section><section className="data-card"><div className="data-card-heading">Recent security alerts</div><DataTable rows={alerts ?? []} columns={['user_id', 'type', 'severity', 'message', 'created_at']} compact renderActions={(row) => row.approval_available ? <button className="table-action" onClick={() => void action(() => api.post(`/admin/security-alerts/${String(row.id)}/approve-device`), 'Device approved. Ask the user to retry Passkey login.')}>Approve device</button> : null} /></section></>}
        
        {path === '/admin/users' && <DataTable rows={rows} columns={['username', 'email', 'display_name', 'role', 'status', 'email_verified', 'failed_attempts', 'last_login_at', 'created_at']} variant="users" renderActions={(row) => <select className="table-select" aria-label={`Change status for ${String(row.username)}`} value={String(row.status)} onChange={(event) => void action(() => api.patch(`/admin/users/${String(row.id)}/status`, { status: event.target.value }), 'User status updated.')}><option value="active">Active</option><option value="locked">Locked</option><option value="disabled">Disabled</option><option value="pending">Pending</option></select>} />}
        {path === '/admin/security-policies' && rows[0] && <><DeviceTrustPolicyForm policy={rows[0]} busy={busy} onSave={(changes) => void action(() => api.patch(`/admin/device-trust-policies/${String(rows[0].id)}`, changes), 'Adaptive device trust policy updated.')} /><section className="data-card"><div className="data-card-heading">Policy change history</div><DataTable rows={policyHistory} columns={['created_at', 'actor_id', 'snapshot']} /></section></>}
        {path === '/admin/risk-policies' && <DataTable rows={rows} columns={['name', 'allow_threshold', 'deny_threshold', 'max_failed_attempts', 'lockout_minutes', 'step_up_methods', 'otp_ttl_seconds', 'session_ttl_minutes', 'blocked_countries', 'is_active']} renderActions={(row) => <button className="table-action" onClick={() => { const allow = window.prompt('Allow threshold (0-1)', String(row.allow_threshold)); const deny = window.prompt('Deny threshold (0-1)', String(row.deny_threshold)); if (allow && deny) void action(() => api.patch(`/admin/risk-policies/${String(row.id)}`, { allow_threshold: Number(allow), deny_threshold: Number(deny) }), 'Risk policy thresholds updated.') }}>Edit thresholds</button>} />}
        {path === '/admin/audit-logs' && <DataTable rows={rows} columns={['id', 'actor_id', 'action', 'entity_type', 'entity_id', 'ip_address', 'details', 'created_at']} />}
        {path === '/admin/feedback' && <DataTable rows={rows} columns={['username', 'risk_level', 'decision', 'risk_score', 'is_simulated', 'created_at']} renderActions={(row) => <><button className="table-action" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'legitimate' }), 'Assessment labeled legitimate.')}>Legitimate</button><button className="table-action danger-text" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'fraud' }), 'Assessment labeled fraud.')}>Fraud</button></>} />}
        {path === '/admin/ai-models' && <DataTable rows={rows} columns={['name', 'version', 'algorithm', 'artifact_path', 'training_samples', 'status', 'activated_at', 'created_at']} />}
      </main></div><footer className="footer"><span>ADMIN OPERATIONS ARE AUDITED</span><span>ROLE CHECKED BY FASTAPI</span></footer></div>
}
