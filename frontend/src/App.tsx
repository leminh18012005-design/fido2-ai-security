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
  score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH' | 'CRITICAL'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  engine?: string
  explanation?: string
  risk_v2?: { score: number; score_available?: boolean; score_max?: number; score_source?: string; level: string; decision: string; recommended_action?: string; effective_decision?: string; engine_mode?: string; decision_reason?: string; ai_status: string; ai_model?: string | null; ai_prompt_version?: string | null; ai_score_source?: string; ai_suggested_score?: number | null; ai_suggested_action?: string | null; ai_suggested_group_scores?: Record<string, number>; config_version: string; evaluated_at?: string; category_scores: Record<string, { score: number; max_score?: number; max?: number; status?: string }>; factors: { rule_id: string; category: string; points: number; reason: string; triggered?: boolean; applied?: boolean; source?: string | null; confidence?: number | null; evidence_status?: string; suppressed_reason?: string | null }[]; evidence_coverage?: Record<string, string>; evidence_coverage_details?: Record<string, { code?: string; provider_code?: string }>; hard_block_reasons?: string[]; ai_reasoning?: string | null }
  session_id?: string
  access_token?: string
  step_up_required?: boolean
  step_up_challenge_id?: string
  step_up_options?: PublicKeyCredentialRequestOptionsJSON
  role?: 'user' | 'admin'
  message: string
  requires_password_setup?: boolean
}

type FailedLoginRiskResult = {
  score: number
  score_available: boolean
  score_max: number
  explanation?: string
  factors: { rule_id: string; points: number; reason: string }[]
  failed_attempts_window: number
}

function localizedRiskFactorReason(ruleId: string, reason: string): string {
  if (i18n.language !== 'vi') return reason
  const descriptions: Record<string, string> = {
    AUTH_001: 'Xác minh Passkey thành công.', AUTH_002: 'Chữ ký FIDO không hợp lệ; chặn đăng nhập.', AUTH_003: 'Thử thách FIDO hết hạn; chặn đăng nhập.', AUTH_004: 'Phát hiện phát lại thử thách; chặn đăng nhập.', AUTH_005: 'Không tìm thấy Passkey; chặn đăng nhập.', AUTH_006: 'Passkey đã bị thu hồi; chặn đăng nhập.', AUTH_007: 'Tài khoản bị khóa hoặc vô hiệu hóa.', HR_IP_BLACKLIST_NEW_LOCATION: 'IP trong danh sách đen kết hợp với vị trí mới; chặn ngay.',
    DEVICE_001: 'Thiết bị đã có lịch sử trong tài khoản.', DEVICE_002: 'Thiết bị chưa có trong lịch sử tài khoản.', DEVICE_003: 'Dấu hiệu thiết bị thay đổi nhẹ.', DEVICE_004: 'Trình duyệt hoặc hệ điều hành chưa quen thuộc.', DEVICE_005: 'Thiết bị có lịch sử lạm dụng đã xác nhận.', DEVICE_006: 'Luật danh sách chặn thiết bị cũ đã ngừng dùng trong V4.', DEVICE_007: 'Dấu hiệu tự động hóa từ User-Agent; tín hiệu này có thể bị giả mạo.',
    NETWORK_001: 'Địa chỉ mạng từng được ghi nhận.', NETWORK_002: 'Địa chỉ mạng mới so với lịch sử thiết bị.', NETWORK_003: 'Nhà cung cấp tích hợp báo VPN hoặc proxy.', NETWORK_004: 'Nhà cung cấp tích hợp báo uy tín IP thấp.', NETWORK_005: 'Nguồn tình báo xác nhận IP nguy hiểm.', NETWORK_006: 'Tốc độ đăng nhập thất bại từ IP cao.', NETWORK_007: 'IP nằm trong danh sách đen; chặn cứng.', NETWORK_008: 'Nhiều tài khoản đã thử đăng nhập từ cùng IP trong cửa sổ thời gian.',
    LOCATION_001: 'Vị trí đã từng được ghi nhận.', LOCATION_002: 'Dữ liệu đã xác minh cho thấy vị trí mới.', LOCATION_003: 'Dữ liệu đã xác minh cho thấy quốc gia mới.', LOCATION_004: 'Lịch sử và thời gian xác minh di chuyển bất khả thi.',
    BEHAVIOR_001: 'Hành vi đăng nhập bình thường.', BEHAVIOR_002: 'Tần suất đăng nhập khác thường.', BEHAVIOR_003: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_004: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_005: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_007: 'Nhiều tài khoản có lần đăng nhập thất bại gần đây từ cùng IP; chỉ chấm một lần, không cộng trùng với NETWORK_008.', ACCOUNT_001: 'Tín hiệu rò rỉ thông tin xác thực (chỉ tham khảo).', ACCOUNT_002: 'Tài khoản vừa khôi phục trong 24 giờ qua.',
    SESSION_001: 'Ngữ cảnh phiên bình thường.', SESSION_002: 'Ngữ cảnh phiên khác thường.', SESSION_003: 'Luật phát lại phiên cũ đã chuyển khỏi Risk Engine V4.', SESSION_004: 'Luật sửa đổi phiên cũ đã chuyển khỏi Risk Engine V4.', AI_ANOMALY: 'Gemini chỉ giải thích kết quả đã lưu; không cộng điểm và không đổi quyết định.',
  }
  return descriptions[ruleId] ?? reason
}

function readLoginRiskData(): RiskResult | null {
  try {
    const raw = sessionStorage.getItem('login_risk_data')
    if (!raw) return null
    const value: unknown = JSON.parse(raw)
    if (!value || typeof value !== 'object') return null
    const risk = value as Partial<RiskResult>
    if (typeof risk.score !== 'number' || !Number.isFinite(risk.score) || risk.score < 0 || risk.score > 100) return null
    if (!['LOW', 'MEDIUM', 'HIGH', 'CRITICAL'].includes(String(risk.risk_level))) return null
    if (!['ALLOW', 'STEP_UP', 'BLOCK'].includes(String(risk.action))) return null
    return risk as RiskResult
  } catch { return null }
}

function HeaderRiskBadge({ riskData }: { riskData: RiskResult | null }) {
  const { t } = useTranslation()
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
  const scoreMax = riskData.risk_v2?.score_max ?? 100
  const scoreAvailable = riskData.risk_v2?.score_available === true
  const score = Math.round(Math.min(scoreMax, Math.max(0, riskData.score)))
  const levelLabel = t(`pages.riskLevel_${level}`)
  const action = riskData.action === 'ALLOW' ? t('pages.riskActionAllowed') : riskData.action === 'STEP_UP' ? t('pages.riskActionStepUp') : t('pages.riskActionBlocked')
  return <div className="header-risk-wrap" ref={rootRef}>
    <button type="button" className={`header-risk-badge ${level}`} aria-haspopup="dialog" aria-expanded={open} aria-controls="header-risk-popover" onClick={() => setOpen(value => !value)}>
      <ShieldCheck size={14} aria-hidden="true" /><span>{t('pages.riskBadge')} · {levelLabel}</span><strong>{scoreAvailable ? score : '—'}</strong>
    </button>
    {open && <section className={`header-risk-popover risk-panel ${level}`} id="header-risk-popover" role="dialog" aria-label={t('pages.loginRiskAssessment')}>
      <div className="risk-topline"><span>{t('pages.loginRiskAssessment')}</span><span className="risk-level">{levelLabel}</span></div>
      <div className="risk-score-row"><div><b>{scoreAvailable ? score : t('pages.securityAIScoreUnavailable')}</b>{scoreAvailable && <span>{t('pages.riskScoreOutOf100')}</span>}</div><span>{levelLabel}</span></div>
      {scoreAvailable && <div className="risk-meter" role="meter" aria-label={t('pages.riskMeterLabel')} aria-valuemin={0} aria-valuemax={scoreMax} aria-valuenow={score}><span style={{ width: `${Math.min(100, score / scoreMax * 100)}%` }} /></div>}
      <p><strong>{t('pages.riskActionLabel')}:</strong> {action}</p>
      {riskData.explanation && <p>{riskData.explanation}</p>}
      <p className="header-risk-engine">{riskData.engine ?? 'GEMINI AI'}</p>
      {riskData.risk_v2 && <section className="risk-v2-breakdown" aria-label={t('pages.riskV2Breakdown')}>
        <h3>{t('pages.riskV2Breakdown')}</h3>
        <div className="risk-v2-ai-row"><span>{t('pages.securityRiskScore')}</span><strong>{scoreAvailable ? `${score}/100` : t('pages.securityAIScoreUnavailable')}</strong><span>{t('pages.riskV2AiStatus')}</span><strong>{t(`pages.riskAiStatus_${riskData.risk_v2.ai_status}`)}</strong></div>
        {(riskData.risk_v2.ai_model || riskData.risk_v2.ai_prompt_version) && <p className="risk-v2-version">{t('pages.riskV2AiModel')}: {riskData.risk_v2.ai_model ?? '—'} · {t('pages.riskV2AiPrompt')}: {riskData.risk_v2.ai_prompt_version ?? '—'}</p>}
        <p className="risk-v2-version">{t('pages.riskV2Mode')}: {riskData.risk_v2.engine_mode ?? '—'} · {t('pages.riskV2RecommendedAction')}: {riskData.risk_v2.recommended_action ?? riskData.risk_v2.decision} · {t('pages.riskV2EffectiveAction')}: {riskData.risk_v2.effective_decision ?? riskData.risk_v2.decision}</p>
        {scoreAvailable && <div className="risk-v2-category-list">{Object.entries(riskData.risk_v2.category_scores).filter(([category]) => ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'].includes(category.toUpperCase())).map(([category, value]) => { const detail = riskData.risk_v2?.evidence_coverage_details?.[category.toUpperCase()]; return <div key={category}><span>{t(`pages.riskCategory_${category.toUpperCase()}`)} · {t(`pages.riskCoverage_${value.status ?? 'UNKNOWN'}`)}</span><strong>{value.score}/{value.max_score ?? value.max ?? 0}</strong>{detail?.code && <small>{t(`pages.riskCoverageDetail_${detail.code}`, { defaultValue: detail.code })}{detail.provider_code ? ` · ${t(`pages.riskCoverageDetail_${detail.provider_code}`, { defaultValue: detail.provider_code })}` : ''}</small>}</div> })}</div>}
        <div className="risk-v2-factors"><h4>{t('pages.riskV2TriggeredRules')}</h4>{riskData.risk_v2.factors.filter((factor) => factor.triggered !== false).length ? riskData.risk_v2.factors.filter((factor) => factor.triggered !== false).map((factor) => <div key={factor.rule_id}><strong>{factor.rule_id} · +{factor.points}</strong><span>{localizedRiskFactorReason(factor.rule_id, factor.reason)}{factor.suppressed_reason ? ` · ${t('pages.riskV2NotAdded')}: ${factor.suppressed_reason}` : ''}{factor.source ? ` · ${factor.source}` : ''}</span></div>) : <p>{t('pages.riskV2NoRules')}</p>}</div>
        {!!riskData.risk_v2.hard_block_reasons?.length && <p className="risk-v2-hard-block">{t('pages.riskV2HardBlock')}: {riskData.risk_v2.hard_block_reasons.join('; ')}</p>}
        <p className="risk-v2-version">{t('pages.riskV2Version')}: {riskData.risk_v2.config_version}{riskData.risk_v2.evaluated_at ? ` · ${new Date(riskData.risk_v2.evaluated_at).toLocaleString()}` : ''}</p>
      </section>}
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
  const { t } = useTranslation()
  if (loading) return <div className="analytics-loading">{t('common.loading')}</div>
  if (error) return <div className="analytics-error" role="alert">{error}{onRetry && <button onClick={onRetry}>{t('ui.retry')}</button>}</div>
  if (!data) return null
  const pie = (heading: string, rows: DashboardChartData['risk']) => <section className="data-card analytics-card"><header>{heading}</header>{rows.length ? <><div className="analytics-plot donut"><ResponsiveContainer width="100%" height="100%"><PieChart><Pie data={rows} dataKey="value" nameKey="name" innerRadius="55%" outerRadius="78%" paddingAngle={3} animationDuration={450}>{rows.map((row,index)=><Cell key={row.name} fill={chartColors[index%chartColors.length]}/>)}</Pie><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Legend/></PieChart></ResponsiveContainer></div></> : <p className="analytics-empty">{t('ui.noData')}</p>}</section>
  const totals = [{name:t('nav.passkeys'),value:data.passkeys},{name:t('nav.devices'),value:data.devices},{name:t('ui.activeSessions'),value:data.sessions},{name:t('ui.unreadAlerts'),value:data.unreadAlerts}].filter(item=>item.value>0)
  return <div className="analytics-section"><div className="analytics-heading"><h2>{title}</h2>{demo && <span className="analytics-demo">{t('ui.demoData')}</span>}</div><div className="analytics-grid"><section className="data-card analytics-card"><header>{t('ui.securityResources')}</header>{totals.length ? <div className="analytics-plot"><ResponsiveContainer width="100%" height="100%"><BarChart data={totals}><CartesianGrid stroke="var(--chart-grid)" vertical={false}/><XAxis dataKey="name" tick={{fill:'var(--chart-label)',fontSize:11}}/><YAxis allowDecimals={false} tick={{fill:'var(--chart-label)',fontSize:11}}/><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Bar dataKey="value" name={t('ui.currentTotal')} radius={[5,5,0,0]} animationDuration={450}>{totals.map((row,index)=><Cell key={row.name} fill={chartColors[index]}/>)}</Bar></BarChart></ResponsiveContainer></div>:<p className="analytics-empty">{t('ui.noData')}</p>}</section>{pie(t('ui.riskDistribution'),data.risk)}<section className="data-card analytics-card"><header>{t('ui.loginActivity')}</header>{data.logins.length ? <div className="analytics-plot"><ResponsiveContainer width="100%" height="100%"><AreaChart data={data.logins}><CartesianGrid stroke="var(--chart-grid)"/><XAxis dataKey="name" tick={{fill:'var(--chart-label)',fontSize:10}}/><YAxis allowDecimals={false} tick={{fill:'var(--chart-label)',fontSize:10}}/><Tooltip contentStyle={{background:'var(--surface)',border:'1px solid var(--line)',borderRadius:9,color:'var(--ink)'}}/><Legend/><Area dataKey="success" name={t('pages.status_allow')} stroke="#34d399" fill="#34d399" fillOpacity={.16} animationDuration={450}/><Area dataKey="failed" name={t('pages.status_high')} stroke="#fb7185" fill="#fb7185" fillOpacity={.12}/><Area dataKey="blocked" name={t('pages.status_block')} stroke="#fbbf24" fill="#fbbf24" fillOpacity={.1}/></AreaChart></ResponsiveContainer></div>:<p className="analytics-empty">{t('ui.noData')}</p>}</section>{pie(t('ui.deviceStates'),data.deviceStates)}{pie(t('ui.alertSeverity'),data.alertSeverities)}</div></div>
}

type RiskChatContext = {
  score: number
  risk_level: 'LOW' | 'MEDIUM' | 'HIGH' | 'CRITICAL'
  action: 'ALLOW' | 'STEP_UP' | 'BLOCK'
  explanation: string
  engine: 'GEMINI AI'
}

function toRiskChatContext(result: RiskChatContext | (Pick<RiskResult, 'score' | 'risk_level' | 'action'> & Partial<Pick<RiskResult, 'explanation' | 'message' | 'engine'>>)): RiskChatContext {
  return {
    score: result.score,
    risk_level: result.risk_level,
    action: result.action,
    explanation: result.explanation ?? ('message' in result ? result.message : undefined) ?? 'Risk assessment completed.',
    engine: 'GEMINI AI',
  }
}

function localizeRuntimeMessage(value: string): string {
  if (i18n.language !== 'vi') return value
  const exact: Record<string, string> = {
    'Ready when you are.': 'Hệ thống đã sẵn sàng.', 'Administrator access is required.': 'Yêu cầu quyền quản trị viên.',
    'Creating your account...': 'Đang tạo tài khoản…', 'Waiting for your authenticator...': 'Đang chờ thiết bị xác thực…',
    'Verifying your new passkey...': 'Đang xác minh Passkey mới…', 'Passkey registered successfully. You can sign in now.': 'Đã đăng ký Passkey thành công. Bạn có thể đăng nhập.',
    'Preparing passkey authentication...': 'Đang chuẩn bị xác thực Passkey…', 'Verifying FIDO2 response and evaluating risk...': 'Đang xác minh phản hồi FIDO2 và đánh giá rủi ro…',
    'Signing in...': 'Đang đăng nhập…', 'Confirm the additional Passkey verification…': 'Hãy xác nhận bước xác minh Passkey bổ sung…',
    'Additional verification complete. Session created.': 'Đã xác minh bổ sung. Phiên đăng nhập đã được tạo.',
    'Session revoked. You are signed out.': 'Đã thu hồi phiên đăng nhập. Bạn đã đăng xuất.',
    'New passkey registered. Sign in with it to create a session.': 'Đã đăng ký Passkey mới. Hãy đăng nhập bằng Passkey này để tạo phiên.',
    'Admin passkey registered. Sign in with the admin account.': 'Đã đăng ký Passkey quản trị. Hãy đăng nhập bằng tài khoản quản trị.',
    'FIDO2 verified; risk policy blocked the login.': 'Đã xác minh FIDO2 nhưng chính sách rủi ro đã chặn đăng nhập.',
    'Password verified; risk policy blocked the login.': 'Đã xác minh mật khẩu nhưng chính sách rủi ro đã chặn đăng nhập.',
    'Complete the second Passkey verification to create a session.': 'Hãy hoàn tất xác minh Passkey lần thứ hai để tạo phiên đăng nhập.',
  }
  return exact[value] ?? value
}

function errorMessage(error: unknown): string {
  const messages: Record<string, string> = {
    INVALID_SIGNATURE: i18n.t('pages.passkeyErrorInvalidSignature'),
    INVALID_CHALLENGE: i18n.t('pages.passkeyErrorInvalidChallenge'),
    CHALLENGE_ALREADY_USED: i18n.t('pages.passkeyErrorChallengeUsed'),
    CHALLENGE_EXPIRED: i18n.t('pages.passkeyErrorChallengeExpired'),
    CREDENTIAL_REVOKED_OR_UNKNOWN: i18n.t('pages.passkeyErrorCredential'),
    INVALID_CREDENTIAL: i18n.t('pages.passkeyErrorCredential'),
    CURRENT_PASSWORD_INVALID: i18n.t('pages.passwordCurrentInvalid'),
    NEW_PASSWORD_MUST_DIFFER: i18n.t('pages.passwordSame'),
    ACCOUNT_SCHEMA_REQUIRED: 'Cơ sở dữ liệu chưa có cấu trúc tài khoản cần thiết.',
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
    if (typeof detail === 'string') return localizeRuntimeMessage(messages[detail] ?? detail)
    if (Array.isArray(detail)) return detail.map((item) => item.msg ?? (i18n.language === 'vi' ? 'Yêu cầu không hợp lệ' : 'Invalid request')).join('; ')
    return localizeRuntimeMessage(error.message)
  }
  return error instanceof Error ? localizeRuntimeMessage(error.message) : i18n.language === 'vi' ? 'Đã xảy ra lỗi.' : 'Something went wrong.'
}

function AppPage({ children, chatContext, engine }: { children: React.ReactNode; chatContext: RiskChatContext | null; engine: 'GEMINI AI' }) {
  return <>{children}<RiskChatWidget context={chatContext} engine={engine} /></>
}

function RiskChatWidget({ context, engine }: { context: RiskChatContext | null; engine: 'GEMINI AI' }) {
  const { t, i18n } = useTranslation()
  const adminMode = window.location.pathname.startsWith('/admin/')
  const [open, setOpen] = useState(false)
  const [input, setInput] = useState('')
  const [messages, setMessages] = useState<{ role: 'user' | 'assistant'; text: string }[]>([])
  const [thinking, setThinking] = useState(false)
  const generation = useRef(0)
  const chatLogRef = useRef<HTMLDivElement>(null)
  const dragOrigin = useRef<{ x: number; y: number; left: number; top: number } | null>(null)
  const resizeOrigin = useRef<{ x: number; y: number; left: number; top: number; width: number; height: number; edge: string } | null>(null)
  const [position, setPosition] = useState<{ left: number; top: number } | null>(null)
  const [size, setSize] = useState<{ width: number; height: number } | null>(null)

  useEffect(() => {
    if (open && chatLogRef.current) {
      chatLogRef.current.scrollTop = chatLogRef.current.scrollHeight
    }
  }, [messages, open])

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
        question: (i18n.language === 'vi' ? `Hãy luôn trả lời bằng tiếng Việt. Câu hỏi: ${question}` : question).slice(0, 1000),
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

  function startDragging(event: React.PointerEvent<HTMLDivElement>) {
    if ((event.target as HTMLElement).closest('button')) return
    const rect = event.currentTarget.closest('aside')?.getBoundingClientRect()
    if (!rect) return
    event.currentTarget.setPointerCapture(event.pointerId)
    dragOrigin.current = { x: event.clientX, y: event.clientY, left: rect.left, top: rect.top }
  }

  function dragChat(event: React.PointerEvent<HTMLDivElement>) {
    if (!dragOrigin.current) return
    const origin = dragOrigin.current
    const widget = event.currentTarget.closest('aside')
    const rect = widget?.getBoundingClientRect()
    const width = rect?.width ?? 380
    const height = rect?.height ?? 440
    setPosition({
      left: Math.max(0, Math.min(window.innerWidth - width, origin.left + event.clientX - origin.x)),
      top: Math.max(0, Math.min(window.innerHeight - height, origin.top + event.clientY - origin.y)),
    })
  }

  function startResizing(event: React.PointerEvent<HTMLDivElement>) {
    event.preventDefault()
    event.stopPropagation()
    const rect = event.currentTarget.closest('aside')?.getBoundingClientRect()
    if (!rect) return
    event.currentTarget.setPointerCapture(event.pointerId)
    resizeOrigin.current = { x: event.clientX, y: event.clientY, left: rect.left, top: rect.top, width: rect.width, height: rect.height, edge: event.currentTarget.dataset.edge ?? 'se' }
  }

  function resizeChat(event: React.PointerEvent<HTMLDivElement>) {
    const origin = resizeOrigin.current
    if (!origin) return
    event.preventDefault()
    const dx = event.clientX - origin.x
    const dy = event.clientY - origin.y
    const minWidth = 300
    const minHeight = 260
    let width = origin.width
    let height = origin.height
    let left = origin.left
    let top = origin.top
    if (origin.edge.includes('e')) width = Math.min(window.innerWidth - left, Math.max(minWidth, origin.width + dx))
    if (origin.edge.includes('s')) height = Math.min(window.innerHeight - top, Math.max(minHeight, origin.height + dy))
    if (origin.edge.includes('w')) { width = Math.min(origin.left + origin.width, Math.max(minWidth, origin.width - dx)); left = origin.left + origin.width - width }
    if (origin.edge.includes('n')) { height = Math.min(origin.top + origin.height, Math.max(minHeight, origin.height - dy)); top = origin.top + origin.height - height }
    setSize({ width, height })
    setPosition({ left, top })
  }

  if (!sessionStorage.getItem('session_token')) return null

  return <>
    {!open && <button type="button" className={`login-risk-chat-launcher${adminMode ? ' admin-chat-launcher' : ''}`} aria-label={t('chat.open')} title={t('chat.open')} onClick={() => setOpen(true)}>
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 11.5a7.5 7.5 0 0 1-7.5 7.5H6l-3 2v-6a7.5 7.5 0 1 1 17-3.5Z" /></svg>
    </button>}
    {open && <aside className={`login-risk-chat-widget${adminMode ? ' admin-chat-widget' : ''}`} aria-label={t('chat.title')} style={{ ...(position ? { left: position.left, top: position.top, right: 'auto', bottom: 'auto' } : {}), ...(size ? { width: size.width, height: size.height } : {}) }}>
      <div className="login-risk-chat-heading" onPointerDown={startDragging} onPointerMove={dragChat} onPointerUp={() => { dragOrigin.current = null }} onPointerCancel={() => { dragOrigin.current = null }}><div><strong>{t('chat.title')}</strong><span>{context ? t('chat.riskHelp', { engine }) : t('chat.securityHelp', { engine })}</span></div><button type="button" aria-label={t('chat.close')} title={t('chat.close')} onClick={closeChat}>×</button></div>
      <div ref={chatLogRef} className="login-risk-chat-log" role="log" aria-live="polite">
        {messages.length === 0 && <p className="risk-chat-welcome">{context ? t('chat.riskWelcome') : t('chat.securityWelcome')}</p>}
        {messages.map((chatMessage, index) => <p key={`${index}-${chatMessage.role}`} className={`risk-chat-message ${chatMessage.role}`}><strong>{chatMessage.role === 'user' ? 'Bạn' : 'Trợ lý'}</strong>{chatMessage.text}</p>)}
        {thinking && <p className="risk-chat-message assistant thinking" role="status"><strong>Trợ lý</strong><span>Đang phân tích<span className="thinking-dots">...</span></span></p>}
      </div>
      <form className="risk-chat-form" onSubmit={sendMessage}>
        <input aria-label={t('chat.input')} value={input} onChange={(event) => setInput(event.target.value)} placeholder={t('chat.placeholder')} maxLength={1000} disabled={thinking} />
        <button type="submit" disabled={!input.trim() || thinking}>{t('chat.send')}</button>
      </form>
      {['n','e','s','w','ne','nw','se','sw'].map((edge) => <div key={edge} className={`risk-chat-resizer ${edge}`} data-edge={edge} role="separator" aria-label={t('chat.resize')} onPointerDown={startResizing} onPointerMove={resizeChat} onPointerUp={() => { resizeOrigin.current = null }} onPointerCancel={() => { resizeOrigin.current = null }} />)}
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
  const [failedLoginRisk, setFailedLoginRisk] = useState<FailedLoginRiskResult | null>(null)
  const [passkeyGateFailure, setPasskeyGateFailure] = useState('')
  const [chatContext, setChatContext] = useState<RiskChatContext | null>(null)
  const [loginRiskDetailsOpen, setLoginRiskDetailsOpen] = useState(false)
  const [message, setMessage] = useState(localizeRuntimeMessage('Ready when you are.'))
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
      const target = needsSetup ? response.data.role === 'admin' ? '/admin/profile' : '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard'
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
        setMessage(localizeRuntimeMessage('Administrator access is required.'))
      } else if (needsSetup) {
        const setupPath = response.data.role === 'admin' ? '/admin/profile' : '/profile'
        if (path !== setupPath) {
          window.history.replaceState({}, '', setupPath)
          setPath(setupPath)
        }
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
    if (requiresPasswordSetup && path !== '/profile' && path !== '/admin/profile' && path !== '/login') {
      const setupPath = path.startsWith('/admin/') ? '/admin/profile' : '/profile'
      window.history.replaceState({}, '', setupPath)
      setPath(setupPath)
    }
  }, [requiresPasswordSetup, path])

  function navigate(nextPath: string) {
    if (requiresPasswordSetup && nextPath !== '/profile' && nextPath !== '/admin/profile' && nextPath !== '/login') {
      nextPath = nextPath.startsWith('/admin/') ? '/admin/profile' : '/profile'
    }
    window.history.pushState({}, '', nextPath)
    //setAuthChecking(isProtectedPath(nextPath))
    setPath(nextPath)
  }

  function passkeyEnvironmentError(): string | null {
    if (!window.isSecureContext) return t('ui.passkeysRequireHttps')
    if (!('PublicKeyCredential' in window)) return t('ui.browserNoWebauthn')
    return null
  }

  async function registerPasskey() {
    const environmentError = passkeyEnvironmentError()
    if (environmentError) { setMessage(environmentError); return }
    setBusy(true)
    setMessage(localizeRuntimeMessage('Creating your account...'))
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
      setMessage(localizeRuntimeMessage('Waiting for your authenticator...'))
      const options = await api.post('/auth/passkey/register/options', { user_id: createdUserId })
      const credential = await startRegistration({ optionsJSON: options.data })
      setMessage(localizeRuntimeMessage('Verifying your new passkey...'))
      const verified = await api.post('/auth/passkey/register/verify', { user_id: createdUserId, credential })
      if (verified.data.recovery_code) setRecoveryCode(verified.data.recovery_code)
      setMode('login')
      setMessage(localizeRuntimeMessage('Passkey registered successfully. You can sign in now.'))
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
    setMessage(localizeRuntimeMessage('Preparing passkey authentication...'))
    setResult(null)
    setFailedLoginRisk(null)
    setPasskeyGateFailure('')
    setChatContext(null)
    setLoginRiskDetailsOpen(false)
    let browserChallenge: string | null = null
    let awaitingAuthenticator = false
    try {
      const options = await api.post('/auth/passkey/login/options', { username })
      if (typeof options.data.challenge !== 'string') throw new Error('Passkey challenge is missing.')
      browserChallenge = options.data.challenge
      setMessage(localizeRuntimeMessage('Waiting for your authenticator...'))
      awaitingAuthenticator = true
      const credential = await startAuthentication({ optionsJSON: options.data })
      awaitingAuthenticator = false
      setMessage(localizeRuntimeMessage('Verifying FIDO2 response and evaluating risk...'))
      const response = await api.post<RiskResult>('/auth/passkey/login/verify', { username, credential })
      sessionStorage.setItem('login_risk_data', JSON.stringify(response.data))
      setResult(response.data)
      setChatContext(toRiskChatContext(response.data))
      setMessage(localizeRuntimeMessage(response.data.message))
      if (response.data.access_token && response.data.session_id) {
        sessionStorage.setItem('session_token', response.data.access_token)
        sessionStorage.setItem('session_id', response.data.session_id)
        setActiveSession(response.data.session_id)
        const needsSetup = Boolean(response.data.requires_password_setup)
        setRequiresPasswordSetup(needsSetup)
        navigate(needsSetup ? response.data.role === 'admin' ? '/admin/profile' : '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
        showSuccess('Đăng nhập bằng Passkey thành công.')
      }
      if (response.data.step_up_challenge_id) setStepUpId(response.data.step_up_challenge_id)
    } catch (error) {
      let failureRecordError: unknown = null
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
        } catch (recordError) {
          failureRecordError = recordError
        }
      }
      const recordErrorMessage = failureRecordError
        ? i18n.language.startsWith('vi')
          ? ` Không thể lưu lần thử Passkey: ${errorMessage(failureRecordError)}`
          : ` Could not record the Passkey attempt: ${errorMessage(failureRecordError)}`
        : ''
      setMessage(`${errorMessage(error)}${recordErrorMessage}`)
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
    setMessage(localizeRuntimeMessage(registering ? 'Creating your account...' : 'Signing in...'))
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
      if (data.score !== undefined && data.risk_level) {
        sessionStorage.setItem('login_risk_data', JSON.stringify({
          score: data.score,
          risk_level: data.risk_level,
          action: data.action,
          explanation: data.explanation,
          engine: data.engine ?? 'GEMINI AI',
          risk_v2: data.risk_v2
        }))
      }

      if (data.action === 'BLOCK') {
        setResult(data)
        setMessage(localizeRuntimeMessage(data.message || 'Đăng nhập bị chặn bởi chính sách rủi ro.'))
        return
      }
      
      if (data.action === 'STEP_UP') {
        setResult(data)
        if (data.step_up_challenge_id) setStepUpId(data.step_up_challenge_id)
        setMessage(localizeRuntimeMessage(data.message || 'Yêu cầu xác thực bổ sung bằng Passkey.'))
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
      setMessage(localizeRuntimeMessage('Confirm the additional Passkey verification…'))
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
      setMessage(localizeRuntimeMessage('Additional verification complete. Session created.'))
      navigate(needsSetup ? response.data.role === 'admin' ? '/admin/profile' : '/profile' : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard')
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
      setMessage(localizeRuntimeMessage('Session revoked. You are signed out.'))
      navigate('/login')
    } catch (error) {
      setMessage(errorMessage(error))
    } finally {
      setBusy(false)
    }
  }

  if (isProtectedPath(path) && authChecking) {
    return <div className="app-shell"><main className="layout"><p role="status">{t('ui.checkingSession')}</p></main></div>
  }

  if (path === '/recovery') return <AppPage chatContext={chatContext} engine={riskEngine}><RecoveryPanel onBack={() => navigate('/login')} /></AppPage>
  if (path === '/admin/setup') return <AppPage chatContext={chatContext} engine={riskEngine}><AdminSetupPanel onBack={() => navigate('/login')} /></AppPage>
  if (path.startsWith('/admin/')) return <AppPage chatContext={chatContext} engine={riskEngine}><AdminConsole path={path} onNavigate={navigate} onSignOut={logout} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={() => setRequiresPasswordSetup(false)} />{successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}</AppPage>
  if (['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/security-center', '/alerts', '/profile', '/notifications'].includes(path)) {
    return <AppPage chatContext={chatContext} engine={riskEngine}><UserConsole path={path} onNavigate={navigate} onSignOut={logout} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={() => setRequiresPasswordSetup(false)} />{successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}</AppPage>
  }

  const riskClass = result?.risk_level.toLowerCase() ?? ''
  return (
    <div className="app-shell">
      <header className="topbar">
        <a className="brand" href="#home" aria-label={t('ui.securityHome')}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a>
        <div className="topbar-right">
          <LanguageSwitcher />
          <ThemeSwitcher />
          <span className="demo-chip"><span className="pulse-dot" /> {riskEngine}</span>
          <button className="quiet-button" onClick={logout} disabled={!activeSession || busy}>{activeSession ? t('common.signOut') : t('common.noSession')}</button>
        </div>
      </header>

      <main className="layout" id="home">
        <section className="hero-column">
          <div className="eyebrow"><span className="eyebrow-line" /> {t('pages.oneTap')}</div>
          <h1>{t('pages.hero')}<br /><span>{t('pages.trustedIdentity')}</span></h1>
          <p className="hero-copy">{t('pages.heroCopy')}</p>
          <div className="flow-card" aria-label={t('ui.authFlow')}>
            <div className="flow-step"><span className="flow-icon">01</span><span><b>{t('ui.verifyPasskey')}</b><small>{t('ui.originChallenge')}</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">02</span><span><b>{t('ui.assessRisk')}</b><small>{riskEngine} · {t('ui.riskEngine')}</small></span><i>✓</i></div><div className="flow-connector" />
            <div className="flow-step"><span className="flow-icon">03</span><span><b>{t('ui.protectSession')}</b><small>{t('ui.allowVerifyBlock')}</small></span><i>✓</i></div>
          </div>
          <div className="trust-note"><span className="lock-icon">⌑</span><span>{t('ui.privateKey')}<br /><b>{t('ui.publicKey')}</b></span></div>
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
              
              {method === 'passkey' && mode === 'login' && riskEngine === 'GEMINI AI' && <p className="field-hint">{geminiConfigured ? t('ui.geminiAutomatic') : t('ui.geminiMissing')}</p>}
              
              <button className="primary-button" type="submit" disabled={busy || (method === 'password' ? !username || !password || (mode === 'register' && (!email || !displayName || !confirmPassword)) : mode === 'login' ? !username : !username || !email || !displayName)}><span>{busy ? t('auth.pleaseWait') : method === 'password' ? mode === 'login' ? t('auth.signIn') : t('auth.createPasswordAccount') : mode === 'login' ? t('auth.continuePasskey') : t('auth.createPasskey')}</span><span aria-hidden="true">↗</span></button>
            </form>
            {googleAvailable && <button className="recovery-link" type="button" onClick={() => { window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/start` }}>{t('pages.google')}</button>}
            <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
            {passkeyGateFailure && <section className="risk-panel high login-risk-panel" role="alert">
              <div className="risk-topline"><span>{t('pages.securityGateBlocked')}</span><span className="risk-level">{t('pages.riskDecision_BLOCK')}</span></div>
              <p>{passkeyGateFailure}</p>
              <p>{t('pages.aiNotRunPasskeyFailed')}</p>
            </section>}
            {failedLoginRisk && <section className="risk-panel high login-risk-panel" role="status">
              <div className="risk-topline"><span>{t('ui.riskAssessment')}</span><span className="risk-level">{t('pages.riskDecision_BLOCK')}</span></div>
              <div className="risk-score-row"><strong>{failedLoginRisk.score_available ? <>{failedLoginRisk.score}<small>/{failedLoginRisk.score_max}</small></> : t('pages.securityAIScoreUnavailable')}</strong><div><span>{t('pages.securityObservedSignals')}</span><b>{i18n.language.startsWith('vi') ? `Lần đăng nhập lỗi: ${failedLoginRisk.failed_attempts_window}` : `Failed login attempts: ${failedLoginRisk.failed_attempts_window}`}</b></div></div>
              {failedLoginRisk.score_available && <div className="risk-meter"><span style={{ width: `${Math.min(100, failedLoginRisk.score / failedLoginRisk.score_max * 100)}%` }} /></div>}
              <p>{failedLoginRisk.explanation}</p>
              {failedLoginRisk.factors.filter((factor) => factor.points > 0).map((factor) => <p key={factor.rule_id}>{localizedRiskFactorReason(factor.rule_id, factor.reason)} · +{factor.points}</p>)}
            </section>}
            {userId && <div className="account-note">{t('ui.accountId')} <code>{userId}</code></div>}
            {recoveryCode && <div className="recovery-code-note"><b>{t('pages.saveRecovery')}</b><code>{recoveryCode}</code><small>{t('pages.hashOnly')}</small><button type="button" className="recovery-link" onClick={() => setRecoveryCode('')}>{t('pages.savedHide')}</button></div>}
            {mode === 'login' && <button className="recovery-link" type="button" onClick={() => navigate('/recovery')}>{t('pages.recover')}</button>}
            {mode === 'login' && <button className="recovery-link admin-setup-link" type="button" onClick={() => navigate('/admin/setup')}>{t('pages.adminSetup')}</button>}
            
            {result && <section className={`risk-panel ${riskClass} login-risk-panel`} aria-label={t('ui.riskResultDetails')} aria-expanded={loginRiskDetailsOpen} tabIndex={0} onClick={(event) => {
              const target = event.target
              if (target instanceof Element && target.closest('button, input, form, .login-risk-details')) return
              toggleLoginRiskDetails()
            }} onKeyDown={(event) => {
              if ((event.key === 'Enter' || event.key === ' ') && event.target === event.currentTarget) {
                event.preventDefault()
                toggleLoginRiskDetails()
              }
            }}>
              <div className="risk-topline"><span>{t('ui.riskAssessment')}</span><span className="risk-level">{t(`pages.riskLevel_${result.risk_level.toLowerCase()}`)}</span></div>
              <div className="risk-score-row"><strong>{result.risk_v2?.score_available === true ? <>{Math.round(result.score)}<small>/{result.risk_v2?.score_max ?? 100}</small></> : t('pages.securityAIScoreUnavailable')}</strong><div><span>{t('pages.riskV2EffectiveAction')}</span><b>{t(`pages.riskDecision_${result.action}`)}</b></div></div>
              {result.risk_v2?.score_available === true && <div className="risk-meter"><span style={{ width: `${Math.min(100, result.score / (result.risk_v2?.score_max ?? 100) * 100)}%` }} /></div>}<p>{result.engine ?? 'RISK ENGINE V4.1'} · {result.explanation ?? result.message}</p>
              {result.risk_v2 && <p className="risk-v2-version">{t('pages.riskV2RecommendedAction')}: {t(`pages.riskDecision_${String(result.risk_v2.recommended_action ?? result.risk_v2.decision).toUpperCase()}`)} · {t('pages.riskV2Mode')}: {result.risk_v2.engine_mode ?? 'OBSERVE'}</p>}
              {result.action === 'STEP_UP' && result.step_up_challenge_id && result.step_up_options && <div className="otp-box"><b>{t('ui.secondPasskey')}</b><p>{t('ui.completePasskey')}</p><button className="primary-button compact" onClick={() => void verifyPasskeyStepUp()} disabled={busy}>{busy ? t('ui.verifying') : t('ui.verifyWithPasskey')}</button></div>}
              {(result.session_id || activeSession) && <div className="session-note"><span className="session-dot" /> {t('ui.sessionActive')} · {(result.session_id ?? activeSession).slice(0, 8)}…</div>}
              <span className="risk-click-hint">{loginRiskDetailsOpen ? t('ui.clickHide') : t('ui.clickDetails')} ↘</span>
              {loginRiskDetailsOpen && <div className="login-risk-details">
                <div className="assessment-stats">
                  <div><span>{t('ui.riskEngineScore')}</span><strong>{Math.round(result.score)} / {result.risk_v2?.score_max ?? 100}</strong></div>
                  {result.risk_v2 && <div><span>{t('pages.securityRiskScore')}</span><strong>{result.risk_v2.score_available === true ? `${result.score}/${result.risk_v2.score_max ?? 100}` : t('pages.securityAIScoreUnavailable')}</strong></div>}
                  <div><span>{t('ui.riskLevel')}</span><strong>{t(`pages.riskLevel_${result.risk_level.toLowerCase()}`)}</strong></div>
                  <div><span>{t('ui.decision')}</span><strong>{t(`pages.riskDecision_${result.action}`)}</strong></div>
                  <div><span>{t('ui.riskEngine')}</span><strong>{result.engine ?? riskEngine}</strong></div>
                  <div><span>{t('ui.session')}</span><strong>{result.session_id || activeSession ? t('ui.active') : t('ui.notCreated')}</strong></div>
                  <div><span>{t('ui.stepUpVerification')}</span><strong>{result.step_up_required ? t('ui.required') : t('ui.notRequired')}</strong></div>
                </div>
                <div className="assessment-explanation"><span>{t('ui.assessmentExplanation')}</span><p>{result.explanation ?? result.message}</p></div>
              </div>}
            </section>}
          </div>
          <div className="card-foot"><span>{t('ui.protectedWebauthn')}</span><span>LOCALHOST · FIDO2</span></div>
        </section>
      </main>
      <footer className="footer"><span>FIDO GUARD <i>·</i> {t('ui.consoleFooter')}</span><span>{t('ui.builtTrust')}</span></footer>
      <RiskChatWidget context={chatContext} engine={riskEngine} />
      {successPopup && <SuccessDialog message={successPopup} onClose={() => setSuccessPopup('')} />}
    </div>
  )
}

export default function App() { return <ThemeProvider><Application /></ThemeProvider> }

function RecoveryPanel({ onBack }: { onBack: () => void }) {
  const { t } = useTranslation()
  const [username, setUsername] = useState('')
  const [code, setCode] = useState('')
  const [message, setMessage] = useState(t('ui.recoveryInstruction'))
  const [busy, setBusy] = useState(false)
  async function recover() {
    setBusy(true)
    try {
      const response = await api.post('/auth/recovery', { username, code })
      const credential = await startRegistration({ optionsJSON: response.data.options })
      const verified = await api.post('/auth/passkey/register/verify', { user_id: response.data.user_id, credential })
      setMessage(verified.data.recovery_code ? `${i18n.t('ui.newPasskeyRecovery')}: ${verified.data.recovery_code}` : localizeRuntimeMessage('New passkey registered. Sign in with it to create a session.'))
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <div className="app-shell"><header className="topbar"><a className="brand" href="/login" onClick={(event) => { event.preventDefault(); onBack() }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><span className="demo-chip"><span className="pulse-dot" /> {t('ui.accountRecovery')}</span></header><main className="recovery-layout"><div className="eyebrow"><span className="eyebrow-line" /> {t('ui.recoveryNoSession')}</div><h1>{t('ui.proveAccount')}</h1><p className="hero-copy">{t('ui.recoveryInstruction')}</p><section className="auth-card recovery-card"><label htmlFor="recoveryUser">{t('ui.usernameEmail')}</label><input id="recoveryUser" value={username} onChange={(event) => setUsername(event.target.value)} autoComplete="username" /><label htmlFor="recoveryCode">{t('ui.recoveryCode')}</label><input id="recoveryCode" value={code} onChange={(event) => setCode(event.target.value)} autoComplete="off" /><button className="primary-button" onClick={() => void recover()} disabled={busy || !username || !code}>{busy ? t('ui.pleaseWait') : t('ui.verifyCreatePasskey')}<span>↗</span></button><div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div><button className="back-link" onClick={onBack}>{t('ui.backSignIn')}</button></section></main><footer className="footer"><span>{t('ui.recoveryHashed')}</span><span>{t('ui.passkeyBeforeSignIn')}</span></footer></div>
}

function AdminSetupPanel({ onBack }: { onBack: () => void }) {
  const { t } = useTranslation()
  const [setupToken, setSetupToken] = useState('')
  const [message, setMessage] = useState(t('ui.enterSetupToken'))
  const [busy, setBusy] = useState(false)
  async function setup() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/register/options', { username: 'admin', setup_token: setupToken })
      const credential = await startRegistration({ optionsJSON: options.data })
      const verified = await api.post('/auth/passkey/register/verify', { username: 'admin', credential })
      setMessage(verified.data.recovery_code ? `${t('ui.adminPasskeyRegistered')} ${t('pages.saveRecovery')}: ${verified.data.recovery_code}` : t('ui.adminPasskeySignIn'))
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <div className="app-shell"><header className="topbar"><a className="brand" href="/login" onClick={(event) => { event.preventDefault(); onBack() }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><span className="demo-chip"><span className="pulse-dot" /> {t('ui.enrollAdmin')}</span></header><main className="recovery-layout"><div className="eyebrow"><span className="eyebrow-line" /> {t('ui.oneTimeSetup')}</div><h1>{t('ui.registerAdministrator')}</h1><p className="hero-copy">{t('ui.tokenVerified')}</p><section className="auth-card recovery-card"><label htmlFor="adminSetupToken">{t('ui.setupTokenLabel')}</label><input id="adminSetupToken" type="password" autoComplete="off" value={setupToken} onChange={(event) => setSetupToken(event.target.value)} /><button className="primary-button" onClick={() => void setup()} disabled={busy || !setupToken}>{busy ? t('ui.pleaseWait') : t('ui.registerAdminPasskey')}<span>↗</span></button><div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div><button className="back-link" onClick={onBack}>{t('ui.backSignIn')}</button></section></main><footer className="footer"><span>{t('ui.adminRoleSeed')}</span><span>{t('ui.webauthnRequired')}</span></footer></div>
}

function UserConsole({ path, onNavigate, onSignOut, requiresPasswordSetup, onPasswordSetupComplete }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void>; requiresPasswordSetup: boolean; onPasswordSetupComplete: () => void }) {
  const { t, i18n } = useTranslation()
  const [data, setData] = useState<Record<string, unknown>[]>([])
  const [summary, setSummary] = useState<Record<string, unknown> | null>(null)
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [history, setHistory] = useState<Record<string, unknown>[]>([])
  const [message, setMessage] = useState(t('common.loading'))
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [securityOverview, setSecurityOverview] = useState<Record<string, any> | null>(null)
  const [securityMethodology, setSecurityMethodology] = useState<Record<string, any> | null>(null)
  const [lockdownTarget, setLockdownTarget] = useState<{ id?: string; name?: string } | null>(null)

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage(t('common.loading'))
      try {
        const profileResponse = await api.get(path === '/profile' ? '/profile' : '/auth/me')
        if (alive) setProfile(profileResponse.data)
        if (path === '/notifications') {
          if (alive) setMessage(t('notifications.subtitle'))
        } else if (path === '/dashboard') {
          const summaryResponse = await api.get('/dashboard')
          if (alive) { setSummary(summaryResponse.data); setMessage(t('ui.accountOverview')) }
        } else if (path === '/passkeys') {
          const response = await api.get('/auth/passkeys')
          if (alive) { setData(response.data); setMessage(t('ui.passkeyCount', { count: response.data.length })) }
        } else if (path === '/devices') {
          const response = await api.get('/devices')
          if (alive) { setData(response.data); setMessage(t('ui.deviceCount', { count: response.data.length })) }
        } else if (path === '/sessions') {
          const response = await api.get('/sessions')
          if (alive) { setData(response.data); setMessage(t('ui.sessionCount', { count: response.data.filter((item: Record<string, unknown>) => item.active).length })) }
        } else if (path === '/security-center') {
          const [response, methodology] = await Promise.all([api.get('/security/overview'), api.get('/security/scoring-methodology')])
          if (alive) { setSecurityOverview(response.data); setSecurityMethodology(methodology.data); setMessage(t('pages.securitySignalsLoaded')) }
        } else {
          const [historyResponse, alertResponse] = await Promise.all([api.get('/security/login-history'), api.get('/security/alerts')])
          if (alive) { setHistory(historyResponse.data); setData(alertResponse.data); setMessage(t('ui.recentSignInsAlerts')) }
        }
      } catch (error) {
        if (alive) setMessage(errorMessage(error))
      }
    }
    void load()
    return () => { alive = false }
  }, [path, reload, i18n.language])

  async function addPasskey() {
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/add/options')
      const credential = await startRegistration({ optionsJSON: options.data })
      await api.post('/auth/passkey/add/verify', { user_id: profile?.id, credential })
      setMessage(t('ui.passkeyRegisteredSuccess'))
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
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">{t('pages.console')}</div><h1>{title[path] ?? t('pages.accountDetails')}</h1><p>{profile ? `${t('pages.signedIn')} ${String(profile.display_name)} · ${profile.role === 'admin' ? t('nav.admin') : t('pages.userRoleLabel')}` : t('pages.protections')}</p></div>{path === '/security-center' && <button className="danger-button" onClick={() => setLockdownTarget({ name: t('pages.entireAccount') })}>{t('pages.emergencyLockdown')}</button>}{path === '/passkeys' && <button className="primary-button compact" onClick={() => void addPasskey()} disabled={busy}>{t('pages.addPasskey')}</button>}{path === '/sessions' && <button className="danger-button" onClick={() => void doAction(() => api.post('/sessions/logout-all'), t('pages.logoutAll'))} disabled={busy}>{t('pages.logoutAll')}</button>}</div>
        {requiresPasswordSetup && <div className="password-required-banner" role="alert"><strong>{t('pages.passwordRequired')}</strong><span>{t('pages.passwordRequiredCopy')}</span><button onClick={() => onNavigate('/profile')}>{t('pages.setupNow')}</button></div>}
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        {path === '/dashboard' && summary && <><div className="metric-grid">{[[t('nav.passkeys'), summary.passkeys], [t('nav.devices'), summary.devices], [t('pages.activeSessionsMetric'), summary.active_sessions], [t('ui.unreadAlerts'), summary.unread_alerts]].map(([label, value]) => <div className="metric-card" key={String(label)}><span className="metric-label"><MetricIcon label={String(label)} user />{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}</div><section className="data-card"><div className="data-card-heading">{t('pages.accountDetails')}</div><div className="profile-row"><span>{t('ui.accountUsername')}</span><b>{String(profile?.username ?? '')}</b></div><div className="profile-row"><span>{t('ui.email')}</span><b>{String(profile?.email ?? '')}</b></div><div className="profile-row"><span>{t('ui.accountStatus')}</span><b>{t(`pages.status_${String(profile?.status ?? '').toLowerCase()}`)}</b></div><div className="profile-row"><span>{t('ui.lastLogin')}</span><b>{String(summary.last_successful_login ?? t('ui.noLogin'))}</b></div></section></>}
        {path === '/profile' && profile && <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />}
        {path === '/passkeys' && <DataTable rows={data} columns={['nickname', 'device', 'attachment', 'device_type', 'status', 'created_at', 'last_used_at']} renderActions={(row) => <><button className="table-action" onClick={() => { const nickname = window.prompt(t('pages.passkeyNamePrompt'), String(row.nickname ?? 'Passkey')); if (nickname) void doAction(() => api.patch(`/auth/passkeys/${String(row.id)}`, { nickname }), t('pages.passkeyNameUpdated')) }}>{t('pages.rename')}</button><button className="table-action danger-text" disabled={row.status !== 'active'} onClick={() => void doAction(() => api.delete(`/auth/passkeys/${String(row.id)}`), t('pages.passkeyRevoked'))}>{t('pages.revoke')}</button></>} />}
        {path === '/security-center' && securityOverview && <>
          <div className="metric-grid security-metrics">
            <div className="metric-card"><span>{t('pages.recognizedDevices')}</span><strong>{securityOverview.devices.length}</strong></div>
            <div className="metric-card"><span>{t('pages.activeSessionsMetric')}</span><strong>{securityOverview.active_sessions}</strong></div>
            <div className="metric-card"><span>{t('pages.suspiciousDevices')}</span><strong>{securityOverview.flagged_devices}</strong></div>
            <div className="metric-card"><span>{t('pages.riskAssessmentCount')}</span><strong>{securityOverview.risk_assessment_count}</strong></div>
          </div>
          <section className="data-card user-risk-engine-card">
            <div className="user-risk-engine-heading"><div><div className="data-card-heading">{t('pages.securityRiskEngineTitle')}</div><p>{t('pages.securityRiskEngineCopy')}</p></div><span className="risk-engine-version-badge">{securityMethodology?.risk_engine_v2_config?.version ?? 'risk-v4.1.0'}</span></div>
            {(() => {
              const assessment = securityOverview.recent_risk_assessments?.find((item: Record<string, any>) => item.risk_v2)
              const v2 = assessment?.risk_v2
              const scoreAvailable = v2?.score_available === true
              const score = scoreAvailable && typeof assessment?.score === 'number' ? Math.round(assessment.score) : null
              const scoreMax = Number(v2?.score_max ?? 100)
              const thresholds = securityMethodology?.risk_engine_v2_config?.thresholds ?? { allow_max: 29, step_up_max: 64, block_min: 65 }
              const caps = securityMethodology?.risk_engine_v2_config?.category_caps ?? { AUTHENTICATION: 0, DEVICE: 20, NETWORK: 25, LOCATION: 15, BEHAVIOR: 25, ACCOUNT: 15, SESSION: 0, AI_ANOMALY: 0 }
              return <>
                {assessment && score !== null ? <div className="user-risk-latest">
                  <div className={`user-risk-score-panel risk-${String(assessment.level ?? 'low').toLowerCase()}`}><span>{t('pages.securityLatestScore')}</span><strong>{score}<small> / {scoreMax}</small></strong><div className="user-risk-meter"><span style={{ width: `${Math.max(0, Math.min(100, score / scoreMax * 100))}%` }} /></div><b>{t(`pages.riskLevel_${String(assessment.level ?? 'low').toLowerCase()}`)} · {t(`pages.riskDecision_${String(assessment.decision ?? 'ALLOW').toUpperCase()}`)}</b><small>{new Intl.DateTimeFormat(i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(assessment.created_at))}</small></div>
                  <div className="user-risk-detail">
                    <>
                      <div className="risk-v2-ai-row"><span>{t('pages.securityRiskScore')}</span><strong>{scoreAvailable ? `${score}/${scoreMax}` : t('pages.securityAIScoreUnavailable')}</strong><span>{t('pages.riskV2AiStatus')}</span><strong>{t(`pages.riskAiStatus_${v2.ai_status}`)}</strong></div>
                      <p>{t('pages.riskV2Mode')}: {v2.engine_mode ?? '—'} · {t('pages.riskV2RecommendedAction')}: {t(`pages.riskDecision_${String(v2.recommended_action ?? v2.decision).toUpperCase()}`)} · {t('pages.riskV2EffectiveAction')}: {t(`pages.riskDecision_${String(v2.effective_decision ?? v2.decision).toUpperCase()}`)}</p>
                      {scoreAvailable && <div className="security-risk-categories">{Object.entries(v2.category_scores ?? {}).filter(([category]) => ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'].includes(category.toUpperCase())).map(([category, raw]: [string, any]) => { const detail = v2.evidence_coverage_details?.[category.toUpperCase()]; return <div key={category}><span>{t(`pages.riskCategory_${category.toUpperCase()}`)} · {t(`pages.riskCoverage_${raw.status ?? 'UNKNOWN'}`)}</span><b>{raw.score}/{raw.max_score ?? raw.max ?? caps[category.toUpperCase()] ?? 0}</b>{detail?.code && <small>{t(`pages.riskCoverageDetail_${detail.code}`, { defaultValue: detail.code })}{detail.provider_code ? ` · ${t(`pages.riskCoverageDetail_${detail.provider_code}`, { defaultValue: detail.provider_code })}` : ''}</small>}</div> })}</div>}
                      <section className="security-ai-score">
                        <small>{t(`pages.securityAIScoreSource_${String(v2.ai_score_source ?? 'GEMINI_AI')}`)} · {t('pages.riskV2AiStatus')}: {t(`pages.riskAiStatus_${String(v2.ai_status ?? 'UNAVAILABLE')}`)}</small>
                        {v2.ai_reasoning && <p className="security-ai-reasoning">{v2.ai_reasoning}</p>}
                      </section>
                      {!!Object.keys(v2.signals ?? {}).length && <div className="security-risk-observed"><h3>{t('pages.securityObservedSignals')}</h3><div>{Object.entries(v2.signals).map(([key, value]: [string, any]) => {
                        const labelKey = `pages.securitySignal_${key}`
                        let shown = String(value)
                        if (typeof value === 'boolean') shown = t(value ? 'pages.securitySignalYes' : 'pages.securitySignalNo')
                        else if (key === 'login_hour_utc') shown = `${String(value).padStart(2, '0')}:00 UTC`
                        else if (key === 'challenge_duration_seconds') shown = `${value} ${t('pages.securitySeconds')}`
                        return <div key={key}><span>{t(labelKey, { defaultValue: key.replaceAll('_', ' ') })}</span><b>{shown}</b></div>
                      })}</div></div>}
                      <div className="risk-v2-factors"><h4>{t('pages.riskV2TriggeredRules')}</h4>{v2.factors?.filter((factor: Record<string, any>) => factor.triggered !== false).length ? v2.factors.filter((factor: Record<string, any>) => factor.triggered !== false).map((factor: Record<string, any>, index: number) => <div key={`${factor.rule_id}-${index}`}><strong>{factor.rule_id} · +{factor.points} {t('pages.securityPoints')}{factor.hard_block ? ` · ${t('pages.securityHardBlockLabel')}` : ''}</strong><span>{localizedRiskFactorReason(factor.rule_id, factor.reason)}{factor.suppressed_reason ? ` · ${t('pages.riskV2NotAdded')}: ${factor.suppressed_reason}` : ''}{factor.source ? ` · ${factor.source}` : ''}{factor.confidence != null ? ` · ${Math.round(factor.confidence * 100)}%` : ''}</span></div>) : <p>{t('pages.riskV2NoRules')}</p>}</div>
                      <p className="risk-v2-version">{t('pages.riskV2Version')}: {assessment.config_version}</p>
                    </>
                  </div>
                </div> : assessment ? <div className="security-risk-empty">{t('pages.securityAIScoreUnavailable')} · {t(`pages.riskAiStatus_${String(v2?.ai_status ?? 'UNAVAILABLE')}`)} · {t(`pages.riskDecision_${String(v2?.effective_decision ?? 'BLOCK').toUpperCase()}`)}</div> : <div className="security-risk-empty">{t('pages.securityNoAssessment')}</div>}
                <div className="security-risk-method"><h3>{t('pages.securityScoringRules')}</h3><p>{t('pages.securityScoringRulesCopy')}</p><p><strong>{t('pages.securityHardBlockLabel')}:</strong> {t('pages.riskV2SecurityGateCopy')}</p><div className="security-risk-thresholds"><div><b>0–{thresholds.allow_max}</b><span>{t('pages.securityAllowBand')}</span></div><div><b>{Number(thresholds.allow_max) + 1}–{thresholds.step_up_max}</b><span>{t('pages.securityStepUpBand')}</span></div><div><b>{thresholds.block_min}–{scoreMax}</b><span>{t('pages.securityBlockBand')}</span></div></div><div className="security-risk-caps">{Object.entries(caps).filter(([category]) => ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'].includes(category.toUpperCase())).map(([category, cap]) => <div key={category}><span>{t(`pages.riskCategory_${category.toUpperCase()}`)}</span><b>{t('pages.securityUpTo')} {String(cap)}</b></div>)}</div></div>
              </>
            })()}
            {securityOverview.recent_risk_assessments?.filter((item: Record<string, any>) => item.risk_v2 && item.id !== securityOverview.recent_risk_assessments?.find((entry: Record<string, any>) => entry.risk_v2)?.id).length > 0 && <div className="security-risk-history"><h3>{t('pages.securityRecentAssessments')}</h3>{securityOverview.recent_risk_assessments.filter((item: Record<string, any>) => item.risk_v2 && item.id !== securityOverview.recent_risk_assessments?.find((entry: Record<string, any>) => entry.risk_v2)?.id).slice(0, 5).map((item: Record<string, any>) => <div key={String(item.id)}><span>{new Intl.DateTimeFormat(i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(item.created_at))}</span><b>{item.score_available ? `${Math.round(item.score)} / ${item.risk_v2?.score_max ?? 100}` : t('pages.securityAIScoreUnavailable')}</b><span>{t(`pages.riskLevel_${String(item.level).toLowerCase()}`)}</span><strong>{t(`pages.riskDecision_${String(item.decision).toUpperCase()}`)}</strong></div>)}</div>}
          </section>
          {securityOverview.devices.length === 0 ? <section className="data-card empty-state">{t('pages.noDevices')}</section> : <div className="security-device-grid">{securityOverview.devices.map((device: Record<string, any>) => {
            const latest = device.last_risk
            const statusKey = device.inactive ? 'lifecycle_inactive' : device.needs_review ? 'lifecycle_suspicious' : 'lifecycle_active'
            const dateLocale = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'
            const lastSeen = device.last_seen_at ? new Intl.DateTimeFormat(dateLocale, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(device.last_seen_at)) : '—'
            return <section className="data-card security-device-card" key={String(device.id)}>
              <div className="security-device-heading"><div><h2>{device.name || t('pages.deviceFallback')}</h2><div className="security-device-badges"><span className={`security-state-badge lifecycle-${statusKey.replace('lifecycle_', '')}`}>{t(`pages.${statusKey}`)}</span>{latest && <span className={`security-state-badge risk-${String(latest.level).toLowerCase()}`}>{t(`pages.riskLevel_${String(latest.level).toLowerCase()}`)} · {latest.score_available ? `${latest.score}/${latest.score_max ?? 100}` : t('pages.securityAIScoreUnavailable')}</span>}</div></div></div>
              {device.inactive && <p className="lifecycle-recommendation">{t('pages.inactiveRecommendation')}</p>}
              <div className="security-device-meta"><div><span>{t('pages.osBrowser')}</span><strong>{[device.os, device.browser].filter(Boolean).join(' · ') || '—'}</strong></div><div><span>{t('pages.deviceRecognition')}</span><strong>{t(device.recognized ? 'pages.deviceRecognized' : 'pages.deviceNotRecognized')}</strong></div><div><span>{t('pages.lastSeen')}</span><strong>{lastSeen}</strong></div><div><span>{t('pages.deviceLoginCount')}</span><strong>{device.login_count}</strong></div></div>
              {latest ? <section className="security-device-risk-history-section"><h3>{t('pages.deviceRiskHistory')}</h3><div className="security-device-risk-history">{device.risk_history.slice(0, 5).map((item: Record<string, any>) => <div key={String(item.id)}><span>{new Intl.DateTimeFormat(dateLocale, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(item.created_at))}</span><strong>{item.score_available ? `${item.score}/${item.score_max ?? 100}` : t('pages.securityAIScoreUnavailable')} · {t(`pages.riskDecision_${String(item.decision).toUpperCase()}`)}</strong></div>)}</div></section> : <p className="empty-state">{t('pages.deviceNoRiskYet')}</p>}
              <div className="security-action-row"><button className="table-action" onClick={() => { const name = window.prompt(t('pages.deviceNamePrompt'), device.name || t('pages.deviceFallback')); if (name?.trim()) void doAction(() => api.patch(`/security/devices/${String(device.id)}`, { device_name: name.trim() }), t('pages.deviceRenamed')) }}>{t('pages.renameDevice')}</button><button className="table-action danger-text" onClick={() => setLockdownTarget({ id: device.id, name: device.name || t('pages.deviceFallback') })}>{t('pages.emergencyLockdown')}</button></div>
            </section>
          })}</div>}
          {lockdownTarget && <LockdownModal device={lockdownTarget} onClose={() => setLockdownTarget(null)} onComplete={(reauth) => { setLockdownTarget(null); if (reauth) { sessionStorage.removeItem('session_token'); sessionStorage.removeItem('session_id'); window.location.href = '/login' } else setReload(value => value + 1) }} />}
        </>}
        {path === '/sessions' && <DataTable rows={data} columns={['ip_address', 'user_agent', 'risk_level', 'step_up_completed', 'created_at', 'last_active_at', 'expires_at', 'active', 'current']} renderActions={(row) => <button className="table-action danger-text" disabled={!row.active} onClick={() => void doAction(() => api.delete(`/sessions/${String(row.id)}`), t('ui.sessionRevoked'))}>{t('pages.revoke')}</button>} />}
        {(path === '/security' || path === '/alerts') && <><section className="data-card"><div className="data-card-heading">{t('ui.loginHistory')}</div><DataTable rows={history} columns={['created_at', 'ip_address', 'city', 'method', 'status', 'score', 'risk_level', 'decision', 'is_simulated']} userLoginHistory /></section><section className="data-card"><div className="data-card-heading">{t('ui.securityAlerts')}</div><DataTable rows={data} columns={['type', 'severity', 'message', 'created_at', 'is_read']} renderActions={(row) => row.is_read ? null : <button className="table-action" onClick={() => void doAction(() => api.patch(`/security/alerts/${String(row.id)}/read`), t('ui.alertRead'))}>{t('ui.markRead')}</button>} /></section></>}
      </main></div>
    <footer className="footer"><span>{t('pages.footerPrivacy')}</span><span>{t('pages.footerSession')}</span></footer>
  </div>
}

function RiskEngineV2PolicyForm({ policy, busy, onSave }: { policy: Record<string, any>; busy: boolean; onSave: (config: Record<string, unknown>) => void }) {
  const { t } = useTranslation()
  const base = policy.risk_engine_v2_config ?? {}
  const catalog = policy.risk_engine_v2_rule_catalog ?? {}
  const [form, setForm] = useState<Record<string, any>>(base)
  useEffect(() => { setForm(policy.risk_engine_v2_config ?? {}) }, [policy])
  if (!form.rules || !form.category_caps || !form.thresholds) return null
  const updateRule = (id: string, field: 'enabled' | 'points', value: boolean | number) => setForm((current) => ({ ...current, rules: { ...current.rules, [id]: { ...current.rules[id], [field]: value } } }))
  const rules = Object.entries(form.rules) as [string, { enabled: boolean; points: number }][]
  const ruleDescription = (id: string, english: string) => {
    if (i18n.language !== 'vi') return english
    const vi: Record<string, string> = {
      AUTH_001: 'Xác minh Passkey thành công.', AUTH_002: 'Chữ ký FIDO không hợp lệ; chặn đăng nhập.', AUTH_003: 'Thử thách FIDO hết hạn; chặn đăng nhập.', AUTH_004: 'Phát hiện phát lại thử thách; chặn đăng nhập.', AUTH_005: 'Không tìm thấy thông tin Passkey; chặn đăng nhập.', AUTH_006: 'Passkey đã bị thu hồi; chặn đăng nhập.', AUTH_007: 'Tài khoản bị khóa hoặc vô hiệu hóa.', HR_IP_BLACKLIST_NEW_LOCATION: 'Luật kết hợp cũ đã được thay bằng chặn cứng khi IP được xác nhận nằm trong danh sách đen.',
      DEVICE_001: 'Thiết bị đã có lịch sử trong tài khoản.', DEVICE_002: 'Thiết bị chưa có trong lịch sử tài khoản.', DEVICE_003: 'Dấu hiệu thiết bị thay đổi nhẹ.', DEVICE_004: 'Trình duyệt hoặc hệ điều hành chưa quen thuộc.', DEVICE_005: 'Có dữ liệu xác nhận thiết bị từng bị lạm dụng.', DEVICE_006: 'Luật danh sách chặn thiết bị cũ đã ngừng dùng trong V4.', DEVICE_007: 'Phát hiện dấu hiệu bot hoặc tự động hóa.',
      NETWORK_001: 'Địa chỉ mạng từng được ghi nhận.', NETWORK_002: 'Địa chỉ mạng mới so với lịch sử thiết bị.', NETWORK_003: 'Nhà cung cấp tích hợp báo VPN hoặc proxy.', NETWORK_004: 'Nhà cung cấp tích hợp báo uy tín IP thấp.', NETWORK_005: 'Nguồn tình báo xác nhận IP nguy hiểm.', NETWORK_006: 'Tốc độ đăng nhập thất bại từ IP cao.', NETWORK_007: 'IP nằm trong danh sách đen; chặn cứng.', NETWORK_008: 'Nhiều tài khoản đăng nhập từ cùng IP trong cửa sổ thời gian.',
      LOCATION_001: 'Vị trí đã từng được ghi nhận.', LOCATION_002: 'Dữ liệu vị trí đã xác minh cho thấy vị trí mới.', LOCATION_003: 'Dữ liệu đã xác minh cho thấy quốc gia mới.', LOCATION_004: 'Lịch sử và thời gian xác minh di chuyển bất khả thi.',
      BEHAVIOR_001: 'Hành vi đăng nhập nằm trong mức quan sát thông thường.', BEHAVIOR_002: 'Tần suất đăng nhập khác thường.', BEHAVIOR_003: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_004: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_005: 'Có ít nhất 3 lần đăng nhập thất bại trong cửa sổ cấu hình.', BEHAVIOR_007: 'Nhiều tài khoản có lần đăng nhập thất bại gần đây từ cùng IP; chỉ chấm một lần, không cộng trùng với NETWORK_008.', ACCOUNT_001: 'Tín hiệu rò rỉ thông tin xác thực (chỉ tham khảo).', ACCOUNT_002: 'Tài khoản vừa khôi phục trong 24 giờ qua.',
      SESSION_001: 'Ngữ cảnh phiên bình thường.', SESSION_002: 'Luật phiên cũ đã ngừng chấm điểm trong V4.', SESSION_003: 'Luật phát lại phiên cũ đã chuyển khỏi Risk Engine V4.', SESSION_004: 'Luật sửa đổi phiên cũ đã chuyển khỏi Risk Engine V4.', AI_ANOMALY: 'Gemini chỉ giải thích kết quả đã lưu; không cộng điểm và không đổi quyết định.'
    }
    return vi[id] ?? english
  }
  return <section className="data-card policy-editor risk-v2-policy-editor">
    <div className="policy-editor-heading"><div><div className="data-card-heading">{t('pages.riskV2RulesHeading')}</div><p>{t('pages.riskV2RulesDescription')}</p></div><span className="policy-version">{String(form.version)}</span></div>
    <form onSubmit={(event) => { event.preventDefault(); onSave(form) }}>
      <fieldset className="policy-section"><legend>{t('pages.riskV2Thresholds')}</legend><div className="policy-grid">
        <div className="policy-readonly"><span>{t('pages.securityAllowBand')}</span><strong>0–29</strong></div>
        <div className="policy-readonly"><span>{t('pages.securityStepUpBand')}</span><strong>30–64</strong></div>
        <div className="policy-readonly"><span>{t('pages.securityBlockBand')}</span><strong>65–100</strong></div>
      </div><p className="policy-total" role="status">{t('pages.riskV2Ranges')}</p></fieldset>
      <fieldset className="policy-section"><legend>{t('pages.riskV2AiConfig')}</legend><div className="policy-grid">
        <div className="policy-readonly"><span>{t('pages.securityRiskScore')}</span><strong>{t('pages.riskV2FixedRuleScoring')}</strong></div>
        <div className="policy-readonly"><span>{t('pages.riskV2AiPoints')}</span><strong>{Number(form.ai_max_points ?? 100)}</strong></div>
        <div className="policy-readonly"><span>{t('pages.riskV2Mode')}</span><strong>OBSERVE</strong></div>
        <label>{t('pages.riskV2AiTimeout')}<input type="number" min="1" max="10" value={form.ai_timeout_seconds} onChange={(event) => setForm((current) => ({ ...current, ai_timeout_seconds: Number(event.target.value) }))} /></label>
        <label>{t('pages.riskV2VelocityWindow')}<input type="number" min="60" max="86400" step="60" value={form.velocity_window_seconds} onChange={(event) => setForm((current) => ({ ...current, velocity_window_seconds: Number(event.target.value) }))} /></label>
        <label>{t('pages.riskV2NetworkFailedThreshold')}<input type="number" min="1" max="1000" value={form.network_failed_threshold} onChange={(event) => setForm((current) => ({ ...current, network_failed_threshold: Number(event.target.value) }))} /></label>
      </div><p className="policy-total">{t('pages.riskV2ExplanationFailureNote')}</p></fieldset>
      <fieldset className="policy-section"><legend>{t('pages.riskV2Caps')}</legend><div className="policy-grid">
        {Object.entries(form.category_caps).filter(([category]) => ['DEVICE', 'NETWORK', 'LOCATION', 'BEHAVIOR', 'ACCOUNT'].includes(category)).map(([category, value]) => <div className="policy-readonly" key={category}><span>{t(`pages.riskCategory_${category}`)} · {t('pages.riskV2CategoryCap')}</span><strong>{Number(value)}</strong></div>)}
      </div></fieldset>
      <fieldset className="policy-section"><legend>{t('pages.riskV2RuleCatalog')}</legend><div className="risk-v2-rule-list">{rules.filter(([ruleId]) => Boolean(catalog[ruleId]?.fixed || catalog[ruleId]?.hard_block)).map(([ruleId, rule]) => { const definition = catalog[ruleId] ?? {}; return <div className="risk-v2-rule-row" key={ruleId}><label className="risk-v2-rule-enable"><input type="checkbox" checked={Boolean(rule.enabled)} disabled={Boolean(definition.hard_block) || Boolean(definition.fixed)} onChange={(event) => updateRule(ruleId, 'enabled', event.target.checked)} /><span><strong>{ruleId}</strong><small>{t(`pages.riskCategory_${definition.category ?? 'BEHAVIOR'}`)} · {Number(rule.points)} {t('pages.riskV2Points')}{definition.hard_block ? ` · ${t('pages.riskV2HardBlock')}` : ''} · {ruleDescription(ruleId, definition.description ?? '')}</small></span></label><label className="risk-v2-rule-points">{t('pages.riskV2Points')}<input type="number" min="0" max={Number(form.category_caps[definition.category] ?? 20)} value={Number(rule.points)} onChange={(event) => updateRule(ruleId, 'points', Number(event.target.value))} disabled={Boolean(definition.hard_block) || Boolean(definition.fixed) || ruleId === 'AI_ANOMALY'} /></label></div> })}</div></fieldset>
      <div className="policy-actions"><button className="primary-button compact" type="submit" disabled={busy}>{busy ? t('pages.savingPolicy') : t('pages.savePolicy')}</button></div>
    </form>
  </section>
}

function LockdownModal({ device, onClose, onComplete }: { device: { id?: string; name?: string }; onClose: () => void; onComplete: (reauthenticationRequired: boolean) => void }) {
  const { t } = useTranslation()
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
  return <div className="success-overlay lockdown-overlay"><section className="success-dialog lockdown-dialog" role="dialog" aria-modal="true" aria-labelledby="lockdown-title"><button className="lockdown-close" type="button" aria-label={t('pages.close')} onClick={onClose}>×</button><div className="section-kicker">{t('pages.lockdownKicker')}</div><h2 id="lockdown-title">{t('pages.lockdownTitle')}</h2><p>{t('pages.lockdownDescription')}</p><form onSubmit={(event) => void submit(event)}><label><span>{t('pages.lockdownScope')}</span><select value={scope} onChange={(event) => setScope(event.target.value as 'device' | 'account')}><option value="device" disabled={!device.id}>{device.id ? t('pages.lockdownDevice', { name: device.name ?? device.id }) : t('pages.lockdownDeviceUnavailable')}</option><option value="account">{t('pages.lockdownAllAccount')}</option></select></label><label><span>{t('pages.lockdownReason')}</span><textarea value={reason} onChange={(event) => setReason(event.target.value)} minLength={5} maxLength={300} required placeholder={t('pages.lockdownReasonPlaceholder')} /></label><label><span>{t('pages.lockdownConfirmLabel')}</span><input value={confirmation} onChange={(event) => setConfirmation(event.target.value)} autoComplete="off" required /></label>{error && <div className="status-line" role="alert">{error}</div>}<div className="lockdown-actions"><button type="button" className="quiet-button" onClick={onClose} disabled={busy}>{t('pages.cancel')}</button><button type="submit" className="danger-button" disabled={busy || confirmation !== 'LOCK DOWN' || reason.trim().length < 5}>{busy ? t('pages.revokingAccess') : t('pages.revokeSessionsPasskeys')}</button></div></form></section></div>
}
function SuccessDialog({ message, onClose }: { message: string; onClose: () => void }) {
  return <div className="success-overlay"><section className="success-dialog" role="dialog" aria-modal="true" aria-labelledby="success-title"><h2 id="success-title">Thành công</h2><p>{message}</p><button className="primary-button compact" autoFocus onClick={onClose}>Tiếp tục</button></section></div>
}

function ProfileEditor({ profile, requiresPasswordSetup, onPasswordSetupComplete }: { profile: Record<string, unknown>; requiresPasswordSetup: boolean; onPasswordSetupComplete: () => void }) {
  const { t } = useTranslation()
  const apiBaseUrl = (api.defaults.baseURL ?? '').replace(/\/$/, '')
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
    try { await api.patch('/profile', { ...form, birth_date: form.birth_date || null, contact_email: form.contact_email || null, gender: form.gender || null, country: form.country || null, city: form.city || null, bio: form.bio || null, phone: form.phone || null }); setMessage(t('pages.profileSaved')) }
    catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  async function upload(file?: File) {
    if (!file) return
    const objectUrl = URL.createObjectURL(file); setPreview(objectUrl); setBusy(true)
    try { const body = new FormData(); body.append('file', file); await api.post('/profile/avatar', body); setMessage(t('pages.avatarUploaded')) }
    catch (error) { URL.revokeObjectURL(objectUrl); setPreview(''); setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  async function changePassword(event: React.FormEvent) {
    event.preventDefault(); setBusy(true)
    try {
      const response = await api.post('/auth/password/change', { current_password: currentPassword || undefined, new_password: newPassword, confirm_password: newPasswordConfirm })
      setCurrentPassword(''); setNewPassword(''); setNewPasswordConfirm(''); setMessage(response.data.password_was_set ? t('pages.passwordSetSuccess') : t('pages.passwordChangedSuccess'))
      if (response.data.password_was_set) setSecurityOpen(false)
      if (!response.data.requires_password_setup) onPasswordSetupComplete()
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }
  return <section className="data-card profile-card">
    <div className="data-card-heading">{t('pages.profile')}</div>
    <div role="status" className="status-line">{message || t('pages.profileCopy')}</div>
    <form className="profile-form" onSubmit={(event) => void save(event)}>
      <div className="profile-avatar-row">
        {(preview || profile.avatar_url) ? <img className="avatar-preview" src={preview || `${apiBaseUrl}${String(profile.avatar_url)}`} alt={t('pages.avatar')} /> : <div className="avatar-preview" aria-label={t('pages.noAvatar')} />}
        <label>{t('pages.avatar')}<input type="file" accept="image/jpeg,image/png,image/webp" onChange={(event) => void upload(event.target.files?.[0])} /></label>
      </div>
      <fieldset className="profile-group"><legend>{t('pages.personalInfo')}</legend>
        <label>{t('pages.displayName')}<input value={form.display_name} maxLength={100} onChange={(event) => setForm({ ...form, display_name: event.target.value })} required /></label>
        <label>{t('pages.birthDate')}<input type="date" value={form.birth_date} onChange={(event) => setForm({ ...form, birth_date: event.target.value })} /></label>
        <label>{t('pages.gender')}<select value={form.gender} onChange={(event) => setForm({ ...form, gender: event.target.value })}><option value="">{t('pages.unselected')}</option><option value="female">{t('pages.female')}</option><option value="male">{t('pages.male')}</option><option value="non_binary">{t('pages.nonBinary')}</option><option value="prefer_not_to_say">{t('pages.preferNot')}</option></select></label>
        <label className="profile-wide">{t('pages.bio')}<textarea value={form.bio} maxLength={500} onChange={(event) => setForm({ ...form, bio: event.target.value })} /></label>
        <span>{t('pages.age')}: {String(profile.age ?? t('pages.notProvided'))}</span>
      </fieldset>
      <fieldset className="profile-group"><legend>{t('pages.contactInfo')}</legend>
        <label>{t('pages.loginEmail')}<input value={String(profile.email ?? '')} disabled /></label>
        <label>{t('pages.contactEmail')}<input type="email" value={form.contact_email} onChange={(event) => setForm({ ...form, contact_email: event.target.value })} /></label>
        <label>{t('pages.phone')}<input type="tel" value={form.phone} maxLength={32} onChange={(event) => setForm({ ...form, phone: event.target.value })} /></label>
        <label>{t('pages.country')}<input value={form.country} maxLength={100} onChange={(event) => setForm({ ...form, country: event.target.value })} /></label>
        <label>{t('pages.city')}<input value={form.city} maxLength={100} onChange={(event) => setForm({ ...form, city: event.target.value })} /></label>
      </fieldset>
      <button className="primary-button compact profile-save" disabled={busy}>{t('pages.saveProfile')}</button>
    </form>
    <details id="security" className="security-accordion" open={securityOpen} onToggle={(event) => { const open = (event.currentTarget as HTMLDetailsElement).open; if (requiresPasswordSetup && !open) setSecurityOpen(true); else setSecurityOpen(open) }}>
      <summary>{requiresPasswordSetup ? t('pages.requiredPassword') : t('pages.securityChangePassword')}</summary>
      {requiresPasswordSetup && <p className="security-required-copy">{t('pages.mustSetPassword')}</p>}
      <form className="profile-form password-form" onSubmit={(event) => void changePassword(event)}>
        {!requiresPasswordSetup && <label>{t('pages.currentPassword')}<input type="password" autoComplete="current-password" value={currentPassword} onChange={(event) => setCurrentPassword(event.target.value)} required /></label>}
        <p className="password-hint">{t('pages.passwordRule')}</p>
        <label>{t('pages.newPassword')}<input type="password" autoComplete="new-password" minLength={12} maxLength={128} value={newPassword} onChange={(event) => setNewPassword(event.target.value)} required /></label>
        <label>{t('pages.confirmNewPassword')}<input type="password" autoComplete="new-password" minLength={12} maxLength={128} value={newPasswordConfirm} onChange={(event) => setNewPasswordConfirm(event.target.value)} aria-invalid={Boolean(newPasswordConfirm && newPassword !== newPasswordConfirm)} required /></label>
        {newPasswordConfirm && newPassword !== newPasswordConfirm && <p className="password-hint invalid" role="alert">{t('pages.passwordsDoNotMatch')}</p>}
        <button className="primary-button compact profile-save" disabled={busy || newPassword !== newPasswordConfirm}>{busy ? t('pages.savingPolicy') : requiresPasswordSetup ? t('pages.setPassword') : t('pages.updatePassword')}</button>
      </form>
    </details>
    {googleAvailable && <button className="recovery-link" disabled={Boolean(profile.google_linked)} onClick={() => { window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/link/start` }}>{profile.google_linked ? t('pages.linked') : t('pages.linkGoogle')}</button>}
  </section>
}

function DataTable({ rows, columns, renderActions, compact = false, variant = 'default', userLoginHistory = false }: { rows: Record<string, unknown>[]; columns: string[]; renderActions?: (row: Record<string, unknown>) => React.ReactNode; compact?: boolean; variant?: 'default' | 'users'; userLoginHistory?: boolean }) {
  const { t, i18n: language } = useTranslation()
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
    if (['status', 'decision', 'active', 'is_read', 'recognized', 'step_up_completed'].includes(column)) return `table-badge ${['success','active','allow','true','verified','read'].includes(normalized) ? 'positive' : ['failed','blocked','deny','false','locked','critical'].includes(normalized) ? 'negative' : ['pending','step_up','step_up_required','warning'].includes(normalized) ? 'warning' : 'neutral'}`
    return ''
  }
  const formatCell = (column: string, value: unknown, row: Record<string, unknown>) => {
    if (value == null || value === '') return '—'
    if (column === 'location_score' && typeof value === 'number') return `${value} / 15`
    if (column === 'score' && row.score_available !== true) return t('pages.securityAIScoreUnavailable')
    if (typeof value === 'object') return <details className="table-object-details"><summary>{t('pages.viewDetails')}</summary><pre>{JSON.stringify(value, null, 2)}</pre></details>
    if (compact && ['created_at','last_seen_at','last_active_at'].includes(column) && typeof value === 'string') { const date = new Date(value); if (!Number.isNaN(date.getTime())) return <time dateTime={date.toISOString()}>{new Intl.DateTimeFormat(language.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US',{month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'}).format(date)}</time> }
    const rendered = column === 'score' && typeof value === 'number' ? `${Math.round(value)} / ${String(row.score_max ?? 100)}` : displayValue(value)
    const normalizedUserLoginStatus = userLoginHistory && column === 'status' ? String(value).toLowerCase().replaceAll('-', '_').replaceAll(' ', '_') : ''
    const userLoginStatusBadge = normalizedUserLoginStatus === 'success' || normalizedUserLoginStatus === 'failed'
    const badge = compact || (variant === 'users' && column === 'status') || userLoginStatusBadge ? statusClass(column, value) : ''
    return badge ? <span className={badge}>{rendered}</span> : rendered
  }
  return <div className={`table-scroll${compact ? ' table-scroll-compact' : ''}${variant === 'users' ? ' users-table' : ''}`}>{compact && <div className="table-compact-meta"><span>{t('ui.recentRecords')}</span><span>{rows.length} {t('pages.shownRecords')}</span></div>}<table><thead><tr>{columns.map((column) => <th key={column}>{i18n.exists(`pages.column_${column}`) ? t(`pages.column_${column}`) : column.replaceAll('_', ' ')}</th>)}{renderActions && <th>{t('pages.tableActions')}</th>}</tr></thead><tbody>{rows.map((row, index) => <tr key={String(row.id ?? index)}>{columns.map((column) => <td key={column} className={`${compact && ['created_at','last_seen_at','last_active_at'].includes(column) ? 'table-date-cell ' : ''}${variant === 'users' && column === 'username' ? 'users-table-username' : ''}${variant === 'users' && column === 'email' ? 'users-table-email' : ''}`}>{formatCell(column,row[column],row)}</td>)}{renderActions && <td className="actions-cell">{renderActions(row)}</td>}</tr>)}</tbody></table></div>
}

function LocationRiskAdminPanel({ report }: { report: Record<string, any> | null }) {
  const { t } = useTranslation()
  if (!report) return null
  const database = report.geoip_database ?? {}
  const evaluations = Array.isArray(report.recent_evaluations) ? report.recent_evaluations as Record<string, any>[] : []
  const trusted = Array.isArray(report.trusted_locations) ? report.trusted_locations as Record<string, any>[] : []
  const localizedEvaluations = evaluations.map((item) => ({
    ...item,
    state: t(`pages.locationState_${String(item.state ?? 'UNKNOWN')}`),
    evidence_status: t(`pages.riskCoverage_${String(item.evidence_status ?? 'UNKNOWN')}`),
    baseline_update_status: t(`pages.locationBaseline_${String(item.baseline_update_status ?? 'NOT_UPDATED')}`, { defaultValue: String(item.baseline_update_status ?? 'NOT_UPDATED') }),
    proposed_decision: t(`pages.riskDecision_${String(item.proposed_decision ?? 'ALLOW')}`),
    actual_decision: t(`pages.riskDecision_${String(item.actual_decision ?? 'ALLOW')}`),
  }))
  const providerState = String(database.status ?? 'UNAVAILABLE')
  return <section className="data-card location-admin-panel">
    <div className="data-card-heading">{t('pages.locationAdminTitle')}</div>
    <p>{t('pages.locationAdminCopy')}</p>
    <div className="location-admin-summary">
      <div><span>{t('pages.locationProvider')}</span><strong>{String(report.provider ?? 'maxmind-mmdb')}</strong></div>
      <div><span>{t('pages.locationDatabase')}</span><strong>{t(`pages.riskCoverage_${providerState}`, { defaultValue: providerState })}</strong></div>
      <div><span>{t('pages.locationPolicy')}</span><strong>{t('pages.locationBinaryPolicy')} · 0–15</strong></div>
      <div><span>{t('pages.locationReason')}</span><strong>{database.reason ? t(`pages.riskCoverageDetail_${database.reason}`, { defaultValue: String(database.reason) }) : t('pages.locationDbReady')}</strong></div>
    </div>
    <h3>{t('pages.locationTrustedHistory')}</h3>
    {trusted.length ? <DataTable rows={trusted} columns={['username', 'display_label', 'first_seen_at', 'last_seen_at']} compact /> : <p className="empty-state">{t('pages.locationNoTrustedHistory')}</p>}
    <h3>{t('pages.locationRecentEvidence')}</h3>
    {evaluations.length ? <DataTable rows={localizedEvaluations} columns={['username', 'state', 'display_label', 'location_score', 'evidence_status', 'baseline_update_status', 'proposed_decision', 'actual_decision', 'lookup_timestamp']} compact /> : <p className="empty-state">{t('pages.locationNoEvaluations')}</p>}
  </section>
}

function AdminConsole({ path, onNavigate, onSignOut, requiresPasswordSetup, onPasswordSetupComplete }: { path: string; onNavigate: (path: string) => void; onSignOut: () => Promise<void>; requiresPasswordSetup: boolean; onPasswordSetupComplete: () => void }) {
  const { t, i18n } = useTranslation()
  const [rows, setRows] = useState<Record<string, unknown>[]>([])
  const [profile, setProfile] = useState<Record<string, unknown> | null>(null)
  const [dashboard, setDashboard] = useState<Record<string, unknown> | null>(null)
  const [message, setMessage] = useState(t('pages.loadingAdmin'))
  const [busy, setBusy] = useState(false)
  const [reload, setReload] = useState(0)
  const [search, setSearch] = useState('')
  
  const [selectedRiskLevel, setSelectedRiskLevel] = useState<'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL' | null>(null)
  const [riskAssessments, setRiskAssessments] = useState<Record<string, unknown>[]>([])
  const [riskDetailsLoading, setRiskDetailsLoading] = useState(false)
  const [riskDetailsError, setRiskDetailsError] = useState('')
  const [riskChatInput, setRiskChatInput] = useState('')
  const [riskChatMessages, setRiskChatMessages] = useState<{ role: 'user' | 'assistant'; text: string }[]>([])
  const [policyHistory, setPolicyHistory] = useState<Record<string, unknown>[]>([])
  const [locationReport, setLocationReport] = useState<Record<string, any> | null>(null)
  
  const names: Record<string, string> = {
    '/admin/notifications': t('notifications.title'),
    '/admin/profile': t('nav.profile'),
    '/admin/passkeys': t('nav.passkeys'),
    '/admin/dashboard': t('pages.monitoring'), 
    '/admin/users': t('pages.userManagement'), 
    '/admin/risk-policies': t('nav.loginProtection'),
    '/admin/security-policies': t('nav.riskEngineV2'),
    '/admin/audit-logs': t('pages.auditLogs'), 
    '/admin/feedback': t('pages.riskFeedback'), 
    '/admin/ai-models': t('pages.modelMetadata') 
  }

  useEffect(() => {
    let alive = true
    async function load() {
      setMessage(t('pages.loadingAdmin'))
      try {
        const profile = await api.get('/auth/me')
        if (profile.data.role !== 'admin') throw new Error(t('ui.adminAccessRequired'))
        if (alive) setProfile(profile.data)
        if (path === '/admin/profile') {
          const response = await api.get('/profile')
          if (alive) { setProfile(response.data); setMessage(t('pages.profileCopy')) }
        } else if (path === '/admin/passkeys') {
          const response = await api.get('/auth/passkeys')
          if (alive) { setRows(response.data); setMessage(t('ui.passkeyOnAdmin', { count: response.data.length })) }
        } else if (path === '/admin/dashboard') {
          const response = await api.get('/admin/dashboard')
          if (alive) { setDashboard(response.data); setMessage(t('ui.liveDatabase')) }
        } else if (path === '/admin/notifications') {
          if (alive) setMessage(t('notifications.subtitle'))
        } else if (path === '/admin/users') {
          const response = await api.get('/admin/users', { params: { search: search || undefined } })
          if (alive) { setRows(response.data); setMessage(t('ui.usersShown', { count: response.data.length })) }
        } else if (path === '/admin/security-policies') {
          const [policyResponse, historyResponse, locationResponse] = await Promise.all([api.get('/admin/risk-engine-v2/config'), api.get('/admin/risk-engine-v2/history'), api.get('/admin/risk-engine-v3/location')])
          if (alive) { setRows([{ ...policyResponse.data.policy, risk_engine_v2_config: policyResponse.data.config, risk_engine_v2_rule_catalog: policyResponse.data.rule_catalog }]); setPolicyHistory(historyResponse.data.items); setLocationReport(locationResponse.data); setMessage(t('pages.policyLive')) }
        } else {
          const endpoint = path === '/admin/risk-policies' ? '/admin/risk-policies' : path === '/admin/audit-logs' ? '/admin/audit-logs' : path === '/admin/feedback' ? '/admin/risk-assessments' : '/admin/ai-models'
          const response = await api.get(endpoint)
          if (alive) { setRows(response.data); setMessage(t('ui.recordsShown', { count: response.data.length })) }
        }
      } catch (error) { if (alive) setMessage(errorMessage(error)) }
    }
    void load()
    return () => { alive = false }
  }, [path, reload, search, i18n.language])

  async function action(operation: () => Promise<unknown>, success: string) {
    setBusy(true)
    try { await operation(); setMessage(success); setReload((value) => value + 1) }
    catch (error) { setMessage(errorMessage(error)) }
    finally { setBusy(false) }
  }

  async function showRiskAssessments(level: 'LOW' | 'GUARDED' | 'HIGH' | 'CRITICAL') {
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
    const contextQuestion = `${i18n.language === 'vi' ? 'Hãy trả lời hoàn toàn bằng tiếng Việt. Chỉ sử dụng ngữ cảnh tài khoản đã xác thực của tôi. Không suy đoán dữ liệu của tài khoản khác hoặc nhóm rủi ro được chọn. Câu hỏi: ' : `Answer using only my own authenticated account context. Do not infer data about other accounts or the selected ${selectedRiskLevel} risk group. User question: `}${question}`
    setRiskChatMessages((messages) => [...messages, { role: 'user', text: question }])
    setRiskChatInput('')
    setRiskDetailsLoading(true)
    try {
      const response = await api.post<{ answer: string }>('/risk/chat', { question: contextQuestion, history: history.map((message) => ({ role: message.role, content: message.text })) })
      setRiskChatMessages((messages) => [...messages, { role: 'assistant', text: response.data.answer }])
    } catch (error) {
      setRiskChatMessages((messages) => [...messages, { role: 'assistant', text: `${i18n.language === 'vi' ? 'Trợ lý hiện không khả dụng: ' : 'Copilot unavailable: '}${errorMessage(error)}` }])
    } finally { setRiskDetailsLoading(false) }
  }

  async function createModel() {
    const name = window.prompt(t('ui.modelName'), t('ui.newModel'))
    if (!name) return
    const version = window.prompt(t('ui.version'), '1.0')
    if (!version) return
    void action(() => api.post('/admin/ai-models', { name, version, algorithm: 'external-service', artifact_path: 'metadata-only', feature_schema: {}, status: 'training' }), t('ui.modelMetadataOnly'))
  }

  async function addAdminPasskey() {
    const environmentError = !window.isSecureContext
      ? t('ui.passkeysRequireHttps')
      : !('PublicKeyCredential' in window) ? t('ui.browserNoWebauthn') : null
    if (environmentError) { setMessage(environmentError); return }
    setBusy(true)
    try {
      const options = await api.post('/auth/passkey/add/options')
      const credential = await startRegistration({ optionsJSON: options.data })
      await api.post('/auth/passkey/add/verify', { user_id: profile?.id, credential })
      setMessage(t('ui.newAdminPasskeySuccess'))
      setReload((value) => value + 1)
    } catch (error) { setMessage(errorMessage(error)) } finally { setBusy(false) }
  }

  async function adminAction(operation: () => Promise<unknown>, success: string) {
    setBusy(true)
    try { await operation(); setMessage(success); setReload((value) => value + 1) }
    catch (error) { setMessage(errorMessage(error)) }
    finally { setBusy(false) }
  }

  const nav = [['/admin/dashboard', t('nav.dashboard')], ['/admin/notifications', t('notifications.title')], ['/admin/users', t('nav.users')], ['/admin/risk-policies', t('nav.loginProtection')], ['/admin/security-policies', t('nav.riskEngineV2')], ['/admin/audit-logs', t('nav.audit')], ['/admin/feedback', t('nav.feedback')], ['/admin/ai-models', t('nav.models')], ['/admin/profile', t('nav.profile')], ['/admin/passkeys', t('nav.passkeys')]] as const
  names['/admin/notifications'] = t('notifications.title')
  const riskCounts = dashboard?.risk_distribution as Record<string, unknown> | undefined
  const userCounts = dashboard?.users as Record<string, unknown> | undefined
  const recent = dashboard?.recent_logins as Record<string, unknown>[] | undefined
  const alerts = dashboard?.recent_alerts as Record<string, unknown>[] | undefined

  return <div className="app-shell console-shell admin-console-shell"><header className="topbar"><a className="brand" href="/admin/dashboard" onClick={(event) => { event.preventDefault(); onNavigate('/admin/dashboard') }}><span className="brand-mark">F</span><span>FIDO<span className="brand-muted">GUARD</span></span></a><div className="topbar-right"><HeaderRiskBadge riskData={readLoginRiskData()} /><NotificationBell admin onNavigate={onNavigate} /><LanguageSwitcher /><ThemeSwitcher /><span className="demo-chip"><span className="pulse-dot" /> ADMIN · GEMINI AI</span><button className="quiet-button" onClick={() => void onSignOut()}>{t('common.signOut')}</button></div></header>
    <div className="console-layout"><aside className="console-nav"><div className="section-kicker">{t('nav.admin')}</div>{nav.map(([href, label]) => <button key={href} title={label} aria-label={label} className={path === href ? 'active' : ''} onClick={() => onNavigate(href)}>{label}</button>)}</aside>
      <main className="console-content"><div className="console-heading"><div><div className="section-kicker">{t('pages.adminRole')}</div><h1>{names[path] ?? t('nav.admin')}</h1><p>{t('pages.adminCopy')}</p></div>{path === '/admin/ai-models' && <button className="primary-button compact" onClick={() => void createModel()} disabled={busy}>{t('pages.addModel')}</button>}</div>
        {path === '/admin/notifications' && <NotificationCenterPage admin />}
        {path === '/admin/profile' && profile && <ProfileEditor profile={profile} requiresPasswordSetup={requiresPasswordSetup} onPasswordSetupComplete={onPasswordSetupComplete} />}
        {path === '/admin/passkeys' && <section className="data-card admin-passkey-card"><div className="data-card-heading">{t('nav.passkeys')}</div><p className="admin-account-copy">{t('pages.profileCopy')}</p><button className="primary-button compact" onClick={() => void addAdminPasskey()} disabled={busy}>{t('pages.addPasskey')}</button><DataTable rows={rows} columns={['nickname', 'device', 'attachment', 'device_type', 'status', 'created_at', 'last_used_at']} renderActions={(row) => <><button className="table-action" onClick={() => { const nickname = window.prompt(t('pages.passkeyNamePrompt'), String(row.nickname ?? 'Passkey')); if (nickname) void adminAction(() => api.patch(`/auth/passkeys/${String(row.id)}`, { nickname }), t('pages.passkeyNameUpdated')) }}>{t('pages.rename')}</button><button className="table-action danger-text" disabled={row.status !== 'active'} onClick={() => void adminAction(() => api.delete(`/auth/passkeys/${String(row.id)}`), t('pages.passkeyRevoked'))}>{t('pages.revoke')}</button></>} /></section>}
        {path === '/admin/users' && <input className="admin-search" aria-label={t('ui.searchUsersLabel')} placeholder={t('pages.searchUsers')} value={search} onChange={(event) => setSearch(event.target.value)} />}
        <div className="status-line" role="status"><span className={busy ? 'status-indicator busy' : 'status-indicator'} />{message}</div>
        
        {path === '/admin/dashboard' && dashboard && <><div className="metric-grid">{[[t('pages.totalUsers'), userCounts?.total], [t('pages.activeUsers'), userCounts?.active], [t('pages.lockedUsers'), userCounts?.locked], [t('nav.passkeys'), dashboard.passkeys], [t('ui.activeSessions'), dashboard.active_sessions], [t('pages.blockedLogins'), dashboard.blocked_logins], [t('pages.stepUpEvents'), dashboard.step_up_events]].map(([label, value]) => <div className="metric-card" key={String(label)}><span className="metric-label"><MetricIcon label={String(label)} admin />{String(label)}</span><strong>{String(value ?? 0)}</strong></div>)}{(['LOW', 'GUARDED', 'HIGH', 'CRITICAL'] as const).map((level) => <button type="button" className={`metric-card risk-metric-card ${level.toLowerCase()} ${selectedRiskLevel === level ? 'selected' : ''}`} key={level} onClick={() => void showRiskAssessments(level)} aria-expanded={selectedRiskLevel === level} aria-controls="admin-risk-details"><span className="metric-label"><MetricIcon label={`${level} risk`} admin />{t(`pages.riskLevel_${level.toLowerCase()}`)} {t('pages.riskAssessmentCount')} <small>· {t('pages.viewDetails')}</small></span><strong>{String(riskCounts?.[level] ?? 0)}</strong></button>)}</div>{selectedRiskLevel && <section className="data-card admin-risk-details" id="admin-risk-details"><div className="data-card-heading">{t(`pages.riskLevel_${selectedRiskLevel.toLowerCase()}`)} · {t('ui.riskAssessment')}</div><div className="assessment-stats"><div><span>{t('ui.totalAssessments')}</span><strong>{String(riskCounts?.[selectedRiskLevel] ?? 0)}</strong></div><div><span>{t('ui.averageLatest')}</span><strong>{(() => { const matching = riskAssessments.filter((assessment) => String(assessment.risk_level).toUpperCase() === selectedRiskLevel); return matching.length ? `${Math.round(matching.reduce((total, assessment) => total + Number(assessment.score ?? 0), 0) / matching.length)} ${t('pages.securityPoints')}` : '—' })()}</strong></div><div><span>{t('ui.loadedRecords')}</span><strong>{riskAssessments.filter((assessment) => String(assessment.risk_level).toUpperCase() === selectedRiskLevel).length}</strong></div><div><span>{t('ui.recordLimit')}</span><strong>{t('pages.latest100')}</strong></div></div>{riskDetailsLoading ? <div className="empty-state">{t('ui.loadingRisk')}</div> : riskDetailsError ? <div className="status-line" role="alert">{riskDetailsError}</div> : <DataTable rows={riskAssessments.filter((assessment) => String(assessment.risk_level).toUpperCase() === selectedRiskLevel)} columns={['username', 'score', 'risk_level', 'decision', 'risk_engine_v2', 'is_simulated', 'created_at']} />}<section className="risk-chat" aria-label={t('chat.title')}><div className="risk-chat-heading"><div><strong>{t('ui.riskAssistant')}</strong><span>{t('ui.backendGrounded')}</span></div><span className="simulation-tag">GEMINI AI</span></div><div className="risk-chat-log" role="log" aria-live="polite">{riskChatMessages.length === 0 && <p className="risk-chat-welcome">{t('chat.riskWelcome')}</p>}{riskChatMessages.map((chatMessage, index) => <p key={`${index}-${chatMessage.role}`} className={`risk-chat-message ${chatMessage.role}`}><strong>{chatMessage.role === 'user' ? t('chat.user') : t('chat.assistant')}</strong>{chatMessage.text}</p>)}</div><form className="risk-chat-form" onSubmit={sendRiskChatMessage}><input aria-label={t('chat.input')} value={riskChatInput} onChange={(event) => setRiskChatInput(event.target.value)} placeholder={t('ui.askRiskStats')} maxLength={500} /><button type="submit" disabled={!riskChatInput.trim() || riskDetailsLoading}>{t('ui.send')}</button></form></section></section>}<section className="data-card"><div className="data-card-heading">{t('ui.recentLogins')}</div><DataTable rows={recent ?? []} columns={['username', 'ip_address', 'status', 'risk_level', 'decision', 'created_at']} compact /></section><section className="data-card"><div className="data-card-heading">{t('ui.recentAlerts')}</div><DataTable rows={alerts ?? []} columns={['user_id', 'type', 'severity', 'message', 'created_at']} compact /></section></>}
        
        {path === '/admin/users' && <DataTable rows={rows} columns={['username', 'email', 'display_name', 'role', 'status', 'email_verified', 'failed_attempts', 'last_login_at', 'created_at']} variant="users" renderActions={(row) => <select className="table-select" aria-label={t('ui.changeStatusFor', { user: String(row.username) })} value={String(row.status)} onChange={(event) => void action(() => api.patch(`/admin/users/${String(row.id)}/status`, { status: event.target.value }), t('ui.userStatusUpdated'))}><option value="active">{t('pages.status_active')}</option><option value="locked">{t('pages.status_locked')}</option><option value="disabled">{t('pages.status_disabled')}</option><option value="pending">{t('pages.status_pending')}</option></select>} />}
        {path === '/admin/security-policies' && rows[0] && <><LocationRiskAdminPanel report={locationReport} /><RiskEngineV2PolicyForm policy={rows[0]} busy={busy} onSave={(config) => void action(() => api.patch('/admin/risk-engine-v2/config', { config }), t('pages.riskV2ConfigSaved'))} /><section className="data-card"><div className="data-card-heading">{t('pages.policyHistory')}</div><DataTable rows={policyHistory} columns={['created_at', 'actor_id', 'snapshot']} /></section></>}
        {path === '/admin/risk-policies' && <DataTable rows={rows} columns={['name', 'max_failed_attempts', 'lockout_minutes', 'step_up_methods', 'otp_ttl_seconds', 'session_ttl_minutes', 'is_active']} />}
        {path === '/admin/audit-logs' && <DataTable rows={rows} columns={['id', 'actor_id', 'action', 'entity_type', 'entity_id', 'ip_address', 'details', 'created_at']} />}
        {path === '/admin/feedback' && <DataTable rows={rows} columns={['username', 'risk_level', 'decision', 'score', 'risk_engine_v2', 'is_simulated', 'created_at']} renderActions={(row) => <><button className="table-action" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'legitimate' }), t('ui.assessmentLegitimate'))}>{t('pages.legitimate')}</button><button className="table-action danger-text" onClick={() => void action(() => api.post('/admin/risk-feedback', { risk_assessment_id: String(row.id), label: 'fraud' }), t('ui.assessmentFraud'))}>{t('pages.fraud')}</button></>} />}
        {path === '/admin/ai-models' && <DataTable rows={rows} columns={['name', 'version', 'algorithm', 'artifact_path', 'training_samples', 'status', 'activated_at', 'created_at']} />}
      </main></div><footer className="footer"><span>{t('ui.adminAudited')}</span><span>{t('ui.roleChecked')}</span></footer></div>
}
