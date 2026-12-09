import axios from 'axios'
import i18n from '../i18n'
import type { RiskChatContext, RiskResult } from '../types'

export function localizedRiskFactorReason(ruleId: string, reason: string): string {
  if (i18n.language !== 'vi') return reason
  const descriptions: Record<string, string> = {
    AUTH_001: 'Xác minh Passkey thành công.',
    AUTH_002: 'Chữ ký FIDO không hợp lệ; chặn đăng nhập.',
    AUTH_003: 'Thử thách FIDO hết hạn; chặn đăng nhập.',
    AUTH_004: 'Phát hiện phát lại thử thách; chặn đăng nhập.',
    AUTH_005: 'Không tìm thấy Passkey; chặn đăng nhập.',
    AUTH_006: 'Passkey đã bị thu hồi; chặn đăng nhập.',
    AUTH_007: 'Tài khoản bị khóa hoặc vô hiệu hóa.',
    HR_IP_BLACKLIST_NEW_LOCATION: 'IP trong danh sách đen kết hợp với vị trí mới; chặn ngay.',
    DEVICE_001: 'Thiết bị đã có lịch sử trong tài khoản.',
    DEVICE_002: 'Thiết bị chưa có trong lịch sử tài khoản.',
    DEVICE_003: 'Dấu hiệu thiết bị thay đổi nhẹ.',
    DEVICE_004: 'Trình duyệt hoặc hệ điều hành chưa quen thuộc.',
    DEVICE_005: 'Thiết bị có lịch sử lạm dụng đã xác nhận.',
    DEVICE_006: 'Luật danh sách chặn thiết bị cũ đã ngừng dùng trong V4.',
    DEVICE_007: 'Dấu hiệu tự động hóa từ User-Agent.',
    NETWORK_001: 'Địa chỉ mạng từng được ghi nhận.',
    NETWORK_002: 'Địa chỉ mạng mới so với lịch sử thiết bị.',
    NETWORK_003: 'Nhà cung cấp báo VPN hoặc proxy.',
    NETWORK_004: 'Nhà cung cấp báo uy tín IP thấp.',
    NETWORK_005: 'Nguồn tình báo xác nhận IP nguy hiểm.',
    NETWORK_006: 'Tốc độ đăng nhập thất bại từ IP cao.',
    NETWORK_007: 'IP nằm trong danh sách đen; chặn cứng.',
    NETWORK_008: 'Nhiều tài khoản thử đăng nhập từ cùng IP.',
    LOCATION_001: 'Vị trí đã từng được ghi nhận.',
    LOCATION_002: 'Vị trí mới so với lịch sử.',
    LOCATION_003: 'Quốc gia mới so với lịch sử.',
    LOCATION_004: 'Phát hiện di chuyển bất khả thi.',
    BEHAVIOR_001: 'Hành vi đăng nhập bình thường.',
    BEHAVIOR_002: 'Tần suất đăng nhập khác thường.',
    BEHAVIOR_003: 'Có ít nhất 3 lần đăng nhập thất bại.',
    BEHAVIOR_004: 'Có ít nhất 3 lần đăng nhập thất bại.',
    BEHAVIOR_005: 'Có ít nhất 3 lần đăng nhập thất bại.',
    BEHAVIOR_007: 'Nhiều tài khoản lỗi đăng nhập từ cùng IP.',
    ACCOUNT_001: 'Tín hiệu rò rỉ thông tin xác thực.',
    ACCOUNT_002: 'Tài khoản vừa khôi phục trong 24 giờ qua.',
    SESSION_001: 'Ngữ cảnh phiên bình thường.',
    SESSION_002: 'Ngữ cảnh phiên khác thường.',
    SESSION_003: 'Luật phát lại phiên cũ đã gỡ bỏ.',
    SESSION_004: 'Luật sửa đổi phiên cũ đã gỡ bỏ.',
    AI_ANOMALY: 'Gemini chỉ giải thích kết quả đã lưu.',
  }
  return descriptions[ruleId] ?? reason
}

export function readLoginRiskData(): RiskResult | null {
  try {
    const raw = sessionStorage.getItem('login_risk_data')
    if (!raw) return null
    const value: unknown = JSON.parse(raw)
    if (!value || typeof value !== 'object') return null
    const risk = value as Partial<RiskResult>
    if (typeof risk.score !== 'number' || !Number.isFinite(risk.score) || risk.score < 0 || risk.score > 100) return null
    if (!['LOW', 'GUARDED', 'MEDIUM', 'HIGH', 'CRITICAL'].includes(String(risk.risk_level))) return null
    if (!['ALLOW', 'STEP_UP', 'BLOCK'].includes(String(risk.action))) return null
    return risk as RiskResult
  } catch {
    return null
  }
}

export function toRiskChatContext(
  result: RiskChatContext | (Pick<RiskResult, 'score' | 'risk_level' | 'action'> & Partial<Pick<RiskResult, 'explanation' | 'message' | 'engine'>>),
): RiskChatContext {
  return {
    score: result.score,
    risk_level: result.risk_level,
    action: result.action,
    explanation: result.explanation ?? ('message' in result ? result.message : undefined) ?? 'Risk assessment completed.',
    engine: 'GEMINI AI',
  }
}

export function localizeRuntimeMessage(value: string): string {
  if (!i18n.language.startsWith('vi')) return value
  const exact: Record<string, string> = {
    'Ready when you are.': 'Sẵn sàng.',
    'Administrator access is required.': 'Yêu cầu quyền quản trị.',
    'Creating your account...': 'Đang tạo tài khoản…',
    'Waiting for your authenticator...': 'Chờ xác thực thiết bị…',
    'Verifying your new passkey...': 'Đang xác minh Passkey…',
    'Passkey registered successfully. You can sign in now.': 'Đã đăng ký Passkey.',
    'Preparing passkey authentication...': 'Đang chuẩn bị Passkey…',
    'Verifying FIDO2 response and evaluating risk...': 'Đang đánh giá rủi ro…',
    'Signing in...': 'Đang đăng nhập…',
    'Confirm the additional Passkey verification…': 'Xác nhận Passkey lần 2…',
    'Additional verification complete. Session created.': 'Xác minh hoàn tất.',
    'Session revoked. You are signed out.': 'Đã đăng xuất.',
    'New passkey registered. Sign in with it to create a session.': 'Đã tạo Passkey mới.',
    'Admin passkey registered. Sign in with the admin account.': 'Đã tạo Passkey quản trị.',
    'FIDO2 verified; risk policy blocked the login.': 'Chặn do chính sách rủi ro.',
    'Password verified; risk policy blocked the login.': 'Chặn do chính sách rủi ro.',
    'Complete the second Passkey verification to create a session.': 'Cần xác minh Passkey lần 2.',
  }
  return exact[value] ?? value
}

export function errorMessage(error: unknown): string {
  const messages: Record<string, string> = {
    INVALID_SIGNATURE: i18n.t('pages.passkeyErrorInvalidSignature'),
    INVALID_CHALLENGE: i18n.t('pages.passkeyErrorInvalidChallenge'),
    CHALLENGE_ALREADY_USED: i18n.t('pages.passkeyErrorChallengeUsed'),
    CHALLENGE_EXPIRED: i18n.t('pages.passkeyErrorChallengeExpired'),
    CREDENTIAL_REVOKED_OR_UNKNOWN: i18n.t('pages.passkeyErrorCredential'),
    INVALID_CREDENTIAL: i18n.t('pages.passkeyErrorCredential'),
    CURRENT_PASSWORD_INVALID: i18n.t('pages.passwordCurrentInvalid'),
    NEW_PASSWORD_MUST_DIFFER: i18n.t('pages.passwordSame'),
    ACCOUNT_SCHEMA_REQUIRED: i18n.language.startsWith('vi') ? 'Lỗi cấu trúc tài khoản.' : 'Account schema missing.',
    GOOGLE_LOGIN_NOT_CONFIGURED: i18n.language.startsWith('vi') ? 'Google chưa được cấu hình.' : 'Google login unavailable.',
    GOOGLE_AUTHENTICATION_FAILED: i18n.language.startsWith('vi') ? 'Xác thực Google thất bại.' : 'Google sign-in failed.',
    GOOGLE_EMAIL_NOT_VERIFIED: i18n.language.startsWith('vi') ? 'Email Google chưa xác minh.' : 'Google email unverified.',
    GOOGLE_LINK_SESSION_REQUIRED: i18n.language.startsWith('vi') ? 'Phiên hết hạn, hãy đăng nhập lại.' : 'Session expired.',
    ACCOUNT_LINK_REQUIRED_SIGN_IN_WITH_EXISTING_METHOD: i18n.language.startsWith('vi') ? 'Đăng nhập trước để liên kết Google.' : 'Sign in first to link Google.',
    GOOGLE_EMAIL_BELONGS_TO_ANOTHER_ACCOUNT: i18n.language.startsWith('vi') ? 'Email Google thuộc tài khoản khác.' : 'Google email belongs to another account.',
    GOOGLE_ACCOUNT_ALREADY_LINKED: i18n.language.startsWith('vi') ? 'Tài khoản Google đã liên kết.' : 'Google account already linked.',
    EMAIL_VERIFICATION_REQUIRED: i18n.language.startsWith('vi') ? 'Cần xác minh email.' : 'Email verification required.',
    PASSWORD_SETUP_REQUIRED: i18n.language.startsWith('vi') ? 'Cần tạo mật khẩu trong Hồ sơ.' : 'Password setup required.',
    CSRF_ORIGIN_REJECTED: i18n.language.startsWith('vi') ? 'Lỗi xác thực nguồn (CSRF).' : 'Origin rejected.',
    GEMINI_TIMEOUT: i18n.language.startsWith('vi') ? 'Gemini hết thời gian chờ.' : 'Gemini timed out.',
    GEMINI_SERVICE_UNAVAILABLE: i18n.language.startsWith('vi') ? 'Gemini tạm ngưng (503).' : 'Gemini unavailable.',
    GEMINI_RATE_LIMITED: i18n.language.startsWith('vi') ? 'Gemini quá giới hạn (429).' : 'Gemini rate limited.',
    GEMINI_CONNECTION_ERROR: i18n.language.startsWith('vi') ? 'Không kết nối được Gemini.' : 'Gemini connection failed.',
    GEMINI_PROVIDER_ERROR: i18n.language.startsWith('vi') ? 'Lỗi cấu hình Gemini.' : 'Gemini provider error.',
    GEMINI_INVALID_RESPONSE: i18n.language.startsWith('vi') ? 'Phản hồi Gemini không hợp lệ.' : 'Invalid Gemini response.',
    GEMINI_API_KEY_MISSING: i18n.language.startsWith('vi') ? 'Thiếu GEMINI_API_KEY.' : 'Missing GEMINI_API_KEY.',
    RISK_EVALUATION_UNAVAILABLE: i18n.language.startsWith('vi') ? 'Chưa thể đánh giá rủi ro.' : 'Risk evaluation unavailable.',
  }
  if (axios.isAxiosError(error)) {
    const detail: unknown = error.response?.data?.detail ?? error.response?.data?.message
    if (typeof detail === 'string') return localizeRuntimeMessage(messages[detail] ?? detail)
    if (Array.isArray(detail)) {
      return detail.map((item) => item.msg ?? (i18n.language.startsWith('vi') ? 'Yêu cầu không hợp lệ' : 'Invalid request')).join('; ')
    }
    return localizeRuntimeMessage(error.message)
  }
  return error instanceof Error ? localizeRuntimeMessage(error.message) : i18n.language.startsWith('vi') ? 'Đã xảy ra lỗi.' : 'Something went wrong.'
}

export function isProtectedPath(path: string): boolean {
  return (
    ['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/security-center', '/alerts', '/profile', '/notifications'].includes(path) ||
    (path.startsWith('/admin/') && path !== '/admin/setup')
  )
}

export function formatRelativeTime(value: unknown, language = i18n.resolvedLanguage ?? 'vi'): string {
  if (!value || typeof value !== 'string') return '—'
  const time = new Date(value).getTime()
  if (Number.isNaN(time)) return String(value)
  const diffSec = Math.round((time - Date.now()) / 1000)
  const abs = Math.abs(diffSec)
  const rtf = new Intl.RelativeTimeFormat(language.startsWith('vi') ? 'vi' : 'en', { numeric: 'auto' })
  if (abs < 60) return rtf.format(diffSec, 'second')
  if (abs < 3600) return rtf.format(Math.round(diffSec / 60), 'minute')
  if (abs < 86400) return rtf.format(Math.round(diffSec / 3600), 'hour')
  if (abs < 2592000) return rtf.format(Math.round(diffSec / 86400), 'day')
  if (abs < 31536000) return rtf.format(Math.round(diffSec / 2592000), 'month')
  return rtf.format(Math.round(diffSec / 31536000), 'year')
}

export function normalizeRiskTone(level?: string | null): 'low' | 'guarded' | 'high' | 'critical' {
  const v = String(level ?? 'LOW').toUpperCase()
  if (v === 'CRITICAL') return 'critical'
  if (v === 'HIGH') return 'high'
  if (v === 'GUARDED' || v === 'MEDIUM') return 'guarded'
  return 'low'
}

export function riskToneColor(tone: ReturnType<typeof normalizeRiskTone>): string {
  if (tone === 'critical') return '#ef4444'
  if (tone === 'high') return '#f97316'
  if (tone === 'guarded') return '#eab308'
  return '#10b981'
}
