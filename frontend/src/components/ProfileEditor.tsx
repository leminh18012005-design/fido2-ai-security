import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { errorMessage } from '../utils/security'
import { useToast } from '../context/ToastContext'

export function ProfileEditor({
  profile,
  requiresPasswordSetup,
  onPasswordSetupComplete,
}: {
  profile: Record<string, unknown>
  requiresPasswordSetup: boolean
  onPasswordSetupComplete: () => void
}) {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const apiBaseUrl = (api.defaults.baseURL ?? '').replace(/\/$/, '')
  const [googleAvailable, setGoogleAvailable] = useState(false)
  const [securityOpen, setSecurityOpen] = useState(requiresPasswordSetup)
  const [form, setForm] = useState<Record<string, string>>(() =>
    Object.fromEntries(['display_name', 'contact_email', 'phone'].map((key) => [key, String(profile[key] ?? '')])),
  )
  const [preview, setPreview] = useState('')
  const [busy, setBusy] = useState(false)
  const [currentPassword, setCurrentPassword] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [newPasswordConfirm, setNewPasswordConfirm] = useState('')

  useEffect(() => {
    api
      .get('/auth/features')
      .then((response) => setGoogleAvailable(Boolean(response.data.google)))
      .catch(() => setGoogleAvailable(false))
  }, [])

  useEffect(() => {
    if (requiresPasswordSetup) setSecurityOpen(true)
  }, [requiresPasswordSetup])

  async function save(event: React.FormEvent) {
    event.preventDefault()
    setBusy(true)
    try {
      await api.patch('/profile', {
        display_name: form.display_name,
        contact_email: form.contact_email || null,
        phone: form.phone || null,
      })
      pushToast(t('pages.profileSaved'), 'success')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function upload(file?: File) {
    if (!file) return
    const objectUrl = URL.createObjectURL(file)
    setPreview(objectUrl)
    setBusy(true)
    try {
      const body = new FormData()
      body.append('file', file)
      await api.post('/profile/avatar', body)
      pushToast(t('pages.avatarUploaded'), 'success')
    } catch (error) {
      URL.revokeObjectURL(objectUrl)
      setPreview('')
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function changePassword(event: React.FormEvent) {
    event.preventDefault()
    setBusy(true)
    try {
      const response = await api.post('/auth/password/change', {
        current_password: currentPassword || undefined,
        new_password: newPassword,
        confirm_password: newPasswordConfirm,
      })
      setCurrentPassword('')
      setNewPassword('')
      setNewPasswordConfirm('')
      pushToast(response.data.password_was_set ? t('pages.passwordSetSuccess') : t('pages.passwordChangedSuccess'), 'success')
      if (response.data.password_was_set) setSecurityOpen(false)
      if (!response.data.requires_password_setup) onPasswordSetupComplete()
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  return (
    <section className="data-card profile-card">
      <div className="data-card-heading">{t('pages.profile')}</div>
      <form className="profile-form" onSubmit={(event) => void save(event)}>
        <div className="profile-avatar-row">
          {preview || profile.avatar_url ? (
            <img className="avatar-preview" src={preview || `${apiBaseUrl}${String(profile.avatar_url)}`} alt={t('pages.avatar')} />
          ) : (
            <div className="avatar-preview" aria-label={t('pages.noAvatar')} />
          )}
          <label>
            {t('pages.avatar')}
            <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(event) => void upload(event.target.files?.[0])} />
          </label>
        </div>
        <fieldset className="profile-group">
          <legend>{t('pages.accountDetails')}</legend>
          <label>
            {t('pages.displayName')}
            <input
              value={form.display_name}
              maxLength={100}
              onChange={(event) => setForm({ ...form, display_name: event.target.value })}
              required
            />
          </label>
          <label>
            {t('pages.loginEmail')}
            <input value={String(profile.email ?? '')} disabled />
          </label>
          <label>
            {t('pages.contactEmail')}
            <input type="email" value={form.contact_email} onChange={(event) => setForm({ ...form, contact_email: event.target.value })} />
          </label>
          <label>
            {t('pages.phone')}
            <input type="tel" value={form.phone} maxLength={32} onChange={(event) => setForm({ ...form, phone: event.target.value })} />
          </label>
        </fieldset>
        <button className="primary-button compact profile-save" disabled={busy}>
          {t('pages.saveProfile')}
        </button>
      </form>
      <details
        id="security"
        className="security-accordion"
        open={securityOpen}
        onToggle={(event) => {
          const open = (event.currentTarget as HTMLDetailsElement).open
          if (requiresPasswordSetup && !open) setSecurityOpen(true)
          else setSecurityOpen(open)
        }}
      >
        <summary>{requiresPasswordSetup ? t('pages.requiredPassword') : t('pages.securityChangePassword')}</summary>
        <form className="profile-form password-form" onSubmit={(event) => void changePassword(event)}>
          {!requiresPasswordSetup && (
            <label>
              {t('pages.currentPassword')}
              <input type="password" autoComplete="current-password" value={currentPassword} onChange={(event) => setCurrentPassword(event.target.value)} required />
            </label>
          )}
          <label>
            {t('pages.newPassword')}
            <input type="password" autoComplete="new-password" minLength={12} maxLength={128} value={newPassword} onChange={(event) => setNewPassword(event.target.value)} required />
          </label>
          <label>
            {t('pages.confirmNewPassword')}
            <input
              type="password"
              autoComplete="new-password"
              minLength={12}
              maxLength={128}
              value={newPasswordConfirm}
              onChange={(event) => setNewPasswordConfirm(event.target.value)}
              aria-invalid={Boolean(newPasswordConfirm && newPassword !== newPasswordConfirm)}
              required
            />
          </label>
          {newPasswordConfirm && newPassword !== newPasswordConfirm && (
            <p className="password-hint invalid" role="alert">
              {t('pages.passwordsDoNotMatch')}
            </p>
          )}
          <button className="primary-button compact profile-save" disabled={busy || newPassword !== newPasswordConfirm}>
            {requiresPasswordSetup ? t('pages.setPassword') : t('pages.updatePassword')}
          </button>
        </form>
      </details>
      {googleAvailable && (
        <button
          className="recovery-link"
          disabled={Boolean(profile.google_linked)}
          onClick={() => {
            window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/link/start`
          }}
        >
          {profile.google_linked ? t('pages.linked') : t('pages.linkGoogle')}
        </button>
      )}
    </section>
  )
}
