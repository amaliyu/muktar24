import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { FuelLogTab, MaintenanceTab } from './VehicleRegistry'
const f = vi.hoisted(() => ({ calls: [] }))
vi.mock('../lib/supabase', async () => {
  const { createSupabaseMock } = await import('../test/supabaseMock')
  const mock = createSupabaseMock((table, ops) => {
    if (table === 'vehicle_maintenance' && ops.some(o => o[0] === 'insert')) return { data: { id: 'maintenance' } }
    if (table === 'vehicle_maintenance') return { data: [{ id: 'm', maintenance_date: '2026-11-24', maintenance_type: 'Routine', cost: 0, site: { name: 'Kado repair site' } }] }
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

it.each([['', null], ['life', 'life']])('tags a repair with site %s and shows the joined site name', async (choice, expected) => {
  render(<MaintenanceTab vehicleId="v" vehicleNumber="TRUCK1" />)
  expect(await screen.findByText('Kado repair site')).toBeInTheDocument()
  fireEvent.click(screen.getByRole('button', { name: '+ Add Maintenance Record' }))
  await screen.findByRole('option', { name: 'Life Camp' })
  fireEvent.change(screen.getByLabelText('Site where the fault happened'), { target: { value: choice } })
  fireEvent.click(screen.getByRole('button', { name: 'Save Record' }))
  await waitFor(() => expect(f.calls.find(c => c.table === 'vehicle_maintenance' && c.ops.some(o => o[0] === 'insert'))?.ops.find(o => o[0] === 'insert')[1]).toMatchObject({ site_id: expected, vehicle_id: 'v' }))
  expect(f.calls.find(c => c.table === 'vehicle_maintenance').ops).toContainEqual(['select', '*, site:site_id(name)'])
})
