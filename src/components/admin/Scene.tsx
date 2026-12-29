'use client'

import dynamic from 'next/dynamic'

// 장면 하나가 2천 줄이 넘어서 고른 것만 불러온다
const SCENES = {
  winter: dynamic(() => import('./scenes/Snow'), { ssr: false }),
  pepero: dynamic(() => import('./scenes/Pepero'), { ssr: false }),
  halloween: dynamic(() => import('./scenes/Halloween'), { ssr: false }),
  autumn: dynamic(() => import('./scenes/Autumn'), { ssr: false }),
  leaf: dynamic(() => import('./scenes/Leaf'), { ssr: false }),
  summer: dynamic(() => import('./scenes/Summer'), { ssr: false }),
}

export default function Scene({ theme, admin }: { theme: string; admin: string }) {
  const Pick = SCENES[theme as keyof typeof SCENES]
  return Pick ? <Pick admin={admin} /> : null
}
