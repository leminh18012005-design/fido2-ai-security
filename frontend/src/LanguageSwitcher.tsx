import { Languages } from 'lucide-react'
import { useTranslation } from 'react-i18next'

export default function LanguageSwitcher() {
  const { i18n, t } = useTranslation()
  return <label className="language-switcher" aria-label={t('common.language')}>
    <Languages size={16} aria-hidden="true" />
    <select value={i18n.resolvedLanguage?.startsWith('en') ? 'en' : 'vi'} onChange={(event) => void i18n.changeLanguage(event.target.value)} aria-label={t('common.language')}>
      <option value="vi">🇻🇳 {t('common.vietnamese')}</option><option value="en">🇬🇧 {t('common.english')}</option>
    </select>
  </label>
}
