// 사내 화면 테마 — 기본(프리티풀 PC 어드민 같은 흰 판) + 계절 장면 여섯(예전에 만들었던 것들) + 아이폰과 같은 그림 테마 열.
// 고른 값은 쿠키에 두고 admin/layout 이 <html data-theme> 로 적는다. 색은 admin.css.
export type AdminTheme = { id: string; name: string; kind: 'plain' | 'season' | 'picture'; tone: 'dark' | 'light'; bar: string }

export const THEME_COOKIE = 'jl_theme'

export const ADMIN_THEMES: AdminTheme[] = [
  { id: 'plain', name: '기본', kind: 'plain', tone: 'light', bar: '#f9f9fa' },
  { id: 'winter', name: '설원 밤', kind: 'season', tone: 'dark', bar: '#0b1226' },
  { id: 'pepero', name: '빼빼로 데이', kind: 'season', tone: 'light', bar: '#fdeef1' },
  { id: 'halloween', name: '할로윈', kind: 'season', tone: 'light', bar: '#ece7f5' },
  { id: 'autumn', name: '가을 산', kind: 'season', tone: 'light', bar: '#f7ead0' },
  { id: 'leaf', name: '낙엽 해변', kind: 'season', tone: 'light', bar: '#f7ead0' },
  { id: 'summer', name: '여름 바다', kind: 'season', tone: 'light', bar: '#f9f0d9' },
  { id: 'basic', name: '맑은 하늘', kind: 'picture', tone: 'light', bar: '#5c92f2' },
  { id: 'sakura', name: '벚꽃', kind: 'picture', tone: 'light', bar: '#f28ba8' },
  { id: 'ocean', name: '바다', kind: 'picture', tone: 'light', bar: '#3bb0e0' },
  { id: 'matcha', name: '말차', kind: 'picture', tone: 'light', bar: '#6bae5e' },
  { id: 'peach', name: '복숭아', kind: 'picture', tone: 'light', bar: '#f58c7a' },
  { id: 'starry', name: '밤하늘', kind: 'picture', tone: 'dark', bar: '#2a1660' },
  { id: 'snow', name: '겨울', kind: 'picture', tone: 'light', bar: '#dfe9f3' },
  { id: 'ink', name: '먹색', kind: 'picture', tone: 'light', bar: '#8d93ab' },
  { id: 'cocoa', name: '코코아', kind: 'picture', tone: 'light', bar: '#c98a4e' },
  { id: 'mint', name: '민트', kind: 'picture', tone: 'light', bar: '#2cc3b0' },
]

export const themeOf = (id: string | undefined): AdminTheme => ADMIN_THEMES.find(t => t.id === id) ?? ADMIN_THEMES[0]
