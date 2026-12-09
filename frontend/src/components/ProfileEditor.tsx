import { useEffect, useState } from 'react'
import { Camera, CheckCircle2, Eye, EyeOff, KeyRound, Mail, Save, User } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { api } from '../api'
import { Badge, Button, Card } from './ui'
import { useToast } from '../context/ToastContext'
import { errorMessage } from '../utils/security'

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
  const [displayName, setDisplayName] = useState(() => String(profile.display_name ?? ''))
  const [preview, setPreview] = useState('')
  const [busy, setBusy] = useState(false)
  const [currentPassword, setCurrentPassword] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [newPasswordConfirm, setNewPasswordConfirm] = useState('')
  const [showPwd, setShowPwd] = useState(false)

  useEffect(() => {
    api
      .get('/auth/features')
      .then((response) => setGoogleAvailable(Boolean(response.data.google)))
      .catch(() => setGoogleAvailable(false))
  }, [])

  async function saveProfile(event: React.FormEvent) {
    event.preventDefault()
    setBusy(true)
    try {
      await api.patch('/profile', { display_name: displayName.trim() })
      pushToast(t('pages.profileSaved'), 'success')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  async function uploadAvatar(file?: File) {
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
      if (!response.data.requires_password_setup) onPasswordSetupComplete()
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    } finally {
      setBusy(false)
    }
  }

  const avatarSrc = preview || (profile.avatar_url ? `${apiBaseUrl}${String(profile.avatar_url)}` : '')
  const initials =
    displayName
      .split(/\s+/)
      .filter(Boolean)
      .slice(0, 2)
      .map((p) => p[0]?.toUpperCase() ?? '')
      .join('') || 'FG'

  return (
    <div className="fg-profile-grid">
      {/* Left Card: Identity, Avatar & Google Link */}
      <Card delay={0}>
        <div className="fg-card-head-row">
          <span className="fg-card-title">{t('dash.account')}</span>
          {Boolean(profile.google_linked) && (
            <Badge tone="low" icon={<CheckCircle2 size={12} />}>
              Google
            </Badge>
          )}
        </div>

        <form className="fg-form-stack" onSubmit={(e) => void saveProfile(e)}>
          <div className="fg-profile-avatar-stage">
            <label className="fg-avatar-upload" title={t('sec.uploadPhoto')}>
              {avatarSrc ? (
                <img className="fg-profile-avatar" src={avatarSrc} alt={t('pages.avatar')} />
              ) : (
                <span className="fg-profile-avatar fg-avatar-fallback">{initials}</span>
              )}
              <span className="fg-avatar-cam">
                <Camera size={15} />
              </span>
              <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => void uploadAvatar(e.target.files?.[0])} hidden />
            </label>
          </div>

          <label className="fg-field">
            <span>{t('pages.displayName')}</span>
            <div className="fg-input-wrap">
              <input value={displayName} maxLength={100} onChange={(e) => setDisplayName(e.target.value)} required />
            </div>
          </label>

          <label className="fg-field">
            <span>{t('pages.loginEmail')}</span>
            <div className="fg-input-wrap">
              <input value={String(profile.email ?? '')} disabled />
              <span className="fg-eye-btn" aria-hidden="true">
                <Mail size={14} />
              </span>
            </div>
          </label>

          <div className="fg-profile-actions">
            <Button type="submit" variant="primary" loading={busy} icon={<Save size={15} />}>
              {t('common.save')}
            </Button>
            {googleAvailable && (
              <Button
                variant="secondary"
                disabled={Boolean(profile.google_linked)}
                icon={<User size={15} />}
                onClick={() => {
                  window.location.href = `${import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000'}/auth/google/link/start`
                }}
              >
                {profile.google_linked ? t('pages.linked') : t('pages.linkGoogle')}
              </Button>
            )}
          </div>
        </form>
      </Card>

      {/* Right Card: Security Password Form */}
      <Card delay={0.08}>
        <div className="fg-card-head-row">
          <span className="fg-card-title">{t('sec.securityPassword')}</span>
          <KeyRound size={16} className="fg-accent-icon" />
        </div>

        <form className="fg-form-stack" onSubmit={(e) => void changePassword(e)}>
          {!requiresPasswordSetup && (
            <label className="fg-field">
              <span>{t('pages.currentPassword')}</span>
              <div className="fg-input-wrap">
                <input type={showPwd ? 'text' : 'password'} autoComplete="current-password" value={currentPassword} onChange={(e) => setCurrentPassword(e.target.value)} required />
                <button type="button" className="fg-eye-btn" onClick={() => setShowPwd((v) => !v)} aria-label={showPwd ? t('auth.hidePassword') : t('auth.showPassword')}>
                  {showPwd ? <EyeOff size={15} /> : <Eye size={15} />}
                </button>
              </div>
            </label>
          )}

          <label className="fg-field">
            <span>{t('pages.newPassword')}</span>
            <input type={showPwd ? 'text' : 'password'} autoComplete="new-password" minLength={12} maxLength={128} value={newPassword} onChange={(e) => setNewPassword(e.target.value)} required />
          </label>

          <label className="fg-field">
            <span>{t('pages.confirmNewPassword')}</span>
            <input
              type={showPwd ? 'text' : 'password'}
              autoComplete="new-password"
              minLength={12}
              maxLength={128}
              value={newPasswordConfirm}
              onChange={(e) => setNewPasswordConfirm(e.target.value)}
              aria-invalid={Boolean(newPasswordConfirm && newPassword !== newPasswordConfirm)}
              required
            />
          </label>

          {newPasswordConfirm && newPassword !== newPasswordConfirm && (
            <p className="fg-inline-error" role="alert">
              {t('pages.passwordsDoNotMatch')}
            </p>
          )}

          <Button type="submit" variant="primary" loading={busy} disabled={!newPassword || newPassword !== newPasswordConfirm} icon={<KeyRound size={15} />}>
            {requiresPasswordSetup ? t('pages.setPassword') : t('pages.updatePassword')}
          </Button>
        </form>
      </Card>
    </div>
  )
}
