import { useEffect, useMemo, useState } from 'react'
import { Bot, Square, Volume2 } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Badge, Button, Card } from './ui'

type GeminiAssessmentExplanationProps = {
  assessment: Record<string, any> | null | undefined
  score?: number | null
  decision?: string | null
  compact?: boolean
}

export function GeminiAssessmentExplanation({ assessment, score, decision, compact = false }: GeminiAssessmentExplanationProps) {
  const { t, i18n } = useTranslation()
  const [speaking, setSpeaking] = useState(false)
  const explanation = String(assessment?.ai_explanation ?? assessment?.ai_reasoning ?? assessment?.explanation ?? '').trim()
  const factors = useMemo(
    () => (Array.isArray(assessment?.factors) ? assessment.factors.filter((factor: any) => Number(factor?.points ?? 0) > 0) : []),
    [assessment],
  )
  const coverage = assessment?.evidence_coverage && typeof assessment.evidence_coverage === 'object' ? assessment.evidence_coverage : {}
  const missingCoverage = Object.entries(coverage).filter(([, status]) => !['AVAILABLE', 'available', 'FULL'].includes(String(status)))
  const status = String(assessment?.ai_status ?? 'UNAVAILABLE')
  const scoreValue = typeof score === 'number' ? Math.round(score) : null
  const geminiDecision = String(assessment?.ai_suggested_action ?? assessment?.recommended_action ?? assessment?.decision ?? decision ?? '').toUpperCase()
  const actualDecision = String(decision ?? assessment?.actual_action ?? assessment?.effective_decision ?? '').toUpperCase()
  const language = i18n.resolvedLanguage?.startsWith('vi') ? 'vi-VN' : 'en-US'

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
      scoreValue === null ? '' : t('pages.geminiReferenceScore', { score: scoreValue }),
      geminiDecision ? `${t('pages.geminiRecommendation')}: ${t(`pages.riskDecision_${geminiDecision}`, { defaultValue: geminiDecision })}` : '',
      actualDecision && actualDecision !== geminiDecision ? `${t('pages.actualLoginAction')}: ${t(`pages.riskDecision_${actualDecision}`, { defaultValue: actualDecision })}` : '',
      explanation || t('pages.geminiExplanationUnavailable'),
    ].filter(Boolean).join('. ')
    const utterance = new SpeechSynthesisUtterance(text)
    utterance.lang = language
    utterance.onend = () => setSpeaking(false)
    utterance.onerror = () => setSpeaking(false)
    window.speechSynthesis.cancel()
    window.speechSynthesis.speak(utterance)
    setSpeaking(true)
  }

  return (
    <Card className="fg-gemini-assessment-card">
      <div className="fg-card-head-row">
        <span className="fg-card-title"><Bot size={16} /> {t('pages.geminiAssessmentTitle')}</span>
        <Badge tone={status === 'SUCCESS' ? 'low' : 'guarded'}>
          {t(`pages.riskAiStatus_${status}`, { defaultValue: status })}
        </Badge>
      </div>
      <p className="fg-muted-copy">{t('pages.geminiAssessmentDisclaimer')}</p>
      <div className="fg-gemini-assessment-summary">
        {scoreValue !== null && <strong>{t('pages.geminiReferenceScore', { score: scoreValue })}</strong>}
        {geminiDecision && <Badge tone={geminiDecision === 'ALLOW' ? 'low' : geminiDecision === 'STEP_UP' ? 'guarded' : 'critical'}>
          {t('pages.geminiRecommendation')}: {t(`pages.riskDecision_${geminiDecision}`, { defaultValue: geminiDecision })}
        </Badge>}
        {actualDecision && actualDecision !== geminiDecision && <Badge tone={actualDecision === 'ALLOW' ? 'low' : actualDecision === 'STEP_UP' ? 'guarded' : 'critical'}>
          {t('pages.actualLoginAction')}: {t(`pages.riskDecision_${actualDecision}`, { defaultValue: actualDecision })}
        </Badge>}
        <Button size="sm" variant="secondary" icon={speaking ? <Square size={14} /> : <Volume2 size={14} />} onClick={toggleSpeech}>
          {speaking ? t('pages.stopSpeaking') : t('pages.readExplanationAloud')}
        </Button>
      </div>
      <p className="fg-gemini-assessment-prose" aria-live="polite">
        {explanation || t('pages.geminiExplanationUnavailable')}
      </p>
      {factors.length > 0 && (
        <div className="fg-gemini-assessment-section">
          <strong>{t('pages.geminiEvidenceFactors')}</strong>
          <ul>
            {factors.map((factor: any, index: number) => (
              <li key={`${factor.rule_id ?? 'factor'}-${index}`}>
                <span>{t(`pages.riskRule_${factor.rule_id}`, { defaultValue: String(factor.reason ?? factor.rule_id ?? '—') })}</span>
                <strong>+{Number(factor.points)}</strong>
              </li>
            ))}
          </ul>
        </div>
      )}
      {missingCoverage.length > 0 && (
        <div className="fg-gemini-assessment-section">
          <strong>{t('pages.geminiMissingEvidence')}</strong>
          <ul>
            {missingCoverage.map(([key, value]) => <li key={key}>
              <span>{t(`pages.riskCategory_${key}`, { defaultValue: key.replaceAll('_', ' ') })}</span>
              <strong>{t(`pages.riskCoverage_${String(value)}`, { defaultValue: String(value) })}</strong>
            </li>)}
          </ul>
        </div>
      )}
      {compact && assessment?.ai_model && <small className="fg-muted-copy">{t('pages.riskV2AiModel')}: {String(assessment.ai_model)}</small>}
    </Card>
  )
}
