import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { FuelLogTab } from './VehicleRegistry'
const f = vi.hoisted(() => ({ calls: [] }))
vi.mock('../lib/supabase', async () => {
  const { createSupabaseMock } = await import('../test/supabaseMock')
  const mock = createSupabaseMock((table, ops) => {
    if (table === 'production_sites') return { data: [{ id: 'kado', name: 'Kado' }, { id: 'life', name: 'Life Camp' }] }
    if (table === 'vehicle_fuel_log' && ops.some(o => o[0] === 'insert')) return { data: { id: 'new' } }
    if (table === 'vehicle_fuel_log') return { data: [{ id: 'f', date: '2026-11-24', litres_dispensed: 30, total_cost: 57900, site: { name: 'Kado Site' } }] }
    return { data: [] }
  })
  f.calls = mock.calls
  return mock
})
beforeEach(() => { f.calls.length = 0 })
afterEach(cleanup)
it.each([['', null], ['life', 'life']])('sends fuel site %s and preserves litres times price calculation', async (choice, expected) => {
  render(<FuelLogTab vehicleId="v" />)
  expect(await screen.findByText('Kado Site')).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: '+ Add Fuel Entry' }))
  await screen.findByRole('option', { name: 'Life Camp' })
  expect(screen.getByLabelText('Site')).toHaveValue('')
  fireEvent.change(screen.getByLabelText('Site'), { target: { value: choice } })
  fireEvent.change(screen.getByLabelText('Litres Dispensed'), { target: { value: '30' } })
  fireEvent.change(screen.getByLabelText('Cost per Litre (₦)'), { target: { value: '1930' } })
  fireEvent.click(screen.getByRole('button', { name: 'Save Entry' }))
  await waitFor(() => expect(f.calls.find(c => c.table === 'vehicle_fuel_log' && c.ops.some(o => o[0] === 'insert'))?.ops.find(o => o[0] === 'insert')[1]).toMatchObject({ site_id: expected, vehicle_id: 'v', litres_dispensed: 30, cost_per_litre: 1930, total_cost: 57900 }))
  expect(f.calls.find(c => c.table === 'vehicle_fuel_log').ops).toContainEqual(['select', '*, site:site_id(name)'])
  expect(f.calls.find(c => c.table === 'production_sites').ops).toEqual([['select', 'id, name'], ['eq', 'site_type', 'client_site'], ['order', 'name']])
})
