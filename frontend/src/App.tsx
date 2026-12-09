import { useEffect, useState, type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { api } from './api'
import { RiskChatWidget } from './components/RiskChatWidget'
import { Skeleton } from './components/ui'
import { ThemeProvider } from './context/ThemeContext'
import { ToastProvider, useToast } from './context/ToastContext'
import { AdminConsole } from './pages/AdminConsole'
import { AdminSetupPage } from './pages/AdminSetupPage'
import { AuthCallbackPage } from './pages/AuthCallbackPage'
import { PublicAuthPage } from './pages/PublicAuthPage'
import { RecoveryPage } from './pages/RecoveryPage'
import { UserConsole } from './pages/UserConsole'
import type { RiskChatContext } from './types'
import { errorMessage, isProtectedPath, localizeRuntimeMessage } from './utils/security'

function AppPage({ children, chatContext, engine }: { children: ReactNode; chatContext: RiskChatContext | null; engine: 'GEMINI AI' }) {
  return (
    <>
      {children}
      <RiskChatWidget context={chatContext} engine={engine} />
    </>
  )
}

function Application() {
  const { t } = useTranslation()
  const { pushToast } = useToast()
  const [path, setPath] = useState(window.location.pathname)
  const [authChecking, setAuthChecking] = useState(() => isProtectedPath(window.location.pathname))
  const [chatContext, setChatContext] = useState<RiskChatContext | null>(null)
  const [activeSession, setActiveSession] = useState(sessionStorage.getItem('session_id') ?? '')
  const [googleAvailable, setGoogleAvailable] = useState(false)
  const [riskEngine] = useState<'GEMINI AI'>('GEMINI AI')
  const [requiresPasswordSetup, setRequiresPasswordSetup] = useState(false)

  useEffect(() => {
    api
      .get('/auth/features')
      .then((response) => setGoogleAvailable(Boolean(response.data.google)))
      .catch(() => setGoogleAvailable(false))
  }, [])

  useEffect(() => {
    const onPopState = () => setPath(window.location.pathname)
    window.addEventListener('popstate', onPopState)
    return () => window.removeEventListener('popstate', onPopState)
  }, [])

  useEffect(() => {
    if (path === '/alerts') {
      window.history.replaceState({}, '', '/security')
      setPath('/security')
    } else if (path === '/admin/risk-policies' || path === '/admin/security-policies') {
      window.history.replaceState({}, '', '/admin/policies')
      setPath('/admin/policies')
    }
  }, [path])

  useEffect(() => {
    if (window.location.pathname !== '/auth/callback') return
    api
      .get('/auth/me')
      .then((response) => {
        if (response.data.session_id) {
          sessionStorage.setItem('session_id', response.data.session_id)
          setActiveSession(response.data.session_id)
        }
        const needsSetup = Boolean(response.data.requires_password_setup)
        setRequiresPasswordSetup(needsSetup)
        const target = needsSetup ? (response.data.role === 'admin' ? '/admin/profile' : '/profile') : response.data.role === 'admin' ? '/admin/dashboard' : '/dashboard'
        window.history.replaceState({}, '', target)
        setAuthChecking(isProtectedPath(target))
        setPath(target)
        pushToast(new URLSearchParams(window.location.search).get('linked') ? t('pages.linked') : t('pages.success'), 'success')
      })
      .catch((error) => {
        window.history.replaceState({}, '', '/login')
        setPath('/login')
        pushToast(errorMessage(error), 'error')
      })
  }, [pushToast, t])

  useEffect(() => {
    if (!isProtectedPath(path)) {
      setAuthChecking(false)
      return
    }
    let alive = true
    setAuthChecking(true)
    api
      .get('/auth/me')
      .then((response) => {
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
          pushToast(localizeRuntimeMessage('Administrator access is required.'), 'error')
        } else if (needsSetup) {
          const setupPath = response.data.role === 'admin' ? '/admin/profile' : '/profile'
          if (path !== setupPath) {
            window.history.replaceState({}, '', setupPath)
            setPath(setupPath)
          }
        }
      })
      .catch((error) => {
        if (!alive) return
        sessionStorage.removeItem('session_token')
        sessionStorage.removeItem('session_id')
        setActiveSession('')
        setRequiresPasswordSetup(false)
        window.history.replaceState({}, '', '/login')
        setPath('/login')
        pushToast(errorMessage(error), 'error')
      })
      .finally(() => {
        if (alive) setAuthChecking(false)
      })
    return () => {
      alive = false
    }
  }, [activeSession, path, pushToast])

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
    setPath(nextPath)
  }

  async function logout() {
    if (!activeSession) return
    try {
      await api.post('/auth/passkey/logout', { session_id: activeSession })
      sessionStorage.removeItem('session_token')
      sessionStorage.removeItem('session_id')
      sessionStorage.removeItem('login_risk_data')
      setActiveSession('')
      setRequiresPasswordSetup(false)
      setChatContext(null)
      pushToast(localizeRuntimeMessage('Session revoked. You are signed out.'), 'info')
      navigate('/login')
    } catch (error) {
      pushToast(errorMessage(error), 'error')
    }
  }

  if (isProtectedPath(path) && authChecking) {
    return (
      <div className="fg-auth-loading">
        <Skeleton variant="card" count={2} />
      </div>
    )
  }

  if (path === '/auth/callback') {
    return <AuthCallbackPage />
  }

  if (path === '/recovery') {
    return (
      <AppPage chatContext={chatContext} engine={riskEngine}>
        <RecoveryPage onBack={() => navigate('/login')} />
      </AppPage>
    )
  }

  if (path === '/admin/setup') {
    return (
      <AppPage chatContext={chatContext} engine={riskEngine}>
        <AdminSetupPage onBack={() => navigate('/login')} />
      </AppPage>
    )
  }

  if (path.startsWith('/admin/')) {
    return (
      <AppPage chatContext={chatContext} engine={riskEngine}>
        <AdminConsole
          path={path}
          onNavigate={navigate}
          onSignOut={logout}
          requiresPasswordSetup={requiresPasswordSetup}
          onPasswordSetupComplete={() => setRequiresPasswordSetup(false)}
        />
      </AppPage>
    )
  }

  if (['/dashboard', '/passkeys', '/devices', '/sessions', '/security', '/security-center', '/alerts', '/profile', '/notifications'].includes(path)) {
    return (
      <AppPage chatContext={chatContext} engine={riskEngine}>
        <UserConsole
          path={path}
          onNavigate={navigate}
          onSignOut={logout}
          requiresPasswordSetup={requiresPasswordSetup}
          onPasswordSetupComplete={() => setRequiresPasswordSetup(false)}
        />
      </AppPage>
    )
  }

  return (
    <AppPage chatContext={chatContext} engine={riskEngine}>
      <PublicAuthPage
        googleAvailable={googleAvailable}
        riskEngine={riskEngine}
        activeSession={activeSession}
        onSessionChange={setActiveSession}
        onRequiresPasswordSetup={setRequiresPasswordSetup}
        onChatContext={setChatContext}
        onNavigate={navigate}
        onLogout={logout}
      />
    </AppPage>
  )
}

export default function App() {
  return (
    <ThemeProvider>
      <ToastProvider>
        <Application />
      </ToastProvider>
    </ThemeProvider>
  )
}
