import type { PublicKeyCredentialRequestOptionsJSON } from '@simplewebauthn/browser'

export type RiskLevel = 'LOW' | 'GUARDED' | 'MEDIUM' | 'HIGH' | 'CRITICAL'
export type RiskAction = 'ALLOW' | 'STEP_UP' | 'BLOCK'

export type RiskV2Factor = {
  rule_id: string
  category: string
  points: number
  reason: string
  triggered?: boolean
  applied?: boolean
  source?: string | null
  confidence?: number | null
  evidence_status?: string
  suppressed_reason?: string | null
  hard_block?: boolean
}

export type RiskV2Payload = {
  score: number
  score_available?: boolean
  score_max?: number
  score_source?: string
  level: string
  decision: string
  recommended_action?: string
  effective_decision?: string
  engine_mode?: string
  decision_reason?: string
  ai_status: string
  ai_model?: string | null
  ai_prompt_version?: string | null
  ai_score_source?: string
  ai_suggested_score?: number | null
  ai_suggested_action?: string | null
  ai_suggested_group_scores?: Record<string, number>
  config_version: string
  evaluated_at?: string
  category_scores: Record<string, { score: number; max_score?: number; max?: number; status?: string }>
  factors: RiskV2Factor[]
  signals?: Record<string, unknown>
  evidence_coverage?: Record<string, string>
  evidence_coverage_details?: Record<string, { code?: string; provider_code?: string }>
  hard_block_reasons?: string[]
  ai_reasoning?: string | null
}

export type RiskResult = {
  success: boolean
  authentication: 'verified'
  score: number
  risk_level: RiskLevel
  action: RiskAction
  engine?: string
  explanation?: string
  risk_v2?: RiskV2Payload
  session_id?: string
  access_token?: string
  step_up_required?: boolean
  step_up_challenge_id?: string
  step_up_options?: PublicKeyCredentialRequestOptionsJSON
  role?: 'user' | 'admin'
  message: string
  requires_password_setup?: boolean
}

export type FailedLoginRiskResult = {
  score: number
  score_available: boolean
  score_max: number
  explanation?: string
  factors: { rule_id: string; points: number; reason: string }[]
  failed_attempts_window: number
}

export type RiskChatContext = {
  score: number
  risk_level: RiskLevel
  action: RiskAction
  explanation: string
  engine: 'GEMINI AI'
}

export type DashboardChartData = {
  users: number
  passkeys: number
  devices: number
  sessions: number
  unreadAlerts: number
  risk: { name: string; value: number }[]
  logins: { name: string; success: number; failed: number; blocked: number }[]
  deviceStates: { name: string; value: number }[]
  alertSeverities: { name: string; value: number }[]
}

export type ThemeMode = 'dark' | 'light'
