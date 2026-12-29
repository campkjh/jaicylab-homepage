'use client'

import { useEffect, useState } from 'react'
import PageHead from './PageHead'
import { Split } from './desk'

type Section = { id: string; label: string; node: React.ReactNode }

/** 설정 — 사규관리처럼 머리의 칸을 누르면 그 묶음만 보인다. 주소 뒤 #theme 으로도 바로 연다. */
export default function SettingsTabs({ sections }: { sections: Section[] }) {
  const [now, setNow] = useState(sections[0].id)

  useEffect(() => {
    const read = () => {
      const id = location.hash.slice(1)
      if (sections.some(s => s.id === id)) setNow(id)
    }
    read()
    window.addEventListener('hashchange', read)
    return () => window.removeEventListener('hashchange', read)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const go = (id: string) => {
    setNow(id)
    history.replaceState(null, '', `#${id}`)
  }

  return (
    <>
      <PageHead title="설정" tabs={sections} now={now} onTab={go} />
      <Split>
        {sections.map(s => (
          <div key={s.id} hidden={s.id !== now} className="w-full max-w-[960px]">
            {s.node}
          </div>
        ))}
      </Split>
    </>
  )
}
