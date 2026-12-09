import type { ReactNode } from 'react'

type EmptyStateProps = {
  title: string
  icon?: ReactNode
  image?: string
  action?: ReactNode
}

export function EmptyState({ title, icon, image = '/images/empty-state.webp', action }: EmptyStateProps) {
  return (
    <div className="fg-empty">
      <div className="fg-empty-media">
        <img src={image} alt="" loading="lazy" className="fg-empty-img" />
        {icon && <span className="fg-empty-icon">{icon}</span>}
      </div>
      <strong>{title}</strong>
      {action && <div className="fg-empty-action">{action}</div>}
    </div>
  )
}
