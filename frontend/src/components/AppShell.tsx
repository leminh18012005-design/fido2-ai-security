import { useState, type ReactNode } from 'react'
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion'
import { LogOut, Menu, Shield, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import LanguageSwitcher from '../LanguageSwitcher'
import { NotificationBell } from '../NotificationCenter'
import { readLoginRiskData } from '../utils/security'
import { HeaderRiskBadge } from './HeaderRiskBadge'
import { ThemeSwitcher } from './ThemeSwitcher'

export type NavItem = {
  path: string
  label: string
  icon: ReactNode
  disabled?: boolean
  matchPaths?: string[]
  group?: string
}

type AppShellProps = {
  admin?: boolean
  path: string
  title: string
  navItems: NavItem[]
  onNavigate: (path: string) => void
  onSignOut: () => Promise<void>
  headerAction?: ReactNode
  banner?: ReactNode
  children: ReactNode
}

export function AppShell({
  admin = false,
  path,
  title,
  navItems,
  onNavigate,
  onSignOut,
  headerAction,
  banner,
  children,
}: AppShellProps) {
  const { t } = useTranslation()
  const reduced = useReducedMotion()
  const [mobileNavOpen, setMobileNavOpen] = useState(false)

  const homePath = admin ? '/admin/dashboard' : '/dashboard'
  const isActive = (item: NavItem) => item.path === path || Boolean(item.matchPaths?.includes(path))

  const go = (nextPath: string) => {
    setMobileNavOpen(false)
    onNavigate(nextPath)
  }

  return (
    <div className={`fg-shell ${admin ? 'fg-shell-admin' : ''}`}>
      <div className="fg-ambient-bg" aria-hidden="true">
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-ambient-mesh" />
        <div className="fg-ambient-orb fg-ambient-orb-1" />
        <div className="fg-ambient-orb fg-ambient-orb-2" />
      </div>

      <header className="fg-topbar">
        <div className="fg-topbar-left">
          <button
            type="button"
            className="fg-mobile-menu-btn"
            onClick={() => setMobileNavOpen((v) => !v)}
            aria-label="Menu"
          >
            {mobileNavOpen ? <X size={18} /> : <Menu size={18} />}
          </button>
          <a
            className="fg-brand"
            href={homePath}
            onClick={(e) => {
              e.preventDefault()
              go(homePath)
            }}
          >
            <span className="fg-brand-mark">
              <Shield size={16} />
            </span>
            <span className="fg-brand-text">
              FIDO<span>GUARD</span>
            </span>
          </a>
        </div>

        <div className="fg-topbar-right">
          <HeaderRiskBadge riskData={readLoginRiskData()} />
          <NotificationBell admin={admin} onNavigate={go} />
          <LanguageSwitcher />
          <ThemeSwitcher />
          <button
            type="button"
            className="fg-icon-pill fg-signout-btn"
            onClick={() => void onSignOut()}
            title={t('common.signOut')}
            aria-label={t('common.signOut')}
          >
            <LogOut size={15} />
            <span className="fg-signout-label">{t('common.signOut')}</span>
          </button>
        </div>
      </header>

      <div className="fg-body">
        <aside className={`fg-sidebar ${mobileNavOpen ? 'is-open' : ''}`}>
          <nav className="fg-nav" aria-label={admin ? t('nav.admin') : t('pages.account')}>
            {navItems.map((item, idx) => {
              const active = isActive(item)
              const prevGroup = idx > 0 ? navItems[idx - 1].group : undefined
              const showGroup = Boolean(item.group && item.group !== prevGroup)
              return (
                <div key={item.path} className="fg-nav-slot">
                  {showGroup && <span className="fg-nav-group">{item.group}</span>}
                  <button
                    type="button"
                    disabled={item.disabled}
                    onClick={() => go(item.path)}
                    className={`fg-nav-item ${active ? 'is-active' : ''}`}
                  >
                    {active && (
                      <motion.span
                        layoutId={`fg-nav-active-${admin ? 'admin' : 'user'}`}
                        className="fg-nav-active-bg"
                        transition={{ duration: reduced ? 0 : 0.22, ease: 'easeOut' }}
                      />
                    )}
                    <span className="fg-nav-icon">{item.icon}</span>
                    <span className="fg-nav-label">{item.label}</span>
                  </button>
                </div>
              )
            })}
          </nav>
        </aside>

        {mobileNavOpen && <div className="fg-sidebar-backdrop" onClick={() => setMobileNavOpen(false)} />}

        <main className="fg-main">
          <div className="fg-page-head">
            <h1>{title}</h1>
            {headerAction && <div className="fg-page-actions">{headerAction}</div>}
          </div>
          {banner}
          <AnimatePresence mode="wait">
            <motion.div
              key={path}
              initial={reduced ? { opacity: 1 } : { opacity: 0, y: 8 }}
              animate={{ opacity: 1, y: 0 }}
              exit={reduced ? { opacity: 0 } : { opacity: 0, y: -6 }}
              transition={{ duration: reduced ? 0.01 : 0.22, ease: 'easeOut' }}
              className="fg-page-content"
            >
              {children}
            </motion.div>
          </AnimatePresence>
        </main>
      </div>
    </div>
  )
}
