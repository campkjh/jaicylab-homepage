import 'server-only'
import { NextResponse, type NextRequest } from 'next/server'
import { ApiError } from './admin-app'
import { handleCollab, type Actor } from './collab'

export const readBody = async (req: NextRequest): Promise<Record<string, unknown>> => {
  if (req.method === 'GET' || req.method === 'DELETE') return {}
  const v = (await req.json().catch(() => null)) as unknown
  return v && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : {}
}

export async function answerCollab(req: NextRequest, path: string[], actor: Actor) {
  try {
    const out = await handleCollab({ actor, method: req.method, path, body: await readBody(req), query: req.nextUrl.searchParams })
    return NextResponse.json(out, { headers: { 'Cache-Control': 'no-store' } })
  } catch (e) {
    if (e instanceof ApiError) return NextResponse.json({ error: e.message }, { status: e.status })
    console.error('[collab]', req.method, path.join('/'), e)
    return NextResponse.json({ error: '잠시 후 다시 시도해 주세요.' }, { status: 500 })
  }
}
