import { createContext, useCallback, useContext, useState, type ReactNode } from 'react'
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion'
import { AlertTriangle, CheckCircle2, Info, ShieldAlert, X } from 'lucide-react'

export type ToastTone = 'success' | 'error' | 'warning' | 'info'

export type ToastItem = {
  id: string
  message: string
  tone: ToastTone
}

type ToastContextValue = {
  pushToast: (message: string, tone?: ToastTone) => void
}

const ToastContext = createContext<ToastContextValue>({
  pushToast: () => undefined,
})

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<ToastItem[]>([])
  const reduced = useReducedMotion()

  const dismiss = useCallback((id: string) => {
    setToasts((current) => current.filter((item) => item.id !== id))
  }, [])

  const pushToast = useCallback(
    (message: string, tone: ToastTone = 'info') => {
      const clean = message.trim()
      if (!clean) return
      const id = `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`
      setToasts((current) => [...current.slice(-3), { id, message: clean, tone }])
      window.setTimeout(() => dismiss(id), 4200)
    },
    [dismiss],
  )

  const iconFor = (tone: ToastTone) => {
    if (tone === 'success') return <CheckCircle2 size={18} />
    if (tone === 'error') return <ShieldAlert size={18} />
    if (tone === 'warning') return <AlertTriangle size={18} />
    return <Info size={18} />
  }

  return (
    <ToastContext.Provider value={{ pushToast }}>
      {children}
      <div className="fg-toast-stack" role="region" aria-live="polite">
        <AnimatePresence>
          {toasts.map((toast) => (
            <motion.div
              key={toast.id}
              initial={reduced ? { opacity: 1 } : { opacity: 0, x: 32, scale: 0.96 }}
              animate={{ opacity: 1, x: 0, scale: 1 }}
              exit={reduced ? { opacity: 0 } : { opacity: 0, x: 32, scale: 0.96 }}
              transition={{ duration: 0.24, ease: 'easeOut' }}
              className={`fg-toast fg-toast-${toast.tone}`}
            >
              <span className="fg-toast-icon">{iconFor(toast.tone)}</span>
              <span className="fg-toast-msg">{toast.message}</span>
              <button type="button" className="fg-toast-close" onClick={() => dismiss(toast.id)} aria-label="Close">
                <X size={14} />
              </button>
            </motion.div>
          ))}
        </AnimatePresence>
      </div>
    </ToastContext.Provider>
  )
}

export function useToast() {
  return useContext(ToastContext)
}
