'use client'

import { useState } from 'react'
import Wordmark from '@/components/admin/Wordmark'
import { F } from '@/components/admin/desk'
import { Button, Input } from '@/components/admin/ui'

export default function PartnerLogin() {
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const submit = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    const fd = new FormData(e.currentTarget)
    setBusy(true)
    setError('')
    const res = await fetch('/api/partner/login', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ id: fd.get('id'), password: fd.get('password') }) }).catch(() => null)
    if (res?.ok) return location.replace('/partner')
    setError((await res?.json().catch(() => null))?.error ?? '연결이 안 돼요. 잠시 후 다시 해 주세요.')
    setBusy(false)
  }
  return (
    <main className="flex min-h-dvh items-center justify-center px-6">
      <form method="post" onSubmit={submit} className="flex w-full max-w-[340px] flex-col gap-4">
        <Wordmark className="mx-auto mb-6 h-6 w-auto text-ink" />
        <F label="아이디"><Input name="id" autoComplete="username" autoCapitalize="none" autoFocus required /></F>
        <F label="비밀번호"><Input name="password" type="password" autoComplete="current-password" required /></F>
        {error && <p role="alert" className="text-[13px] text-red-300">{error}</p>}
        <Button disabled={busy} className="!h-12 !rounded-[24px] !text-[16px]">로그인</Button>
      </form>
    </main>
  )
}
