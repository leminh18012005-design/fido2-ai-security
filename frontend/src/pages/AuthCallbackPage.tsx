import { Shield } from 'lucide-react'
import { motion, useReducedMotion } from 'framer-motion'

export function AuthCallbackPage() {
  const reduced = useReducedMotion()
  return (
    <div className="fg-callback-shell">
      <div className="fg-ambient-bg" aria-hidden="true">
        <img src="/images/dashboard-mesh.webp" alt="" className="fg-ambient-mesh" />
        <div className="fg-ambient-orb fg-ambient-orb-1" />
        <div className="fg-ambient-orb fg-ambient-orb-2" />
      </div>
      <div className="fg-callback-stage" role="status" aria-label="Loading">
        <motion.div
          className="fg-callback-ring"
          animate={reduced ? undefined : { rotate: 360 }}
          transition={reduced ? undefined : { duration: 2.6, repeat: Infinity, ease: 'linear' }}
        />
        <motion.div
          className="fg-callback-pulse"
          animate={reduced ? undefined : { scale: [1, 1.18, 1], opacity: [0.45, 0.15, 0.45] }}
          transition={reduced ? undefined : { duration: 2.2, repeat: Infinity, ease: 'easeInOut' }}
        />
        <div className="fg-callback-core">
          <Shield size={28} />
        </div>
      </div>
    </div>
  )
}
