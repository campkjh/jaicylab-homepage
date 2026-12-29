import { ensureSchema, sql } from '@/lib/db'
import { requireAdmin } from '@/lib/session'
import { PageContainer } from '@/components/admin/ui'
import ContractsList, { type ContractRow } from '@/components/admin/ContractsList'

export const dynamic = 'force-dynamic'

export default async function ContractsPage() {
  await requireAdmin()
  await ensureSchema()

  const rows = (await sql`
    SELECT id, title, gap_company, dev_amount, status, kind, contract_type, payment_type,
           to_char(contract_date, 'YYYY-MM-DD') AS contract_date,
           to_char(created_at AT TIME ZONE 'Asia/Seoul', 'YYYY-MM-DD') AS created_at
    FROM contracts
    ORDER BY created_at DESC, id DESC
  `) as ContractRow[]

  return (
    <PageContainer>
      <ContractsList rows={rows} />
    </PageContainer>
  )
}
