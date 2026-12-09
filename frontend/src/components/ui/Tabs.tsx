import { useId, type ReactNode } from 'react'
import { motion, useReducedMotion } from 'framer-motion'

export type TabItem = {
  id: string
  label: string
  icon?: ReactNode
  badge?: number | string
}

type TabsProps = {
  items: TabItem[]
  activeId: string
  onChange: (id: string) => void
  className?: string
}

export function Tabs({ items, activeId, onChange, className = '' }: TabsProps) {
  const layoutId = useId()
  const reduced = useReducedMotion()

  return (
    <div className={`fg-tabs ${className}`.trim()} role="tablist">
      {items.map((item) => {
        const active = item.id === activeId
        return (
          <button
            key={item.id}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => onChange(item.id)}
            className={`fg-tab ${active ? 'is-active' : ''}`}
          >
            {active && (
              <motion.span
                layoutId={`fg-tab-pill-${layoutId}`}
                className="fg-tab-pill"
                transition={{ duration: reduced ? 0 : 0.22, ease: 'easeOut' }}
              />
            )}
            <span className="fg-tab-inner">
              {item.icon}
              <span>{item.label}</span>
              {item.badge !== undefined && <small className="fg-tab-badge">{item.badge}</small>}
            </span>
          </button>
        )
      })}
    </div>
  )
}
