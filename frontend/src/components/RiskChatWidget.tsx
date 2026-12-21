import { useEffect, useRef, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { MessageSquare, Send, Sparkles, X } from 'lucide-react'
import { api } from '../api'
import type { RiskChatContext } from '../types'
import { errorMessage } from '../utils/security'

export function RiskChatWidget({ context, engine }: { context: RiskChatContext | null; engine: 'GEMINI AI' }) {
  const { t, i18n } = useTranslation()
  const adminMode = window.location.pathname.startsWith('/admin/')
  const [open, setOpen] = useState(false)
  const [input, setInput] = useState('')
  const [messages, setMessages] = useState<{ role: 'user' | 'assistant'; text: string }[]>([])
  const [suggestions, setSuggestions] = useState<string[]>([])
  const [thinking, setThinking] = useState(false)
  const generation = useRef(0)
  const chatLogRef = useRef<HTMLDivElement>(null)
  const dragOrigin = useRef<{ x: number; y: number; left: number; top: number } | null>(null)
  const resizeOrigin = useRef<{ x: number; y: number; left: number; top: number; width: number; height: number; edge: string } | null>(null)
  const [position, setPosition] = useState<{ left: number; top: number } | null>(null)
  const [size, setSize] = useState<{ width: number; height: number } | null>(null)

  useEffect(() => {
    if (open && chatLogRef.current) {
      chatLogRef.current.scrollTop = chatLogRef.current.scrollHeight
    }
  }, [messages, open])

  function openingSuggestions() {
    if (context) {
      if (context.action === 'STEP_UP' || context.action === 'BLOCK') {
        return [t('chat.suggestionWhyDecision'), t('chat.suggestionRiskSignals'), t('chat.suggestionImproveSecurity')]
      }
      return [t('chat.suggestionRiskScore'), t('chat.suggestionRiskSignals'), t('chat.suggestionImproveSecurity')]
    }
    return [t('chat.suggestionPasskey'), t('chat.suggestionManageDevices'), t('chat.suggestionAccountSecurity')]
  }

  async function submitQuestion(value: string) {
    if (!value.trim() || thinking) return
    const question = value.trim()
    const requestGeneration = ++generation.current
    setMessages((current) => [...current.slice(-98), { role: 'user', text: question }])
    setInput('')
    setSuggestions([])
    setThinking(true)
    try {
      const response = await api.post<{ answer: string; suggested_questions?: string[] }>('/risk/chat', {
        question: (i18n.language === 'vi' ? `Hãy luôn trả lời bằng tiếng Việt. Câu hỏi: ${question}` : question).slice(0, 1000),
        history: messages.slice(-12).map(({ role, text }) => ({ role, content: text })),
      })
      if (requestGeneration === generation.current) {
        setMessages((current) => [...current.slice(-99), { role: 'assistant', text: response.data.answer }])
        const generated = response.data.suggested_questions?.filter((item) => typeof item === 'string' && item.trim()).slice(0, 3) ?? []
        setSuggestions(generated.length === 3 ? generated : openingSuggestions())
      }
    } catch (error) {
      if (requestGeneration === generation.current) {
        setMessages((current) => [...current.slice(-99), { role: 'assistant', text: errorMessage(error) }])
        setSuggestions(openingSuggestions())
      }
    } finally {
      if (requestGeneration === generation.current) setThinking(false)
    }
  }

  function sendMessage(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    void submitQuestion(input)
  }

  function openChat() {
    if (messages.length === 0) setSuggestions(openingSuggestions())
    setOpen(true)
  }

  function closeChat() {
    generation.current += 1
    setThinking(false)
    setOpen(false)
  }

  function startDragging(event: React.PointerEvent<HTMLDivElement>) {
    if ((event.target as HTMLElement).closest('button')) return
    const rect = event.currentTarget.closest('aside')?.getBoundingClientRect()
    if (!rect) return
    event.currentTarget.setPointerCapture(event.pointerId)
    dragOrigin.current = { x: event.clientX, y: event.clientY, left: rect.left, top: rect.top }
  }

  function dragChat(event: React.PointerEvent<HTMLDivElement>) {
    if (!dragOrigin.current) return
    const origin = dragOrigin.current
    const rect = event.currentTarget.closest('aside')?.getBoundingClientRect()
    const width = rect?.width ?? 380
    const height = rect?.height ?? 440
    setPosition({
      left: Math.max(0, Math.min(window.innerWidth - width, origin.left + event.clientX - origin.x)),
      top: Math.max(0, Math.min(window.innerHeight - height, origin.top + event.clientY - origin.y)),
    })
  }

  function startResizing(event: React.PointerEvent<HTMLDivElement>) {
    event.preventDefault()
    event.stopPropagation()
    const rect = event.currentTarget.closest('aside')?.getBoundingClientRect()
    if (!rect) return
    event.currentTarget.setPointerCapture(event.pointerId)
    resizeOrigin.current = {
      x: event.clientX,
      y: event.clientY,
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      edge: event.currentTarget.dataset.edge ?? 'se',
    }
  }

  function resizeChat(event: React.PointerEvent<HTMLDivElement>) {
    const origin = resizeOrigin.current
    if (!origin) return
    event.preventDefault()
    const dx = event.clientX - origin.x
    const dy = event.clientY - origin.y
    const minWidth = 300
    const minHeight = 260
    let width = origin.width
    let height = origin.height
    let left = origin.left
    let top = origin.top
    if (origin.edge.includes('e')) width = Math.min(window.innerWidth - left, Math.max(minWidth, origin.width + dx))
    if (origin.edge.includes('s')) height = Math.min(window.innerHeight - top, Math.max(minHeight, origin.height + dy))
    if (origin.edge.includes('w')) {
      width = Math.min(origin.left + origin.width, Math.max(minWidth, origin.width - dx))
      left = origin.left + origin.width - width
    }
    if (origin.edge.includes('n')) {
      height = Math.min(origin.top + origin.height, Math.max(minHeight, origin.height - dy))
      top = origin.top + origin.height - height
    }
    setSize({ width, height })
    setPosition({ left, top })
  }

  if (!sessionStorage.getItem('session_token')) return null

  return (
    <>
      {!open && (
        <button
          type="button"
          className={`login-risk-chat-launcher${adminMode ? ' admin-chat-launcher' : ''}`}
          aria-label={t('chat.open')}
          title={t('chat.open')}
          onClick={openChat}
        >
          <MessageSquare size={22} />
        </button>
      )}
      {open && (
        <aside
          className={`login-risk-chat-widget${adminMode ? ' admin-chat-widget' : ''}`}
          aria-label={t('chat.title')}
          style={{
            ...(position ? { left: position.left, top: position.top, right: 'auto', bottom: 'auto' } : {}),
            ...(size ? { width: size.width, height: size.height } : {}),
          }}
        >
          <div
            className="login-risk-chat-heading"
            onPointerDown={startDragging}
            onPointerMove={dragChat}
            onPointerUp={() => {
              dragOrigin.current = null
            }}
            onPointerCancel={() => {
              dragOrigin.current = null
            }}
          >
            <div className="fg-chat-title-row">
              <Sparkles size={15} />
              <div>
                <strong>{t('chat.title')}</strong>
                <span>{context ? t('chat.riskHelp', { engine }) : t('chat.securityHelp', { engine })}</span>
              </div>
            </div>
            <button type="button" aria-label={t('chat.close')} title={t('chat.close')} onClick={closeChat}>
              <X size={15} />
            </button>
          </div>
          <div ref={chatLogRef} className="login-risk-chat-log" role="log" aria-live="polite">
            {messages.length === 0 && <p className="risk-chat-welcome">{context ? t('chat.riskWelcome') : t('chat.securityWelcome')}</p>}
            {messages.map((chatMessage, index) => (
              <p key={`${index}-${chatMessage.role}`} className={`risk-chat-message ${chatMessage.role}`}>
                <strong>{chatMessage.role === 'user' ? t('chat.user') : t('chat.assistant')}</strong>
                {chatMessage.text}
              </p>
            ))}
            {thinking && (
              <p className="risk-chat-message assistant thinking" role="status">
                <strong>{t('chat.assistant')}</strong>
                <span>
                  <span className="thinking-dots">...</span>
                </span>
              </p>
            )}
            {suggestions.length > 0 && !thinking && (
              <div className="risk-chat-suggestions" aria-label={t('chat.suggestions')}>
                <span>{t('chat.suggestions')}</span>
                {suggestions.map((question) => (
                  <button key={question} type="button" onClick={() => void submitQuestion(question)}>
                    {question}
                  </button>
                ))}
              </div>
            )}
          </div>
          <form className="risk-chat-form" onSubmit={sendMessage}>
            <input
              aria-label={t('chat.input')}
              value={input}
              onChange={(event) => setInput(event.target.value)}
              placeholder={t('chat.placeholder')}
              maxLength={1000}
              disabled={thinking}
            />
            <button type="submit" disabled={!input.trim() || thinking} aria-label={t('chat.send')}>
              <Send size={14} />
            </button>
          </form>
          {['n', 'e', 's', 'w', 'ne', 'nw', 'se', 'sw'].map((edge) => (
            <div
              key={edge}
              className={`risk-chat-resizer ${edge}`}
              data-edge={edge}
              role="separator"
              aria-label={t('chat.resize')}
              onPointerDown={startResizing}
              onPointerMove={resizeChat}
              onPointerUp={() => {
                resizeOrigin.current = null
              }}
              onPointerCancel={() => {
                resizeOrigin.current = null
              }}
            />
          ))}
        </aside>
      )}
    </>
  )
}
