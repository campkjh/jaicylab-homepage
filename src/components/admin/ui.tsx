import type { ProjectStatus } from '@/lib/types'
import { STATUS_LABEL } from '@/lib/types'

const STATUS_STYLE: Record<ProjectStatus, string> = {
  planning: 'bg-slate-500/20 text-slate-300',
  in_progress: 'bg-emerald-500/15 text-emerald-200',
  review: 'bg-amber-500/15 text-amber-200',
  done: 'bg-blue-500/15 text-blue-200',
  paused: 'bg-zinc-500/20 text-zinc-400',
}

export function StatusBadge({ status }: { status: ProjectStatus }) {
  return (
    <span className={`ad-tag ${STATUS_STYLE[status] ?? STATUS_STYLE.planning}`}>
      {STATUS_LABEL[status] ?? status}
    </span>
  )
}

export function ProgressBar({ value, className = '' }: { value: number; className?: string }) {
  const v = Math.min(100, Math.max(0, value))
  return (
    <div className={`h-1.5 w-full overflow-hidden rounded-full bg-line ${className}`}>
      <div className="h-full rounded-full bg-brand transition-[width] duration-500" style={{ width: `${v}%` }} />
    </div>
  )
}

/** 판 안 한 화면 — 머리(PageHead) + 본문(desk 의 Split) */
export function PageContainer({ children }: { children: React.ReactNode }) {
  return <div className="ad-page">{children}</div>
}

export function SectionTitle({ children, count }: { children: React.ReactNode; count?: number }) {
  return (
    <h2 className="ad-h flex items-center gap-1.5">
      {children}
      {typeof count === 'number' && <span className="font-medium text-ink-muted">{count}</span>}
    </h2>
  )
}

export function EmptyState({ children }: { children: React.ReactNode }) {
  return (
    <div className="ad-empty">{children}</div>
  )
}

const inputBase = 'glass-input'

export function Field({
  label,
  children,
  className = '',
}: {
  label: string
  children: React.ReactNode
  className?: string
}) {
  return (
    <label className={`flex flex-col gap-1.5 ${className}`}>
      <span className="text-xs font-medium text-ink-soft">{label}</span>
      {children}
    </label>
  )
}

export function Input(props: React.InputHTMLAttributes<HTMLInputElement>) {
  return <input {...props} className={`${inputBase} ${props.className ?? ''}`} />
}

export function Textarea(props: React.TextareaHTMLAttributes<HTMLTextAreaElement>) {
  return <textarea {...props} className={`${inputBase} resize-y leading-relaxed ${props.className ?? ''}`} />
}

export function Select(props: React.SelectHTMLAttributes<HTMLSelectElement>) {
  return <select {...props} className={`${inputBase} ${props.className ?? ''}`} />
}

export function Button({
  variant = 'primary',
  className = '',
  ...props
}: React.ButtonHTMLAttributes<HTMLButtonElement> & { variant?: 'primary' | 'ghost' | 'danger' }) {
  const styles = { primary: '', ghost: '', danger: 'danger' }[variant]
  return (
    <button
      {...props}
      className={`glass-btn ${styles} ${className}`}
    />
  )
}
