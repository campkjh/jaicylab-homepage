import { NextResponse } from 'next/server'
import { sql } from '@/lib/db'
import { deleteMember, MEMBER_COOKIE, memberFromRequest, publicMember } from '@/lib/member'

export const dynamic = 'force-dynamic'

export async function GET(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ member: null }, { status: 401 })
  const saved = (await sql`SELECT program_id FROM member_saved_programs WHERE member_id = ${m.id}`) as { program_id: number }[]
  return NextResponse.json({ member: publicMember(m), savedProgramIds: saved.map(s => s.program_id) })
}

/** 회원 탈퇴 — 회원 정보·관심 지원사업을 지우고(문의 기록은 회원 연결만 끊음) 카카오 연결도 끊는다. */
export async function DELETE(req: Request) {
  const m = await memberFromRequest(req)
  if (!m) return NextResponse.json({ error: '로그인이 필요해요.' }, { status: 401 })
  const gone = await deleteMember(m.id)
  if (gone?.provider === 'kakao' && process.env.KAKAO_ADMIN_KEY) {
    await fetch('https://kapi.kakao.com/v1/user/unlink', {
      method: 'POST',
      headers: { Authorization: `KakaoAK ${process.env.KAKAO_ADMIN_KEY}`, 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ target_id_type: 'user_id', target_id: gone.provider_user_id }),
    }).catch(err => console.error('[member/delete] kakao unlink', err))
  }
  const res = NextResponse.json({ ok: true })
  res.cookies.delete(MEMBER_COOKIE)
  return res
}
