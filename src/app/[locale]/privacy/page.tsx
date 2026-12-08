import type { Metadata } from 'next'
import { setRequestLocale } from 'next-intl/server'
import { Link } from '@/i18n/navigation'

// 앱스토어 심사용 개인정보처리방침 고정 주소(/privacy). 홈 푸터 팝업과 같은 내용 + 앱 안내.
type Locale = 'ko' | 'en' | 'ja' | 'zh'
type Doc = { title: string; intro: string; articles: { h: string; b: string[] }[]; effective: string; home: string }

const KO: Doc = {
  title: '개인정보처리방침',
  intro: '제이씨랩(이하 "회사")은 개인정보 보호법에 따라 정보주체의 개인정보를 보호하고 관련 고충을 신속히 처리할 수 있도록 다음과 같이 처리방침을 수립·공개합니다. 이 방침은 jaicylab.com 웹사이트와 제이씨랩 iOS 앱에 함께 적용됩니다.',
  articles: [
    { h: '제1조 (수집 항목)', b: [
      '필수: 이름, 연락처(전화번호)',
      '선택: 이메일, 회사명, 문의 내용, 자가견적에서 고른 항목',
      '자동 수집: 접속 IP, 접속 기록 등 서비스 이용 기록',
      '회원 로그인(선택, Apple·카카오): 로그인 서비스가 주는 회원 식별값, 이름(닉네임), 이메일(제공에 동의한 경우), 관심 지원사업 저장 목록',
      '로그인하지 않아도 모든 정보를 볼 수 있으며, 문의 정보는 이용자가 문의·견적 요청을 직접 보낼 때만 수집됩니다.',
    ] },
    { h: '제2조 (처리 목적)', b: ['프로젝트 문의 응대, 견적 안내, 계약 검토, 서비스 개선', '회원 식별, 관심 지원사업 저장, 보낸 문의 내역 보여 주기'] },
    { h: '제3조 (보유·파기)', b: [
      '처리 목적을 달성하면 지체 없이 파기합니다. 다만 관계 법령에 따라 보존해야 하는 정보는 해당 기간 동안 보관합니다.',
      '회원 정보는 탈퇴할 때까지 보관합니다. 앱의 마이 탭 › 회원 탈퇴를 누르면 회원 정보와 관심 지원사업 목록을 바로 삭제하고, 보낸 문의는 상담 기록으로만 남기고 회원과의 연결을 끊습니다.',
    ] },
    { h: '제4조 (제3자 제공·처리 위탁)', b: [
      '이용자의 동의 없이 개인정보를 제3자에게 제공하지 않습니다.',
      '문의 내용 전달을 위해 이메일 발송 서비스(Resend)와 웹 호스팅(Vercel), 데이터베이스(Neon)를 이용합니다.',
      '로그인은 Apple(Sign in with Apple)과 카카오(카카오 로그인)를 통해 이루어지며, 회사는 비밀번호를 받거나 보관하지 않습니다.',
    ] },
    { h: '제5조 (앱의 기기 권한)', b: [
      '카메라·마이크: 문의 양식에서 파일을 첨부할 때 사진이나 동영상을 찍으려는 경우에만 요청하며, 허용하지 않아도 앱을 쓸 수 있습니다.',
      '앱은 광고 추적이나 위치 정보 수집을 하지 않습니다.',
    ] },
    { h: '제6조 (정보주체의 권리)', b: ['이용자는 언제든지 자신의 개인정보 열람·정정·삭제·처리 정지를 아래 연락처로 요청할 수 있으며, 회사는 지체 없이 조치합니다.'] },
    { h: '제7조 (안전성 확보 조치)', b: ['전송 구간 암호화(HTTPS), 접근 권한 최소화 등 개인정보 보호에 필요한 조치를 하고 있습니다.'] },
    { h: '제8조 (문의)', b: ['개인정보 관련 문의: jaicylab2009@gmail.com'] },
  ],
  effective: '시행일자: 2026년 12월 9일',
  home: '홈으로',
}

const EN: Doc = {
  title: 'Privacy Policy',
  intro: 'JAICYLAB ("the Company") establishes and publishes this policy to protect personal information and promptly handle related requests. It applies to the jaicylab.com website and the JAICYLAB iOS app.',
  articles: [
    { h: '1. Information We Collect', b: [
      'Required: name, phone number',
      'Optional: email, company, inquiry content, items chosen in the self-estimate',
      'Automatically collected: IP address and access logs',
      'Optional member login (Apple, Kakao): the account identifier from the login provider, name (nickname), email (if you agree to share it), and your saved programs.',
      'All information can be viewed without logging in. Inquiry data is collected only when you send an inquiry or estimate request yourself.',
    ] },
    { h: '2. Purpose', b: ['Responding to project inquiries, providing estimates, reviewing contracts, and improving our service.', 'Identifying members, saving programs of interest, and showing your past inquiries.'] },
    { h: '3. Retention', b: [
      'Data is deleted without delay once its purpose is fulfilled, except where the law requires retention.',
      'Member data is kept until you delete your account. In the app, My › Delete account immediately deletes your member data and saved programs; inquiries you sent remain only as consultation records, unlinked from your account.',
    ] },
    { h: '4. Sharing & Processors', b: [
      'We do not provide personal information to third parties without consent.',
      'We use Resend (email delivery), Vercel (web hosting), and Neon (database).',
      'Login is handled by Apple (Sign in with Apple) and Kakao (Kakao Login); we never receive or store your password.',
    ] },
    { h: '5. App Permissions', b: [
      'Camera and microphone are requested only if you choose to take a photo or video to attach in the inquiry form. The app works without them.',
      'The app does not track you for advertising and does not collect location.',
    ] },
    { h: '6. Your Rights', b: ['You may request access, correction, deletion, or suspension of processing of your data at any time via the contact below.'] },
    { h: '7. Security', b: ['We use encrypted transport (HTTPS) and least-privilege access.'] },
    { h: '8. Contact', b: ['jaicylab2009@gmail.com'] },
  ],
  effective: 'Effective: December 9, 2026',
  home: 'Home',
}

const DOCS: Record<Locale, Doc> = { ko: KO, en: EN, ja: EN, zh: EN }

export async function generateMetadata({ params }: { params: Promise<{ locale: string }> }): Promise<Metadata> {
  const { locale } = await params
  return { title: (DOCS[locale as Locale] ?? KO).title }
}

export default async function PrivacyPage({ params }: { params: Promise<{ locale: string }> }) {
  const { locale } = await params
  setRequestLocale(locale)
  const d = DOCS[locale as Locale] ?? KO
  return (
    <main className="min-h-screen bg-[#050505] px-6 pb-24 pt-20 text-white app:pt-[calc(20px+var(--jl-sat,0px))] app:pb-[calc(96px+var(--jl-sab,0px))]">
      <div className="mx-auto max-w-[720px]">
        <Link href="/" className="text-[13px] text-white/40 transition-colors hover:text-white/70">← {d.home}</Link>
        <h1 className="mt-6 text-[28px] font-bold tracking-tight">{d.title}</h1>
        <p className="mt-4 text-[14px] leading-[1.8] text-white/55">{d.intro}</p>
        <div className="mt-10 space-y-8">
          {d.articles.map(a => (
            <section key={a.h}>
              <h2 className="text-[16px] font-semibold text-white/90">{a.h}</h2>
              <ul className="mt-2 space-y-1.5 text-[14px] leading-[1.8] text-white/55">
                {a.b.map(line => <li key={line}>{line}</li>)}
              </ul>
            </section>
          ))}
        </div>
        <p className="mt-12 text-[13px] text-white/30">{d.effective}</p>
      </div>
    </main>
  )
}
