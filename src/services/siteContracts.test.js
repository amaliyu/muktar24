import { describe, it, expect, vi, beforeEach } from 'vitest'

const state = vi.hoisted(() => ({ resolve: null, mock: null }))
vi.mock('../lib/supabase', async () => {
  const { createSupabaseMock } = await import('../test/supabaseMock')
  state.mock = createSupabaseMock((table, ops) => state.resolve(table, ops))
  return state.mock
})

import { siteContractsService, isCycleFunded, clientLabel } from './siteContracts'

const GUARD = 'Cycle 1 cannot start: it is not fully paid or the production schedule is missing. Only the MD can start it early, with a written reason.'

describe('siteContractsService — errors are surfaced, never swallowed (Rule 10.5)', () => {
  beforeEach(() => { state.resolve = () => ({ data: [], error: null }); state.mock.calls.length = 0 })

  it('setCycleStatus rethrows the DB guard message verbatim', async () => {
    state.resolve = () => ({ data: null, error: { message: GUARD, code: 'P0001' } })
    await expect(siteContractsService.setCycleStatus('c1', 'active')).rejects.toMatchObject({ message: GUARD })
  })

  it('setCycleStatus treats an RLS-filtered update (zero rows, no error) as a failure', async () => {
    state.resolve = () => ({ data: [], error: null })
    await expect(siteContractsService.setCycleStatus('c1', 'active')).rejects.toThrow(/not saved/)
  })

  it('recordReceipt rethrows the RPC error and sends p_-prefixed arguments', async () => {
    state.resolve = () => ({ data: null, error: { message: 'Give a reason for the rejected quantity.' } })
    await expect(siteContractsService.recordReceipt({ itemId: 'i1', receivedOn: '2026-12-21', qtyDelivered: 10, qtyAccepted: 8 }))
      .rejects.toMatchObject({ message: 'Give a reason for the rejected quantity.' })
    const call = state.mock.calls.find(c => c.rpc === 'record_material_receipt')
    expect(Object.keys(call.args).sort()).toEqual(['p_item_id', 'p_notes', 'p_photo_path', 'p_qty_accepted', 'p_qty_delivered', 'p_received_on', 'p_ref', 'p_rejection_reason', 'p_supplier'])
    expect(call.args).toMatchObject({ p_item_id: 'i1', p_qty_delivered: 10, p_qty_accepted: 8 })
  })

  it('voidReceipt and runSiteWarnings rethrow RPC errors', async () => {
    state.resolve = () => ({ data: null, error: { message: 'Only the MD or Store Officer can void a delivery record.' } })
    await expect(siteContractsService.voidReceipt('r1', 'TEST')).rejects.toMatchObject({ message: /Only the MD or Store Officer/ })
    state.resolve = () => ({ data: null, error: { message: 'Only the MD can run site warnings manually.' } })
    await expect(siteContractsService.runSiteWarnings()).rejects.toMatchObject({ message: /Only the MD/ })
  })

  it('list calls throw instead of returning an empty list', async () => {
    state.resolve = () => ({ data: null, error: { message: 'permission denied for view v_cycle_forecast' } })
    await expect(siteContractsService.listForecasts()).rejects.toMatchObject({ message: /permission denied/ })
    await expect(siteContractsService.listContracts()).rejects.toMatchObject({ message: /permission denied/ })
    await expect(siteContractsService.listHandovers({})).rejects.toMatchObject({ message: /permission denied/ })
    await expect(siteContractsService.listReceipts({})).rejects.toMatchObject({ message: /permission denied/ })
  })

  it('updateCycle sends only editable columns (never status or computed fields)', async () => {
    state.resolve = () => ({ data: [{ id: 'c1' }], error: null })
    await siteContractsService.updateCycle('c1', { qty_9in: 20000, qty_6in: 5000, status: 'active', amount_due: 1, remobilisation_deadline: '2026-12-30' })
    const upd = state.mock.calls[0].ops.find(o => o[0] === 'update')[1]
    expect(upd).toEqual({ qty_9in: 20000, qty_6in: 5000, amount_due: 1 })
  })

  it('isCycleFunded mirrors the guard: full payment, plus the schedule for full supply', () => {
    expect(isCycleFunded({ amount_due: 100, amount_received: 100 }, 'service_fee')).toBe(true)
    expect(isCycleFunded({ amount_due: 100, amount_received: 100 }, 'full_supply')).toBe(false)
    expect(isCycleFunded({ amount_due: 100, amount_received: 100, schedule_received_on: '2026-12-21' }, 'full_supply')).toBe(true)
    expect(isCycleFunded({ amount_due: null, amount_received: 0 }, 'service_fee')).toBe(false)
  })
  it('sends transport options and whitelists transport fields on create/update', async () => {
    state.resolve = () => ({ data: [{ id: 'h' }], error: null })
    const transport = { waybill_no: 'WB1', vehicle_id: null, vehicle_plate: 'XYZ', driver_staff_id: null, driver_name: 'Guest', loader_ids: ['l'] }
    await siteContractsService.transportOptions('s', '2026-11-25')
    expect(state.mock.calls[0]).toEqual({ rpc: 'handover_transport_options', args: { p_site_id: 's', p_date: '2026-11-25' } })
    await siteContractsService.createHandover({ ...transport, loading_paid: 4000, broken_loading: 3, broken_offloading: 2, early_reason: 'Client requested early', under_cure_qty: 130, site_id: 's', otherTruck: true })
    expect(state.mock.calls[1].ops.find(x => x[0] === 'insert')[1]).toEqual({ ...transport, loading_paid: 4000, broken_loading: 3, broken_offloading: 2, early_reason: 'Client requested early', site_id: 's' })
    await siteContractsService.updateTransport('h', { ...transport, qty_handed_over: 900, status: 'accepted' })
    expect(state.mock.calls[2].ops.find(x => x[0] === 'update')[1]).toEqual(transport)
  })

})

it('uses trimmed short names and falls back to the full name or Client', () => {
  expect(clientLabel({ client_short_name: ' Bilaad ', client_name: 'Bilaad Realty' })).toBe('Bilaad')
  expect(clientLabel({ client_short_name: ' ', client_name: 'Bilaad Realty' })).toBe('Bilaad Realty')
  expect(clientLabel({})).toBe('Client')
  expect(clientLabel(null)).toBe('Client')
})
it('finds duplicate waybills only at this site and excludes the edited row', async () => {
  state.resolve = () => ({ data: [], error: null }); state.mock.calls.length = 0
  await siteContractsService.findByWaybill('s', 'WB1', 'h')
  expect(state.mock.calls[0]).toEqual({ table: 'block_handovers', ops: [
    ['select', 'id, handover_date, block_type, qty_handed_over'],
    ['eq', 'site_id', 's'], ['eq', 'waybill_no', 'WB1'], ['neq', 'id', 'h'],
  ] })
  await siteContractsService.findByWaybill('s', 'WB1')
  expect(state.mock.calls[1].ops.some(x => x[0] === 'neq')).toBe(false)
  state.resolve = () => ({ data: null, error: { message: 'lookup failed' } })
  await expect(siteContractsService.findByWaybill('s', 'WB1')).rejects.toMatchObject({ message: 'lookup failed' })
})

it('passes cured stock arguments including the optional exclusion and surfaces errors', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: { applies: true, available: 70 }, error: null })
  await expect(siteContractsService.curedStock('s', '9 Inch Block', '2026-11-26')).resolves.toMatchObject({ available: 70 })
  expect(state.mock.calls[0]).toEqual({ rpc: 'site_cured_stock', args: { p_site_id: 's', p_block_type: '9 Inch Block', p_date: '2026-11-26', p_exclude_id: null } })
  await siteContractsService.curedStock('s', '9 Inch Block', '2026-11-26', 'h')
  expect(state.mock.calls[1].args.p_exclude_id).toBe('h')
  state.resolve = () => ({ data: null, error: { message: 'Curing lookup failed' } })
  await expect(siteContractsService.curedStock('s', '9 Inch Block', '2026-11-26')).rejects.toMatchObject({ message: 'Curing lookup failed' })
})
it('sends early_reason on create but never sends computed under_cure_qty', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: { id: 'h' }, error: null })
  await siteContractsService.createHandover({ site_id: 's', early_reason: 'Urgent client request', under_cure_qty: 999 })
  expect(state.mock.calls[0].ops.find(o => o[0] === 'insert')[1]).toEqual({ site_id: 's', early_reason: 'Urgent client request' })
})

it('updateBreakage whitelists three keys and surfaces zero-row and database failures', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: [{ id: 'h' }], error: null })
  const patch = { broken_loading: 3, broken_offloading: 4, early_reason: 'Urgent client request' }
  await siteContractsService.updateBreakage('h', { ...patch, qty_handed_over: 900, under_cure_qty: 5 })
  expect(state.mock.calls[0].ops.find(o => o[0] === 'update')[1]).toEqual(patch)
  expect(state.mock.calls[0].ops).toContainEqual(['eq', 'id', 'h'])
  state.resolve = () => ({ data: [], error: null })
  await expect(siteContractsService.updateBreakage('h', patch)).rejects.toThrow(/not saved/)
  state.resolve = () => ({ data: null, error: { message: 'Only 70 blocks are ready.' } })
  await expect(siteContractsService.updateBreakage('h', patch)).rejects.toMatchObject({ message: 'Only 70 blocks are ready.' })
})

it('reads only the latest approved stock-count date and returns null on empty/error results', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: [{ count_date: '2026-11-27' }], error: null })
  await expect(siteContractsService.lastApprovedCountDate('s')).resolves.toBe('2026-11-27')
  expect(state.mock.calls[0]).toEqual({ table: 'stock_counts', ops: [
    ['select', 'count_date'], ['eq', 'site_id', 's'], ['eq', 'status', 'approved'],
    ['order', 'count_date', { ascending: false }], ['limit', 1],
  ] })
  state.resolve = () => ({ data: [], error: null })
  await expect(siteContractsService.lastApprovedCountDate('s')).resolves.toBeNull()
  state.resolve = () => ({ data: null, error: { message: 'Not readable' } })
  await expect(siteContractsService.lastApprovedCountDate('s')).resolves.toBeNull()
  state.resolve = () => { throw new Error('Network failure') }
  await expect(siteContractsService.lastApprovedCountDate('s')).resolves.toBeNull()
})
it('sends detail RPC arguments, null photo to retain it, and null requisition to unlink', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: { id: 'receipt', photo_path: 'existing.jpg' }, error: null })
  const details = { supplier: 'Vendor', ref: 'WB1', notes: 'Updated note', requisitionId: '' }
  await expect(siteContractsService.updateReceiptDetails('receipt', details)).resolves.toMatchObject({ photo_path: 'existing.jpg' })
  expect(state.mock.calls[0]).toEqual({ rpc: 'update_material_receipt_details', args: {
    p_id: 'receipt', p_supplier: 'Vendor', p_ref: 'WB1', p_notes: 'Updated note', p_photo_path: null, p_requisition_id: null,
  } })
  await siteContractsService.updateReceiptDetails('receipt', { ...details, photoPath: 'new.jpg', requisitionId: 'req' })
  expect(state.mock.calls[1].args).toMatchObject({ p_photo_path: 'new.jpg', p_requisition_id: 'req' })
  state.resolve = () => ({ data: null, error: { message: 'This delivery is voided.' } })
  await expect(siteContractsService.updateReceiptDetails('receipt', details)).rejects.toMatchObject({ message: 'This delivery is voided.' })
})

it('calls delivery cost with the requested period and updates only loading_paid', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: [{ id: 'h' }], error: null })
  await siteContractsService.deliveryCost('s', '2026-11-01', '2026-11-26')
  expect(state.mock.calls[0]).toEqual({ rpc: 'site_delivery_cost', args: { p_site_id: 's', p_from: '2026-11-01', p_to: '2026-11-26' } })
  await siteContractsService.updateLoadingPaid('h', 4000)
  expect(state.mock.calls[1].ops.find(o => o[0] === 'update')[1]).toEqual({ loading_paid: 4000 })
  await siteContractsService.updateLoadingPaid('h', null)
  expect(state.mock.calls[2].ops.find(o => o[0] === 'update')[1]).toEqual({ loading_paid: null })
  state.resolve = () => ({ data: [], error: null })
  await expect(siteContractsService.updateLoadingPaid('h', 4000)).rejects.toThrow(/not saved/)
  state.resolve = () => ({ data: null, error: { message: 'Choose a valid period.' } })
  await expect(siteContractsService.deliveryCost('s', '', '')).rejects.toMatchObject({ message: 'Choose a valid period.' })
})

it('calls the site cost summary with exact site and period arguments and surfaces errors', async () => {
  state.mock.calls.length = 0
  state.resolve = () => ({ data: { site_id: 's' }, error: null })
  await expect(siteContractsService.costSummary('s', '2026-12-01', '2026-12-04')).resolves.toMatchObject({ site_id: 's' })
  expect(state.mock.calls[0]).toEqual({ rpc: 'site_cost_summary', args: { p_site_id: 's', p_from: '2026-12-01', p_to: '2026-12-04' } })
  state.resolve = () => ({ data: null, error: { message: 'Choose a valid period.' } })
  await expect(siteContractsService.costSummary('s', '', '')).rejects.toMatchObject({ message: 'Choose a valid period.' })
})
