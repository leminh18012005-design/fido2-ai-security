import { useState } from 'react'
import { HelpCircle } from 'lucide-react'

export function Tooltip({ text }: { text: string }) {
  const [open, setOpen] = useState(false)
  if (!text) return null
  return (
    <span
      className="fg-tooltip-wrap"
      onMouseEnter={() => setOpen(true)}
      onMouseLeave={() => setOpen(false)}
    >
      <button
        type="button"
        className="fg-tooltip-btn"
        aria-label={text}
        aria-expanded={open}
        onClick={(e) => {
          e.stopPropagation()
          setOpen((v) => !v)
        }}
        onBlur={() => setOpen(false)}
      >
        <HelpCircle size={13} />
      </button>
      {open && (
        <span role="tooltip" className="fg-tooltip-box">
          {text}
        </span>
      )}
    </span>
  )
}
