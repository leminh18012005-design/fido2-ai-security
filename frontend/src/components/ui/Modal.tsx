import { useEffect, type ReactNode } from 'react'
import { AnimatePresence, motion, useReducedMotion } from 'framer-motion'
import { X } from 'lucide-react'

type ModalProps = {
  open: boolean
  onClose: () => void
  title: string
  icon?: ReactNode
  children: ReactNode
  maxWidth?: number
}

export function Modal({ open, onClose, title, icon, children, maxWidth = 480 }: ModalProps) {
  const reduced = useReducedMotion()

  useEffect(() => {
    if (!open) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [open, onClose])

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="fg-overlay"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: reduced ? 0.01 : 0.2 }}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) onClose()
          }}
        >
          <motion.section
            role="dialog"
            aria-modal="true"
            aria-label={title}
            style={{ width: `min(100%, ${maxWidth}px)` }}
            className="fg-modal"
            initial={reduced ? { opacity: 1 } : { opacity: 0, scale: 0.96, y: 12 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={reduced ? { opacity: 0 } : { opacity: 0, scale: 0.96, y: 12 }}
            transition={{ duration: reduced ? 0.01 : 0.22, ease: 'easeOut' }}
          >
            <header className="fg-modal-head">
              <div className="fg-modal-title">
                {icon && <span className="fg-modal-icon">{icon}</span>}
                <h2>{title}</h2>
              </div>
              <button type="button" className="fg-icon-btn" onClick={onClose} aria-label="Close">
                <X size={16} />
              </button>
            </header>
            <div className="fg-modal-body">{children}</div>
          </motion.section>
        </motion.div>
      )}
    </AnimatePresence>
  )
}
