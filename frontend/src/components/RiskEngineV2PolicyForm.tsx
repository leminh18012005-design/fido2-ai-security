import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import i18n from '../i18n'

export function RiskEngineV2PolicyForm({
  policy,
  busy,
  onSave,
}: {
  policy: Record<string, any>
  busy: boolean
  onSave: (config: Record<string, unknown>) => void
}) {
  const { t } = useTranslation()
  const base = policy.risk_engine_v2_config ?? {}
  const catalog = policy.risk_engine_v2_rule_catalog ?? {}
  const [form, setForm] = useState<Record<string, any>>(base)

  useEffect(() => {
    setForm(policy.risk_engine_v2_config ?? {})
  }, [policy])

  if (!form.rules || !form.category_caps || !form.thresholds) return null

  const updateRule = (id: string, field: 'enabled' | 'points', value: boolean | number) =>
    setForm((current) => ({ ...current, rules: { ...current.rules, [id]: { ...current.rules[id], [field]: value } } }))

  const rules = Object.entries(form.rules) as [string, { enabled: boolean; points: number }][]

  const ruleDescription = (id: string, english: string) => {
    if (i18n.language !== 'vi') return english
    const vi: Record<string, string> = {
      AUTH_001: 'Xác minh Passkey thành công.',
      AUTH_002: 'Chữ ký FIDO không hợp lệ.',
      AUTH_003: 'Thử thách FIDO hết hạn.',
      AUTH_004: 'Phát lại thử thách.',
      AUTH_005: 'Không tìm thấy Passkey.',
      AUTH_006: 'Passkey đã thu hồi.',
      AUTH_007: 'Tài khoản bị khóa.',
      HR_IP_BLACKLIST_NEW_LOCATION: 'IP danh sách đen.',
      DEVICE_001: 'Thiết bị đã biết.',
      DEVICE_002: 'Thiết bị mới.',
      DEVICE_003: 'Thiết bị đổi nhẹ.',
      DEVICE_004: 'Trình duyệt/OS lạ.',
      DEVICE_005: 'Thiết bị lạm dụng.',
      DEVICE_006: 'Luật cũ ngừng dùng.',
      DEVICE_007: 'Dấu hiệu tự động hóa.',
      NETWORK_001: 'IP đã biết.',
      NETWORK_002: 'IP mới.',
      NETWORK_003: 'VPN hoặc proxy.',
      NETWORK_004: 'Uy tín IP thấp.',
      NETWORK_005: 'IP nguy hiểm.',
      NETWORK_006: 'Tốc độ lỗi IP cao.',
      NETWORK_007: 'IP danh sách đen.',
      NETWORK_008: 'Nhiều tài khoản từ 1 IP.',
      LOCATION_001: 'Vị trí đã biết.',
      LOCATION_002: 'Vị trí mới.',
      LOCATION_003: 'Quốc gia mới.',
      LOCATION_004: 'Di chuyển bất khả thi.',
      BEHAVIOR_001: 'Hành vi bình thường.',
      BEHAVIOR_002: 'Tần suất bất thường.',
      BEHAVIOR_003: 'Lỗi >= 3 lần.',
      BEHAVIOR_004: 'Lỗi >= 3 lần.',
      BEHAVIOR_005: 'Lỗi >= 3 lần.',
      BEHAVIOR_007: 'Nhiều tài khoản lỗi 1 IP.',
      ACCOUNT_001: 'Rò rỉ thông tin.',
      ACCOUNT_002: 'Vừa khôi phục 24h.',
      SESSION_001: 'Phiên bình thường.',
      SESSION_002: 'Luật phiên cũ.',
      SESSION_003: 'Luật phiên cũ.',
      SESSION_004: 'Luật phiên cũ.',
      AI_ANOMALY: 'Giải thích Gemini.',
    }
    return vi[id] ?? english
  }

  return (
    <section className="data-card policy-editor risk-v2-policy-editor">
      <div className="policy-editor-heading">
        <div className="data-card-heading">{t('pages.riskV2RulesHeading')}</div>
        <span className="policy-version">{String(form.version)}</span>
      </div>
      <form
        onSubmit={(event) => {
          event.preventDefault()
          onSave(form)
        }}
      >
        <fieldset className="policy-section">
          <legend>{t('pages.riskV2AiConfig')}</legend>
          <div className="policy-grid">
            <label>
              {t('pages.riskV2AiTimeout')}
              <input
                type="number"
                min="1"
                max="10"
                value={form.ai_timeout_seconds}
                onChange={(event) => setForm((current) => ({ ...current, ai_timeout_seconds: Number(event.target.value) }))}
              />
            </label>
            <label>
              {t('pages.riskV2VelocityWindow')}
              <input
                type="number"
                min="60"
                max="86400"
                step="60"
                value={form.velocity_window_seconds}
                onChange={(event) => setForm((current) => ({ ...current, velocity_window_seconds: Number(event.target.value) }))}
              />
            </label>
            <label>
              {t('pages.riskV2NetworkFailedThreshold')}
              <input
                type="number"
                min="1"
                max="1000"
                value={form.network_failed_threshold}
                onChange={(event) => setForm((current) => ({ ...current, network_failed_threshold: Number(event.target.value) }))}
              />
            </label>
          </div>
        </fieldset>
        <fieldset className="policy-section">
          <legend>{t('pages.riskV2RuleCatalog')}</legend>
          <div className="risk-v2-rule-list">
            {rules
              .filter(([ruleId]) => Boolean(catalog[ruleId]?.fixed || catalog[ruleId]?.hard_block))
              .map(([ruleId, rule]) => {
                const definition = catalog[ruleId] ?? {}
                return (
                  <div className="risk-v2-rule-row" key={ruleId}>
                    <label className="risk-v2-rule-enable">
                      <input
                        type="checkbox"
                        checked={Boolean(rule.enabled)}
                        disabled={Boolean(definition.hard_block) || Boolean(definition.fixed)}
                        onChange={(event) => updateRule(ruleId, 'enabled', event.target.checked)}
                      />
                      <span>
                        <strong>{ruleId}</strong>
                        <small>{ruleDescription(ruleId, definition.description ?? '')}</small>
                      </span>
                    </label>
                    <label className="risk-v2-rule-points">
                      {t('pages.riskV2Points')}
                      <input
                        type="number"
                        min="0"
                        max={Number(form.category_caps[definition.category] ?? 20)}
                        value={Number(rule.points)}
                        onChange={(event) => updateRule(ruleId, 'points', Number(event.target.value))}
                        disabled={Boolean(definition.hard_block) || Boolean(definition.fixed) || ruleId === 'AI_ANOMALY'}
                      />
                    </label>
                  </div>
                )
              })}
          </div>
        </fieldset>
        <div className="policy-actions">
          <button className="primary-button compact" type="submit" disabled={busy}>
            {t('common.save')}
          </button>
        </div>
      </form>
    </section>
  )
}
