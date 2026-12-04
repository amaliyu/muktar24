import { expect, it, vi } from 'vitest'
const state = vi.hoisted(() => ({ calls: [] }))
vi.mock('../lib/supabase', async () => {
  const { createSupabaseMock } = await import('../test/supabaseMock')
  const mock = createSupabaseMock((table) => ({ data: table === 'rpc:get_next_payment_request_reference' ? 'PR1' : { id: 'new' }, error: null }))
  state.calls = mock.calls
  return { supabase: { ...mock.supabase, auth: { getUser: async () => ({ data: { user: { id: 'requester' } } }) } } }
})
import { paymentRequestsService } from './paymentRequests'
it.each([true, false])('persists own-account flag %s and clears an unused reason', async flag => {
  state.calls.length = 0
  await paymentRequestsService.create({ amount: 1000, purpose: 'Loading', paid_to_requester: flag, own_account_reason: 'Vendor has no bank account' })
  const payload = state.calls.find(c => c.table === 'payment_requests').ops.find(o => o[0] === 'insert')[1]
  expect(payload).toMatchObject({ paid_to_requester: flag, own_account_reason: flag ? 'Vendor has no bank account' : null })
})
