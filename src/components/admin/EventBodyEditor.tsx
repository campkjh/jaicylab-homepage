'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import RichEditor from './RichEditor'
import { autosaveEventBody, fetchEventBody } from '@/app/admin/actions'

/**
 * 일정 본문만 따로 편집하는 화면(iOS 앱의 네이티브 일정 화면에서 '본문 편집'으로 연다).
 * 서식(목록·굵게·그림·링크)이 있는 HTML 본문을 앱이 네이티브로 고치면 서식이 깨지므로 이 웹 편집기를 그대로 쓴다.
 * 스케줄 팝업과 같은 규칙: 입력 1.2초 뒤 자동 저장 · 3초마다 남이 저장한 최신 본문을 받아온다.
 */
export default function EventBodyEditor({ id, initialHtml, initialUpdatedAt }: { id: number; initialHtml: string; initialUpdatedAt: string }) {
  const [remoteHtml, setRemoteHtml] = useState<string | null>(null)
  const [state, setState] = useState<'idle' | 'saving' | 'saved'>('idle')
  const htmlRef = useRef(initialHtml)
  const lastSyncedRef = useRef(initialUpdatedAt)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)

  const onChange = useCallback(
    (next: string) => {
      htmlRef.current = next
      setState('saving')
      if (timer.current) clearTimeout(timer.current)
      timer.current = setTimeout(async () => {
        lastSyncedRef.current = await autosaveEventBody(id, htmlRef.current)
        setState('saved')
      }, 1200)
    },
    [id],
  )

  useEffect(() => {
    const t = setInterval(async () => {
      const remote = await fetchEventBody(id)
      if (!remote || remote.updatedAt <= lastSyncedRef.current) return
      lastSyncedRef.current = remote.updatedAt
      htmlRef.current = remote.html
      setRemoteHtml(remote.html)
    }, 3000)
    return () => clearInterval(t)
  }, [id])

  // 화면을 떠날 때 남은 저장을 바로 보낸다
  useEffect(
    () => () => {
      if (timer.current) {
        clearTimeout(timer.current)
        void autosaveEventBody(id, htmlRef.current)
      }
    },
    [id],
  )

  return (
    <div>
      <div className="mb-3 text-right text-[11px] text-ink-muted">
        {state === 'saving' ? '저장 중…' : state === 'saved' ? '저장됨' : '입력하면 자동 저장됩니다'}
      </div>
      <RichEditor initialHtml={initialHtml} remoteHtml={remoteHtml} onChange={onChange} seamless />
    </div>
  )
}
