import 'server-only'

// 제미나이(프리티풀 키) 부르기 — 정해진 모양의 JSON 하나를 받아 온다. 계정 AI 칸(account-sort)과 카톡 정리(talk)가 같이 쓴다.

const ENDPOINT = 'https://generativelanguage.googleapis.com/v1beta/models'
// Vercel 값 끝에 개행이 붙는 일이 있어 다듬는다
const env = (name: string) => (process.env[name] ?? '').replace(/\\n/g, '').trim()
const key = () => env('GEMINI_AI_KEY') || env('GEMINI_API_KEY')
// 프리티풀과 같은 차례. 같은 키라 402(크레딧 소진)는 모델을 바꿔도 막힌다
const QUICK = ['gemini-2.5-flash', 'gemini-flash-lite-latest']
// 긴 대화 — 2.5-flash 라는 이름은 이제 가벼운 lite 로 이어져서 날짜·사람을 섞는다
const DEEP = ['gemini-flash-latest', 'gemini-3-flash-preview']
const models = (deep?: boolean) => [...new Set([...(deep ? DEEP : [env('GEMINI_MODEL'), ...QUICK])].filter(Boolean))]
const NEXT_MODEL = new Set([400, 404, 429, 500, 503, 504])

export type Image = { media_type: string; data: string }
type Ask = { system: string; text: string; images: Image[]; schema: Record<string, unknown>; /** 긴 대화처럼 꼼꼼히 읽어야 할 때 */ deep?: boolean }
type Reply = { candidates?: { finishReason?: string; content?: { parts?: { text?: string; thought?: boolean }[] } }[] }

class GeminiError extends Error {
  constructor(readonly status: number, why = '') { super(`gemini ${status} ${why}`.trim()) }
}

export const aiReady = () => Boolean(key())

/** 기록에 남길 말 — 원문이 섞이지 않게 종류만(JSON 오류 문구에는 답이 섞일 수 있다) */
export const aiFault = (e: unknown) => (e instanceof GeminiError ? e.message : (e as Error).name)

async function once(ask: Ask, model: string, wait: number): Promise<unknown> {
  const res = await fetch(`${ENDPOINT}/${encodeURIComponent(model)}:generateContent`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key() },
    signal: AbortSignal.timeout(wait),
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: ask.system }] },
      contents: [{ role: 'user', parts: [...ask.images.map(x => ({ inlineData: { mimeType: x.media_type, data: x.data } })), { text: ask.text }] }],
      generationConfig: {
        temperature: 0,
        maxOutputTokens: ask.deep ? 24_576 : 8192,
        responseMimeType: 'application/json',
        responseSchema: ask.schema,
        ...(ask.deep ? { thinkingConfig: { thinkingLevel: 'low' } } : /gemini-2\.5-flash(?!-lite)/.test(model) ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
      },
    }),
  })
  if (!res.ok) throw new GeminiError(res.status)
  const best = ((await res.json()) as Reply).candidates?.[0]
  const raw = (best?.content?.parts ?? []).filter(x => !x.thought).map(x => x.text ?? '').join('')
  if (!raw || best?.finishReason !== 'STOP') throw new GeminiError(500, best?.finishReason)
  return JSON.parse(raw)
}

/** 모델을 차례로 물어 첫 답을 준다(모두 within 안) */
export async function askJson(ask: Ask, within = 48_000): Promise<unknown> {
  const until = Date.now() + within
  let last: unknown
  for (const model of models(ask.deep)) {
    const left = until - Date.now()
    if (left < 4_000) break
    try {
      return await once(ask, model, Math.min(left, ask.deep ? 42_000 : 35_000))
    } catch (e) {
      last = e
      if (e instanceof GeminiError && !NEXT_MODEL.has(e.status)) break
    }
  }
  throw last ?? new Error('시간 초과')
}
