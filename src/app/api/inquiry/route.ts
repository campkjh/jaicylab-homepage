import { NextResponse } from 'next/server'
import { Resend } from 'resend'
import { sql } from '@/lib/db'
import { ensureMemberSchema, memberFromRequest } from '@/lib/member'

// Vercel env: RESEND_API_KEY 필수
// 선택: RESEND_FROM (ex: "제이씨랩 견적 <noreply@resend.dev>")

type InquiryBody = {
  name: string
  phone: string
  email: string
  memo?: string
  items?: string[]
  summary?: {
    subtotal?: number
    vat?: number
    total?: number
    totalMM?: number
    calMonths?: number
    selectedCount?: number
    activePkg?: string | null
    activeTier?: string | null
    nativeMode?: string
    design?: string
    timeline?: string
  }
}

function escapeHtml(v: string) {
  return v.replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!))
}

export async function POST(req: Request) {
  try {
    const body = (await req.json()) as InquiryBody
    const { name, phone, email, summary, memo, items } = body

    if (!name || !phone) {
      return NextResponse.json({ error: '이름과 연락처는 필수입니다.' }, { status: 400 })
    }

    // 로그인한 회원이면 마이 › 문의 내역에 남긴다. 저장이 실패해도 메일 발송은 그대로 한다.
    try {
      const member = await memberFromRequest(req)
      await ensureMemberSchema()
      const kind = summary ? 'estimate' : 'contact'
      const head = summary?.total ? `견적 합계 ${summary.total.toLocaleString()}만원${summary.activePkg ? ` · ${summary.activePkg}` : ''}` : ''
      const saved = [head, memo ?? ''].filter(Boolean).join('\n').slice(0, 4000)
      await sql`INSERT INTO inquiries (member_id, name, phone, email, memo, kind)
                VALUES (${member?.id ?? null}, ${name.slice(0, 80)}, ${phone.slice(0, 40)}, ${email || null}, ${saved || null}, ${kind})`
    } catch (err) {
      console.error('[inquiry] save failed', err)
    }

    const apiKey = process.env.RESEND_API_KEY
    const to = 'jaicylab2009@gmail.com'
    const from = process.env.RESEND_FROM || 'JAICYLAB <onboarding@resend.dev>'

    // Resend 키가 없으면 로그만 남기고 성공 응답 (로컬 개발 편의)
    if (!apiKey) {
      console.log('[inquiry] RESEND_API_KEY not set. Logging instead.')
      console.log({ name, phone, email, summary })
      return NextResponse.json({ ok: true, skipped: true })
    }

    const resend = new Resend(apiKey)

    const lines: string[] = []
    lines.push(`이름: ${escapeHtml(name)}`)
    lines.push(`연락처: ${escapeHtml(phone)}`)
    if (email) lines.push(`이메일: ${escapeHtml(email)}`)
    lines.push('')

    if (summary) {
      lines.push('— 선택된 견적 —')
      if (summary.activePkg) lines.push(`패키지: ${summary.activePkg}${summary.activeTier ? ` (${summary.activeTier})` : ''}`)
      if (typeof summary.selectedCount === 'number') lines.push(`선택 항목 수: ${summary.selectedCount}`)
      if (summary.design) lines.push(`디자인: ${summary.design}`)
      if (summary.timeline) lines.push(`일정: ${summary.timeline}`)
      if (summary.nativeMode) lines.push(`개발 방식: ${summary.nativeMode}`)
      if (typeof summary.subtotal === 'number') lines.push(`공급가: ${summary.subtotal.toLocaleString()}만원`)
      if (typeof summary.vat === 'number')      lines.push(`부가세: ${summary.vat.toLocaleString()}만원`)
      if (typeof summary.total === 'number')    lines.push(`합계(VAT 포함): ${summary.total.toLocaleString()}만원`)
      if (typeof summary.totalMM === 'number')  lines.push(`총 맨먼스: ${summary.totalMM.toFixed(1)} MM`)
      if (typeof summary.calMonths === 'number') lines.push(`예상 기간: ${summary.calMonths.toFixed(1)} 개월`)
    }
    if (items && items.length) {
      lines.push('')
      lines.push(`— 선택된 기능 (${items.length}개) —`)
      items.forEach(i => lines.push(`• ${i}`))
    }
    if (memo) {
      lines.push('')
      lines.push('— 요청사항 —')
      lines.push(memo)
    }

    const text = lines.join('\n')
    const html = `
      <div style="font-family:-apple-system,BlinkMacSystemFont,Segoe UI,sans-serif;max-width:640px;margin:0 auto;padding:24px;background:#0A0A0A;color:#fff;">
        <div style="font-size:11px;font-weight:700;color:#82B1FF;letter-spacing:0.15em">NEW INQUIRY · 견적 할인 신청</div>
        <h1 style="margin:8px 0 24px;font-size:22px;font-weight:700">${escapeHtml(name)}님 견적 문의</h1>
        <table style="width:100%;border-collapse:collapse;font-size:13px">
          <tbody>
            <tr><td style="padding:6px 0;color:#9AA3B2;width:110px">이름</td><td style="padding:6px 0;font-weight:600">${escapeHtml(name)}</td></tr>
            <tr><td style="padding:6px 0;color:#9AA3B2">연락처</td><td style="padding:6px 0;font-weight:600">${escapeHtml(phone)}</td></tr>
            ${email ? `<tr><td style="padding:6px 0;color:#9AA3B2">이메일</td><td style="padding:6px 0;font-weight:600">${escapeHtml(email)}</td></tr>` : ''}
          </tbody>
        </table>
        ${memo ? `
          <div style="margin-top:20px;padding:16px;background:#141414;border:1px solid #222;border-radius:10px">
            <div style="font-size:11px;color:#82B1FF;font-weight:700;margin-bottom:8px">요청사항</div>
            <div style="font-size:13px;color:#CDD3DD;line-height:1.8;white-space:pre-wrap">${escapeHtml(memo)}</div>
          </div>
        ` : ''}
        ${items && items.length ? `
          <div style="margin-top:20px;padding:16px;background:#0E0E0E;border:1px solid #222;border-radius:10px">
            <div style="font-size:11px;color:#82B1FF;font-weight:700;margin-bottom:10px">선택된 기능 (${items.length}개)</div>
            <div style="display:flex;flex-wrap:wrap;gap:6px">
              ${items.map(i => `<span style="display:inline-block;padding:4px 10px;border:1px solid #2C2C2C;border-radius:999px;font-size:11px;color:#CDD3DD;background:#1A1A1A">${escapeHtml(i)}</span>`).join('')}
            </div>
          </div>
        ` : ''}
        ${summary ? `
          <div style="margin-top:20px;padding:16px;background:#141414;border:1px solid #222;border-radius:10px">
            <div style="font-size:11px;color:#82B1FF;font-weight:700;margin-bottom:8px">견적 요약</div>
            <div style="font-size:13px;color:#CDD3DD;line-height:1.9">
              ${summary.activePkg ? `<div>패키지: <b style="color:#fff">${escapeHtml(summary.activePkg)}${summary.activeTier ? ` (${escapeHtml(summary.activeTier)})` : ''}</b></div>` : ''}
              ${typeof summary.selectedCount === 'number' ? `<div>선택 항목: <b style="color:#fff">${summary.selectedCount}개</b></div>` : ''}
              ${summary.design ? `<div>디자인: <b style="color:#fff">${escapeHtml(summary.design)}</b></div>` : ''}
              ${summary.timeline ? `<div>일정: <b style="color:#fff">${escapeHtml(summary.timeline)}</b></div>` : ''}
              ${summary.nativeMode ? `<div>개발 방식: <b style="color:#fff">${escapeHtml(summary.nativeMode)}</b></div>` : ''}
              ${typeof summary.subtotal === 'number' ? `<div style="margin-top:8px">공급가: <b style="color:#fff">${summary.subtotal.toLocaleString()}만원</b></div>` : ''}
              ${typeof summary.vat === 'number' ? `<div>부가세: <b style="color:#fff">${summary.vat.toLocaleString()}만원</b></div>` : ''}
              ${typeof summary.total === 'number' ? `<div style="margin-top:4px;font-size:16px">합계: <b style="color:#82B1FF">${summary.total.toLocaleString()}만원</b> <span style="color:#666;font-size:11px">(VAT 포함)</span></div>` : ''}
              ${typeof summary.totalMM === 'number' ? `<div style="margin-top:8px">맨먼스: <b style="color:#fff">${summary.totalMM.toFixed(1)} MM</b></div>` : ''}
              ${typeof summary.calMonths === 'number' ? `<div>예상 기간: <b style="color:#fff">${summary.calMonths.toFixed(1)}개월</b></div>` : ''}
            </div>
          </div>
        ` : ''}
        <div style="margin-top:24px;font-size:11px;color:#555">
          jaicylab.com 자가견적 페이지에서 전송됨 · ${new Date().toLocaleString('ko-KR')}
        </div>
      </div>
    `

    const replyTo = email && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ? email : undefined
    const { error } = await resend.emails.send({
      from,
      to,
      subject: `[견적 할인 신청] ${name}님 · ${summary?.total ? `${summary.total.toLocaleString()}만원` : ''}`,
      text,
      html,
      replyTo,
    })

    if (error) {
      console.error('[inquiry] resend error', error)
      return NextResponse.json({ error: '전송에 실패했어요. 잠시 후 다시 시도해 주세요.' }, { status: 500 })
    }

    // 고객에게도 같은 견적서를 보낸다. (실패해도 접수 자체는 성공 처리)
    if (replyTo) {
      const itemsHtml = (items ?? [])
        .map(i => `<tr><td style="padding:5px 0;color:#334155;font-size:13px;border-bottom:1px solid #EEF1F5">${escapeHtml(i)}</td></tr>`)
        .join('')
      const customerHtml = `
        <div style="font-family:-apple-system,BlinkMacSystemFont,Segoe UI,sans-serif;max-width:640px;margin:0 auto;padding:28px;background:#F7F9FB;color:#2B313D">
          <div style="font-size:11px;font-weight:700;color:#3180F7;letter-spacing:.15em">JAICYLAB · 견적서</div>
          <h1 style="margin:10px 0 4px;font-size:22px;font-weight:800">요청하신 견적서입니다</h1>
          <p style="margin:0 0 22px;font-size:13px;color:#51535C">아래 내용으로 접수되었습니다. 담당자가 곧 연락드리겠습니다.</p>
          <div style="background:#fff;border-radius:16px;padding:20px">
            ${summary ? `
              <div style="font-size:11px;font-weight:700;color:#3180F7;margin-bottom:10px">견적 요약</div>
              <div style="font-size:13px;color:#51535C;line-height:2">
                ${typeof summary.subtotal === 'number' ? `<div style="display:flex;justify-content:space-between"><span>공급가</span><b style="color:#2B313D">${summary.subtotal.toLocaleString()}만원</b></div>` : ''}
                ${typeof summary.vat === 'number' ? `<div style="display:flex;justify-content:space-between"><span>부가세 (10%)</span><b style="color:#2B313D">${summary.vat.toLocaleString()}만원</b></div>` : ''}
                ${typeof summary.total === 'number' ? `<div style="display:flex;justify-content:space-between;margin-top:6px;font-size:16px"><span><b>합계 (VAT 포함)</b></span><b style="color:#3180F7">${summary.total.toLocaleString()}만원</b></div>` : ''}
              </div>
              ${typeof summary.totalMM === 'number' ? `<div style="margin-top:14px;padding-top:12px;border-top:1px solid #EEF1F5;font-size:13px;color:#51535C">총 맨먼스 <b style="color:#2B313D">${summary.totalMM.toFixed(1)} MM</b>${typeof summary.calMonths === 'number' ? ` · 예상 기간 <b style="color:#2B313D">${summary.calMonths.toFixed(1)}개월</b>` : ''}</div>` : ''}
            ` : ''}
            ${itemsHtml ? `
              <div style="margin-top:18px;padding-top:16px;border-top:1px solid #EEF1F5">
                <div style="font-size:11px;font-weight:700;color:#3180F7;margin-bottom:8px">기능 명세 (${items!.length}개)</div>
                <table style="width:100%;border-collapse:collapse"><tbody>${itemsHtml}</tbody></table>
              </div>
            ` : ''}
          </div>
          <p style="margin-top:20px;font-size:11px;line-height:1.8;color:#A4ABBA">
            본 견적서는 선택하신 항목을 기준으로 자동 산출된 참고용 금액입니다. 실제 계약 금액은 상세 요구사항 확정 후 조정될 수 있습니다.<br />
            문의 jaicylab2009@gmail.com · jaicylab.com
          </p>
        </div>`
      try {
        await resend.emails.send({
          from,
          to: replyTo,
          subject: `[제이씨랩] 요청하신 견적서${summary?.total ? ` · ${summary.total.toLocaleString()}만원` : ''}`,
          text,
          html: customerHtml,
          replyTo: to,
        })
      } catch (e) {
        console.error('[inquiry] customer copy failed', e)
      }
    }

    return NextResponse.json({ ok: true })
  } catch (e) {
    console.error('[inquiry] error', e)
    return NextResponse.json({ error: '전송에 실패했어요.' }, { status: 500 })
  }
}
