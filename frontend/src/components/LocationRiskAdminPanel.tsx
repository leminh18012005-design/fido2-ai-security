import { useTranslation } from 'react-i18next'
import { DataTable } from './DataTable'

export function LocationRiskAdminPanel({ report }: { report: Record<string, any> | null }) {
  const { t } = useTranslation()
  if (!report) return null
  const database = report.geoip_database ?? {}
  const evaluations = Array.isArray(report.recent_evaluations) ? (report.recent_evaluations as Record<string, any>[]) : []
  const trusted = Array.isArray(report.trusted_locations) ? (report.trusted_locations as Record<string, any>[]) : []

  const localizedEvaluations = evaluations.map((item) => ({
    ...item,
    state: t(`pages.locationState_${String(item.state ?? 'UNKNOWN')}`),
    evidence_status: t(`pages.riskCoverage_${String(item.evidence_status ?? 'UNKNOWN')}`),
    baseline_update_status: t(`pages.locationBaseline_${String(item.baseline_update_status ?? 'NOT_UPDATED')}`, {
      defaultValue: String(item.baseline_update_status ?? 'NOT_UPDATED'),
    }),
    proposed_decision: t(`pages.riskDecision_${String(item.proposed_decision ?? 'ALLOW')}`),
    actual_decision: t(`pages.riskDecision_${String(item.actual_decision ?? 'ALLOW')}`),
  }))

  const providerState = String(database.status ?? 'UNAVAILABLE')

  return (
    <section className="data-card location-admin-panel">
      <div className="data-card-heading">{t('pages.locationAdminTitle')}</div>
      <div className="location-admin-summary">
        <div>
          <span>{t('pages.locationProvider')}</span>
          <strong>{String(report.provider ?? 'maxmind-mmdb')}</strong>
        </div>
        <div>
          <span>{t('pages.locationDatabase')}</span>
          <strong>{t(`pages.riskCoverage_${providerState}`, { defaultValue: providerState })}</strong>
        </div>
        <div>
          <span>{t('pages.locationPolicy')}</span>
          <strong>{t('pages.locationBinaryPolicy')} · 0–15</strong>
        </div>
      </div>
      <h3>{t('pages.locationTrustedHistory')}</h3>
      <DataTable rows={trusted} columns={['username', 'display_label', 'first_seen_at', 'last_seen_at']} compact />
      <h3>{t('pages.locationRecentEvidence')}</h3>
      <DataTable
        rows={localizedEvaluations}
        columns={['username', 'state', 'display_label', 'location_score', 'actual_decision', 'lookup_timestamp']}
        compact
      />
    </section>
  )
}
