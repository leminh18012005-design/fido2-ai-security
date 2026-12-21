import { useEffect, useMemo, useState } from 'react'
import { Bot, Sparkles, Square, Volume2 } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card } from './ui'

type GeminiAssessmentExplanationProps = {
  assessment: Record<string, any> | null | undefined
  score?: number | null
  decision?: string | null
  compact?: boolean
}

function isLocationRule(ruleId: unknown): boolean {
  const id = String(ruleId ?? '').toUpperCase()
  return id.startsWith('LOCATION') || id.includes('NEW_LOCATION') || id.includes('GEOIP')
}

function hasVietnameseDiacritics(text: string): boolean {
  return /[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]/i.test(text)
}

function looksUnaccentedVietnamese(text: string): boolean {
  return /\b(he thong|dang nhap|that bai|quy tac|diem|cho phep|xac minh|nguong|thoi gian|thiet bi|tai khoan|hanh vi|mang|khong|chan)\b/i.test(text)
}

function normalizeExplanation(
  raw: string,
  factors: any[],
  scoreValue: number | null,
  geminiDecision: string,
  isVi: boolean,
  t: (key: string, opts?: Record<string, unknown>) => string,
): string {
  const trimmed = raw.trim()

  if (!isVi) {
    if (!trimmed) return t('pages.geminiExplanationUnavailable')
    return trimmed
  }

  if (trimmed.toLowerCase().includes('no risk score was calculated for this blocked request')) {
    return t('pages.geminiBlockedNoScore')
  }

  // If the stored explanation is already properly accented Vietnamese (and doesn't focus on location), use it directly.
  if (
    trimmed &&
    hasVietnameseDiacritics(trimmed) &&
    !/\b(vị trí|geoip|location)\b/i.test(trimmed)
  ) {
    return trimmed
  }

  // Otherwise build a clean, properly accented Vietnamese explanation from the validated factors & score.
  const decisionLabel =
    geminiDecision === 'ALLOW'
      ? 'Cho phép (ALLOW)'
      : geminiDecision === 'STEP_UP'
        ? 'Xác minh bổ sung (STEP_UP)'
        : geminiDecision === 'BLOCK'
          ? 'Chặn (BLOCK)'
          : 'Đánh giá'

  if (factors.length > 0) {
    const reasons = factors
      .map((f) => {
        const ruleId = String(f?.rule_id ?? '')
        const label = t(`pages.riskRule_${ruleId}`, {
          defaultValue: String(f?.reason ?? ruleId).trim(),
        })
        return `${label} (+${Number(f?.points ?? 0)} điểm)`
      })
      .join(', ')
    const scorePart = scoreValue !== null ? ` Tổng điểm rủi ro là ${scoreValue}/100, tương ứng khuyến nghị: ${decisionLabel}.` : ` Khuyến nghị: ${decisionLabel}.`
    return `Hệ thống ghi nhận: ${reasons}.${scorePart}`
  }

  if (trimmed && looksUnaccentedVietnamese(trimmed)) {
    const scorePart = scoreValue !== null ? `Tổng điểm rủi ro là ${scoreValue}/100, nằm trong ngưỡng ${decisionLabel}.` : `Khuyến nghị xử lý: ${decisionLabel}.`
    return `Hệ thống đã phân tích các tín hiệu bảo mật (thiết bị, mạng, hành vi, tài khoản). ${scorePart}`
  }

  if (scoreValue !== null && scoreValue === 0 && geminiDecision === 'ALLOW') {
    return `Không phát hiện yếu tố rủi ro nào trên thiết bị, mạng, hành vi hoặc tài khoản. Tổng điểm là 0/100, khuyến nghị: Cho phép (ALLOW).`
  }

  return trimmed || t('pages.geminiExplanationUnavailable')
}

export function GeminiAssessmentExplanation({ assessment, score, decision, compact = false }: GeminiAssessmentExplanationProps) {
  const { t, i18n } = useTranslation()
  const [speaking, setSpeaking] = useState(false)
  const isVi = Boolean(i18n.resolvedLanguage?.startsWith('vi') || i18n.language?.startsWith('vi'))
  const language = isVi ? 'vi-VN' : 'en-US'

  const factors = useMemo(
    () =>
      Array.isArray(assessment?.factors)
        ? assessment.factors.filter((factor: any) => Number(factor?.points ?? 0) > 0 && !isLocationRule(factor?.rule_id))
        : [],
    [assessment],
  )

  const status = String(assessment?.ai_status ?? 'UNAVAILABLE').toUpperCase()
  const scoreValue = typeof score === 'number' && Number.isFinite(score) ? Math.round(score) : null
  const geminiDecision = String(assessment?.ai_suggested_action ?? assessment?.recommended_action ?? assessment?.decision ?? decision ?? '').toUpperCase()
  const actualDecision = String(decision ?? assessment?.actual_action ?? assessment?.effective_decision ?? '').toUpperCase()

  const rawExplanation = String(assessment?.ai_explanation ?? assessment?.ai_reasoning ?? assessment?.explanation ?? '')
  const explanation = useMemo(
    () => normalizeExplanation(rawExplanation, factors, scoreValue, geminiDecision, isVi, t),
    [rawExplanation, factors, scoreValue, geminiDecision, isVi, t],
  )

  const statusLabel = t(`pages.geminiStatus_${status}`, {
    defaultValue: status === 'SUCCESS' ? (isVi ? 'Đã xác minh' : 'Verified') : isVi ? 'Gián đoạn' : 'Unavailable',
  })

  useEffect(() => {
    return () => {
      if (typeof window !== 'undefined' && 'speechSynthesis' in window) window.speechSynthesis.cancel()
    }
  }, [])

  function toggleSpeech() {
    if (!('speechSynthesis' in window)) return
    if (speaking) {
      window.speechSynthesis.cancel()
      setSpeaking(false)
      return
    }
    const text = [
      t('pages.geminiAssessmentTitle'),
      scoreValue === null ? '' : `${scoreValue} trên 100 điểm`,
      geminiDecision ? `${t('pages.geminiRecommendation')}: ${t(`pages.riskDecision_${geminiDecision}`, { defaultValue: geminiDecision })}` : '',
      explanation,
    ]
      .filter(Boolean)
      .join('. ')
    const utterance = new SpeechSynthesisUtterance(text)
    utterance.lang = language
    utterance.onend = () => setSpeaking(false)
    utterance.onerror = () => setSpeaking(false)
    window.speechSynthesis.cancel()
    window.speechSynthesis.speak(utterance)
    setSpeaking(true)
  }

  return (
    <Card className={`fg-gemini-assessment-card ${compact ? 'is-compact' : ''}`}>
      <div className="fg-gemini-head">
        <div className="fg-gemini-title">
          <span className="fg-gemini-icon-wrap" aria-hidden="true">
            <Bot size={16} />
          </span>
          <strong>{t('pages.geminiAssessmentTitle')}</strong>
        </div>
        <Badge tone={status === 'SUCCESS' ? 'low' : 'guarded'}>{statusLabel}</Badge>
      </div>

      <div className="fg-gemini-assessment-summary">
        {scoreValue !== null && (
          <div className="fg-gemini-score-pill">
            <strong>{scoreValue}</strong>
            <span>/100</span>
          </div>
        )}
        {geminiDecision && (
          <Badge tone={geminiDecision === 'ALLOW' ? 'low' : geminiDecision === 'STEP_UP' ? 'guarded' : 'critical'}>
            {t(`pages.riskDecision_${geminiDecision}`, { defaultValue: geminiDecision })}
          </Badge>
        )}
        {actualDecision && actualDecision !== geminiDecision && (
          <Badge tone={actualDecision === 'ALLOW' ? 'low' : actualDecision === 'STEP_UP' ? 'guarded' : 'critical'}>
            {t('pages.actualLoginAction')}: {t(`pages.riskDecision_${actualDecision}`, { defaultValue: actualDecision })}
          </Badge>
        )}
        <Button size="sm" variant="secondary" icon={speaking ? <Square size={13} /> : <Volume2 size={13} />} onClick={toggleSpeech}>
          {speaking ? t('pages.stopSpeaking') : t('pages.readExplanationAloud')}
        </Button>
      </div>

      <div className="fg-gemini-prose-box" aria-live="polite">
        <Sparkles size={15} className="fg-gemini-prose-icon" aria-hidden="true" />
        <p>{explanation}</p>
      </div>

      {factors.length > 0 && (
        <div className="fg-gemini-assessment-section">
          <strong>{t('pages.geminiEvidenceFactors')}</strong>
          <ul>
            {factors.map((factor: any, index: number) => (
              <li key={`${factor.rule_id ?? 'factor'}-${index}`}>
                <span>{t(`pages.riskRule_${factor.rule_id}`, { defaultValue: String(factor.reason ?? factor.rule_id ?? '—') })}</span>
                <strong className="fg-gemini-points">+{Number(factor.points)}</strong>
              </li>
            ))}
          </ul>
        </div>
      )}
    </Card>
  )
}
