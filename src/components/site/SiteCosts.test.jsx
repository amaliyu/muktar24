import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import SiteCosts from './SiteCosts'
import { siteContractsService as api } from '../../services/siteContracts'
const f = vi.hoisted(() => ({ assignment: null }))
vi.mock('../AssignedSite', () => ({ withAssignedSite: Component => props => <Component {...props} assignedSiteId={f.assignment} /> }))
vi.mock('../SitePicker', () => ({
  useSites: () => ({ sites: [{ id: 'factory', name: 'Dutse', site_type: 'factory' }, { id: 'kado', name: 'Kado', site_type: 'client_site' }, { id: 'life', name: 'Life Camp', site_type: 'client_site' }] }),
  FixedSite: ({ siteId }) => <div>{siteId}</div>,
}))
vi.mock('../../services/siteContracts', () => ({ siteContractsService: { costSummary: vi.fn() } }))
vi.mock('../../services/storage', () => ({ getSignedDocUrl: vi.fn() }))
const line = { key: 'cement', label: 'Cement', unit: 'bags', budget_qty: 10, actual_qty: 11, budget_amount: 10000, actual_amount: 11000, variance: 1000, spend: 11500, complete: false, note: 'Some prices are missing' }
const data = {
  site_id: 'kado', site_name: 'Kado', basis: 'Against standard prices for this site',
  prices: { cement_per_bag: 10000, dust_per_t: 12000, dust_haulage_per_t: 2000, diesel_per_l: 2000, site_running_per_day: 10000, driver_per_trip: 985 },
  production: { blocks_made: 1000, production_days: 2, lines: [line, { ...line, key: 'diesel', label: 'Diesel', unit: 'L', variance: -2000, complete: true }], budget_total: 10000, actual_total: 12000, variance: 2000, budget_per_block: 10, actual_per_block: 12 },
  delivery: { loads: 0, blocks: 0, lines: [] },
  other: [{ key: 'chippings', label: 'Chippings', unit: 't', actual_qty: 1.5, budget_qty: 0, actual_amount: null, budget_amount: null, complete: true, note: 'Quantity only' },
    { key: 'breakage', label: 'Breakage', budget_qty: 10, actual_qty: 15, complete: true }],
  overall: { over: true, complete: false, budget_total: 10000, actual_total: 12000, variance: 2000, not_in_bill_total: 50000 },
}
beforeEach(() => { vi.setSystemTime(new Date('2026-12-04T10:00:00Z')); vi.clearAllMocks(); f.assignment = null; api.costSummary.mockResolvedValue(data) })
afterEach(() => { cleanup(); vi.useRealTimers() })
it('defaults to this month and renders the banner, incomplete lines, signed amounts and quantity-only entries', async () => {
  render(<SiteCosts />)
  expect(await screen.findByText('Over budget')).toHaveStyle({ color: '#f06b6b' })
  expect(api.costSummary).toHaveBeenCalledWith('kado', '2026-12-01', '2026-12-04')
  expect(screen.getByText('Some figures are missing — see the lines marked Incomplete. The result may change.')).toHaveStyle({ color: '#f5a623' })
  expect(screen.getByText('Plus ₦50,000 not in the bill (repairs)')).toBeInTheDocument()
  const production = within(screen.getByRole('region', { name: 'Production costs' }))
  expect(production.getByText('1,000 blocks made · 2 days')).toBeInTheDocument()
  expect(production.getByText('+₦1,000')).toHaveStyle({ color: '#f06b6b' })
  expect(production.getByText('−₦2,000')).toHaveStyle({ color: '#2dd4a0' })
  expect(production.getByText('Incomplete')).toBeInTheDocument()
  expect(production.getByText('₦12 a block (budget ₦10)')).toBeInTheDocument()
  expect(screen.getByText('0 t → 1.5 t')).toBeInTheDocument()
  expect(screen.getByText('Allowed 10 · actual 15 blocks')).toHaveStyle({ color: '#f06b6b' })
  expect(screen.getByText('No deliveries in this period.')).toBeInTheDocument()
  expect(screen.queryByRole('option', { name: 'Dutse' })).toBeNull()
})
it('shows within budget in green and sends Last month, week and custom ranges', async () => {
  api.costSummary.mockResolvedValue({ ...data, overall: { ...data.overall, over: false, variance: -2000, complete: true } })
  render(<SiteCosts />)
  expect(await screen.findByText('Within budget')).toHaveStyle({ color: '#2dd4a0' })
  fireEvent.click(screen.getByRole('button', { name: 'Last month' }))
  await waitFor(() => expect(api.costSummary).toHaveBeenLastCalledWith('kado', '2026-11-01', '2026-11-30'))
  fireEvent.click(screen.getByRole('button', { name: 'This week' }))
  await waitFor(() => expect(api.costSummary).toHaveBeenLastCalledWith('kado', '2026-11-30', '2026-12-04'))
  fireEvent.click(screen.getByRole('button', { name: 'Custom' }))
  fireEvent.change(screen.getByLabelText('From'), { target: { value: '2026-12-10' } })
  expect(screen.getByText('Choose a valid period.')).toBeInTheDocument()
  fireEvent.change(screen.getByLabelText('To'), { target: { value: '2026-12-15' } })
  await waitFor(() => expect(api.costSummary).toHaveBeenLastCalledWith('kado', '2026-12-10', '2026-12-15'))
})
it('fixes an assigned site and fetches that site only', async () => {
  f.assignment = 'life'
  render(<SiteCosts />)
  await waitFor(() => expect(api.costSummary).toHaveBeenCalledWith('life', '2026-12-01', '2026-12-04'))
  expect(screen.queryByRole('combobox')).toBeNull()
})
it('hides on 42501 and surfaces other RPC errors', async () => {
  api.costSummary.mockRejectedValueOnce({ code: '42501', message: 'Not allowed' })
  const { unmount } = render(<SiteCosts />)
  await waitFor(() => expect(screen.queryByRole('heading', { name: 'Cost against budget' })).toBeNull())
  expect(screen.queryByRole('alert')).toBeNull()
  unmount()
  api.costSummary.mockRejectedValueOnce(new Error('Choose a valid period.'))
  render(<SiteCosts />)
  expect(await screen.findByRole('alert')).toHaveTextContent('Choose a valid period.')
})
it('shows an incomplete within-budget result in amber, not green', async () => {
  api.costSummary.mockResolvedValue({ ...data, overall: { ...data.overall, over: false, variance: -2000, complete: false } })
  render(<SiteCosts />)
  expect(await screen.findByText('Within budget so far — figures incomplete')).toHaveStyle({ color: '#f5a623' })
  expect(screen.queryByText('Within budget')).toBeNull()
})
