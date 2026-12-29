import type { Metadata, Viewport } from 'next'
import { Toaster } from 'sonner'
import '../admin/admin.css'

export const metadata: Metadata = { title: '제이씨랩 협업', robots: { index: false, follow: false } }
export const viewport: Viewport = { width: 'device-width', initialScale: 1 }

export default function PartnerLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="ko" suppressHydrationWarning>
      <body>
        {children}
        <Toaster position="top-center" />
      </body>
    </html>
  )
}
