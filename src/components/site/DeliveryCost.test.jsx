import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import DeliveryCost from './DeliveryCost'
import { siteContractsService as api } from '../../services/siteContracts'
vi.mock('../../services/siteContracts', () => ({ siteContractsService: { deliveryCost: vi.fn() } }))
vi.mock('../../services/storage', () => ({ getSignedDocUrl: vi.fn() }))
const totals = { loads: 9, blocks: 3600, budget_diesel_l: 63, budget_diesel: 126000, actual_diesel_l: 60, actual_diesel: 114600, fuel_entries: 2, open_tanks: 2, measured_l_per_load: null, budget_diesel_l_per_load: 7, diesel_variance: null, budget_loading: 36000, actual_loading: null, loads_without_loading_paid: 9, budget_driver: 8865, actual_driver: null, loads_without_driver: 9, budget_total: 170865, actual_recorded_total: 114600 }
const fill = { vehicle: 'Green truck', vehicle_number: 'BWR-100XB', date: '2026-11-24', litres: 30, amount: 57900, loads: 6, tank_open: true, first_fill: true, litres_per_load: 5, counts_in_measure: false }
const response = { site_name: 'Kado', totals, fills: [fill], days: [{ date: '2026-11-24', loads: 6, budget_diesel_l: 42, actual_diesel_l: 30, budget_loading: 24000, actual_loading: null }] }
const props = { siteId: 'kado', userProfile: { role: 'md' } }
beforeEach(() => {
  vi.setSystemTime(new Date('2026-11-26T10:00:00Z'))
  vi.clearAllMocks()
  api.deliveryCost.mockResolvedValue(response)
})
afterEach(() => { cleanup(); vi.useRealTimers() })
it('defaults to this month and shows open tanks, missing pay and a first fill as unmeasured', async () => {
  render(<DeliveryCost {...props} />)
  expect(await screen.findByText('9 loads · 3,600 blocks')).toBeInTheDocument()
  expect(api.deliveryCost).toHaveBeenCalledWith('kado', '2026-11-01', '2026-11-26')
  expect(screen.getByRole('button', { name: 'This month' })).toHaveAttribute('aria-pressed', 'true')
  expect(screen.getByText('Tanks still open')).toBeInTheDocument()
  expect(screen.getByText(/Not measured yet/)).toBeInTheDocument()
  expect(screen.getByText(/9 loads not recorded/)).toBeInTheDocument()
  expect(screen.getByText(/Green truck BWR-100XB/)).toHaveTextContent('30 L · ₦57,900 · 6 loads · 5 L a load so far')
  expect(screen.getByText('Tank open')).toBeInTheDocument()
  expect(screen.getByText('First fill — includes the drive to site, not a true measure')).toBeInTheDocument()
  expect(screen.getByText(/9 loads without a driver/)).toBeInTheDocument()
  expect(screen.getByText("Monthly pay spread over the month's trips")).toBeInTheDocument()
  expect(screen.getByText('Recorded so far')).toBeInTheDocument()
  expect(within(screen.getByText('Loaders', { selector: 'td' }).closest('tr')).getAllByRole('cell')[3]).toBeEmptyDOMElement()
  fireEvent.click(screen.getByText('By day'))
  expect(screen.getByText('Diesel L budget/bought: 42 / 30')).toBeInTheDocument()
})
it('uses Monday to today for this week, including Lagos dates across UTC midnight', async () => {
  vi.setSystemTime(new Date('2026-11-29T23:30:00Z')) // Monday in Lagos
  render(<DeliveryCost {...props} />)
  await screen.findByText('9 loads · 3,600 blocks')
  fireEvent.click(screen.getByRole('button', { name: 'This week' }))
  await waitFor(() => expect(api.deliveryCost).toHaveBeenLastCalledWith('kado', '2026-11-30', '2026-11-30'))
})
it('shows measured litres per load and positive variance in red', async () => {
  api.deliveryCost.mockResolvedValue({ ...response, totals: { ...totals, measured_l_per_load: 8.5, diesel_variance: 12000, actual_loading: 40000, loads_without_loading_paid: 0, loading_variance: 4000 },
    fills: [{ ...fill, tank_open: false, first_fill: false, counts_in_measure: true, litres_per_load: 8.5 }] })
  render(<DeliveryCost {...props} />)
  expect(await screen.findByText('Measured: 8.5 L a load (budget 7 L)')).toHaveStyle({ color: '#f06b6b' })
  expect(screen.getByText('+₦12,000')).toHaveStyle({ color: '#f06b6b' })
  expect(screen.getByText('+₦4,000')).toHaveStyle({ color: '#f06b6b' })
  expect(screen.getByText('Measured', { exact: true })).toHaveStyle({ color: '#f06b6b' })
})
it('shows at-budget measurement and negative variance in green, and prompts missing fuel', async () => {
  api.deliveryCost.mockResolvedValue({ ...response, fills: [], totals: { ...totals, fuel_entries: 0, measured_l_per_load: 7, diesel_variance: -12000 } })
  render(<DeliveryCost {...props} />)
  expect(await screen.findByText('Measured: 7 L a load (budget 7 L)')).toHaveStyle({ color: '#2dd4a0' })
  expect(screen.getByText('−₦12,000')).toHaveStyle({ color: '#2dd4a0' })
  expect(screen.getByText(/No truck diesel recorded for this site/)).toBeInTheDocument()
})
it('supports a custom range and does not query an invalid range', async () => {
  render(<DeliveryCost {...props} />)
  await screen.findByText('9 loads · 3,600 blocks')
  fireEvent.click(screen.getByRole('button', { name: 'Custom' }))
  fireEvent.change(screen.getByLabelText('From'), { target: { value: '2026-12-01' } })
  expect(screen.getByText('Choose a valid period.')).toBeInTheDocument()
  const before = api.deliveryCost.mock.calls.length
  fireEvent.change(screen.getByLabelText('To'), { target: { value: '2026-11-30' } })
  expect(api.deliveryCost).toHaveBeenCalledTimes(before)
  fireEvent.change(screen.getByLabelText('To'), { target: { value: '2026-12-05' } })
  await waitFor(() => expect(api.deliveryCost).toHaveBeenLastCalledWith('kado', '2026-12-01', '2026-12-05'))
})
it('hides the card silently for 42501, but shows other RPC errors', async () => {
  api.deliveryCost.mockRejectedValueOnce({ code: '42501', message: 'Not allowed' })
  const { rerender } = render(<DeliveryCost {...props} />)
  await waitFor(() => expect(screen.queryByRole('region', { name: 'Delivery cost' })).toBeNull())
  expect(screen.queryByRole('alert')).toBeNull()
  api.deliveryCost.mockRejectedValueOnce(new Error('Choose a valid period.'))
  rerender(<DeliveryCost {...props} revision={1} />)
  expect(await screen.findByRole('alert')).toHaveTextContent('Choose a valid period.')
})
it('never calls the RPC for an unrelated role', async () => {
  render(<DeliveryCost {...props} userProfile={{ role: 'hr_officer' }} />)
  expect(screen.queryByRole('region')).toBeNull()
  expect(api.deliveryCost).not.toHaveBeenCalled()
})
it('reloads for another site or a revision, without showing previous site data', async () => {
  const { rerender } = render(<DeliveryCost {...props} />)
  await screen.findByText('9 loads · 3,600 blocks')
  rerender(<DeliveryCost {...props} siteId="life" />)
  await waitFor(() => expect(api.deliveryCost).toHaveBeenCalledWith('life', '2026-11-01', '2026-11-26'))
  rerender(<DeliveryCost {...props} siteId="life" revision={1} />)
  await waitFor(() => expect(api.deliveryCost).toHaveBeenCalledTimes(3))
})
it('marks a later fill that includes the drive to site as not a true measure', async () => {
  api.deliveryCost.mockResolvedValue({ ...response, fills: [{ ...fill, vehicle: 'Yellow truck', vehicle_number: 'RBC-588YD', first_fill: false, positioning: true, loads: 3, litres_per_load: 10 }] })
  render(<DeliveryCost {...props} />)
  expect(await screen.findByText('Includes the drive to site — not a true measure')).toBeInTheDocument()
  expect(screen.queryByText('First fill — includes the drive to site, not a true measure')).not.toBeInTheDocument()
})

it('compares actual driver pay against the trip budget only when every load has a driver', async () => {
  api.deliveryCost.mockResolvedValue({ ...response, totals: { ...totals, actual_driver: 44032, budget_driver: 8865, loads_without_driver: 0 } })
  render(<DeliveryCost {...props} />)
  expect(await screen.findByText('+₦35,167')).toHaveStyle({ color: '#f06b6b' })
  expect(screen.getByText('₦44,032')).toBeInTheDocument()
})
