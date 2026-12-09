import type { ReactNode } from 'react'
import { motion, useReducedMotion } from 'framer-motion'

type CardProps = {
  children: ReactNode
  className?: string
  hover?: boolean
  delay?: number
  onClick?: () => void
}

export function Card({ children, className = '', hover = false, delay = 0, onClick }: CardProps) {
  const reduced = useReducedMotion()
  return (
    <motion.section
      initial={reduced ? false : { opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.28, delay, ease: 'easeOut' }}
      onClick={onClick}
      className={`fg-card ${hover ? 'fg-card-hover' : ''} ${onClick ? 'fg-card-clickable' : ''} ${className}`.trim()}
    >
      {children}
    </motion.section>
  )
}
