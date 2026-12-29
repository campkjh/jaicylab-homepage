import type { Metadata, Viewport } from 'next'
import { cookies } from 'next/headers'
import { Toaster } from 'sonner'
import { THEME_COOKIE, themeOf } from '@/lib/admin-theme'
import './admin.css'

export const metadata: Metadata = {
  title: 'JAICYLAB 관리자',
  robots: { index: false, follow: false },
}

const pickedTheme = async () => themeOf((await cookies()).get(THEME_COOKIE)?.value)

export async function generateViewport(): Promise<Viewport> {
  return { themeColor: (await pickedTheme()).bar, width: 'device-width', initialScale: 1 }
}

export default async function AdminRootLayout({ children }: { children: React.ReactNode }) {
  const theme = await pickedTheme()
  return (
    <html lang="ko" data-theme={theme.id} data-tone={theme.tone} data-kind={theme.kind} suppressHydrationWarning>
      <body>
        {children}
        <Toaster theme={theme.tone} position="top-center" />
      </body>
    </html>
  )
}
