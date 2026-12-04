import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import App, { PaymentRequestsPage, ROLE_PAGES } from './App'
import { AssignedSiteProvider } from './components/AssignedSite'
import { DUTSE_SITE_ID } from './services/sites'

const f = vi.hoisted(() => ({
  site: 'kado', create: vi.fn(), vendors: vi.fn(), calls: [], others: [], statuses: ['draft'],
  list: async () => f.statuses.map((status, index) => ({ id: status + '-' + index, requested_by: f.others.includes(index) ? 'other' : 'manager', requester: { full_name: f.others.includes(index) ? 'Other Requester' : 'Test Worker' }, reference: 'PR-0' + (index + 1), status, amount: 200, purpose: status, created_at: '2026-11-19', site_id: 'kado', ...(f.rowOverrides?.[index] || {}) })),
}))
vi.mock('./components/NotificationBell', () => ({ default: ({ onNavigate }) =>
  <button onClick={() => onNavigate('payment_requests', 'draft-0')}>Follow payment link</button>,
}))
vi.mock('pdfjs-dist', () => ({ GlobalWorkerOptions: {} }))
vi.mock('./lib/supabase', async () => {
  const { createSupabaseMock } = await import('./test/supabaseMock')
  const fixture = createSupabaseMock(table => ({ error: null, data:
    table === 'user_profiles' ? { id: 'manager', role: 'staff', full_name: 'Test Worker', is_active: true } : table === 'rpc:backfill_payment_request_at_site' ? { id: 'backfilled' } : table === 'user_profiles_directory' ? [{ id: 'manager', full_name: 'Test Worker' }] : table === 'rpc:my_assigned_site' ? f.site : table === 'production_sites' ? [
      { id: '00000000-0000-4000-8000-000000000001', name: 'Dutse Factory', site_type: 'factory' },
      { id: 'kado', name: 'Kado Site (Sequoia)', site_type: 'client_site' },
      { id: 'life-camp', name: 'Life Camp Site (Bilaad)', site_type: 'client_site' },
    ] : [] })); f.calls = fixture.calls; return { supabase: { ...fixture.supabase, auth: {
    getSession: async () => ({ data: { session: { user: { id: 'manager' }, expires_at: Math.floor(Date.now() / 1000) + 3600 } } }),
    onAuthStateChange: () => ({ data: { subscription: { unsubscribe() {} } } }),
  } } }
})
vi.mock('./services/paymentRequests', async importOriginal => ({
  paymentRequestsService: { ...(await importOriginal()).paymentRequestsService, list: f.list, listMine: f.list, create: f.create, getActiveSuppliers: f.vendors },
}))

beforeEach(() => {
  vi.clearAllMocks()
  f.site = 'kado'
  f.calls.length = 0
  f.statuses = ['draft']
  f.others = []
  f.rowOverrides = {}
  f.create.mockResolvedValue({ reference: 'PR-02' })
  f.vendors.mockResolvedValue([{ id: 'supplier', company_name: 'Test Vendor' }])
})
afterEach(cleanup)

const openPage = (role, effectiveRoles) => render(<AssignedSiteProvider>
  <PaymentRequestsPage userProfile={{ id: 'manager', role, effectiveRoles, full_name: 'Test Worker' }} />
</AssignedSiteProvider>)
const newRequest = async () => {
  fireEvent.click(await screen.findByRole('button', { name: /New Request/ }))
  return (await screen.findByText('New Payment Request')).parentElement
}
const change = (element, value) => fireEvent.change(element, { target: { value } })

it('lets a Kado assistant manager submit a typed-payee request for Kado', async () => {
  const pages = ROLE_PAGES.assistant_production_manager
  expect(pages).toContain('payment_requests')
  expect(pages.indexOf('payment_requests')).toBeLessThan(pages.indexOf('messages'))
  openPage('assistant_production_manager')
  const form = within(await newRequest())
  expect(await form.findByText('Kado Site (Sequoia)')).toBeInTheDocument()
  expect(form.queryByRole('option', { name: 'Dutse Factory' })).not.toBeInTheDocument()
  expect(form.queryByRole('button', { name: 'Existing Vendor' })).not.toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /Backfill|Recall/ })).not.toBeInTheDocument()
  expect(form.getByText('Diesel → Production Fuel. Cement or dust → Raw Materials.')).toBeInTheDocument()
  change(form.getByPlaceholderText('0'), '1000')
  change(form.getByPlaceholderText(/Brief description/), 'Diesel')
  change(form.getByPlaceholderText('Person or business name'), 'Fuel seller')
  change(form.getByPlaceholderText('10-digit account number'), '0000000001')
  fireEvent.click(form.getByRole('button', { name: 'Submit Request' }))
  await waitFor(() => expect(f.create).toHaveBeenCalledWith(expect.objectContaining({
    site_id: 'kado', payee_name: 'Fuel seller', payee_account_number: '0000000001', supplier_id: null,
  })))
  expect(f.vendors).not.toHaveBeenCalled()
})

it('shows the page without a New Request action for an unassigned assistant manager', async () => {
  f.site = null
  openPage('assistant_production_manager')
  await screen.findByText('Payment Requests', { exact: true })
  expect(screen.queryByRole('button', { name: /New Request/ })).not.toBeInTheDocument()
})

it('keeps vendor and backfill access for assigned logistics, with the Life Camp site fixed', async () => {
  f.site = 'life-camp'
  openPage('logistics_manager', ['logistics_manager', 'assistant_production_manager'])
  expect(await screen.findByRole('button', { name: /Backfill Entry/ })).toBeInTheDocument()
  const form = within(await newRequest())
  expect(await form.findByText('Life Camp Site (Bilaad)')).toBeInTheDocument()
  expect(form.queryByRole('option', { name: 'Dutse Factory' })).not.toBeInTheDocument()
  expect(await form.findByRole('option', { name: 'Test Vendor' })).toBeInTheDocument()
  // Main exposes Recall to ICO and MD in their approval queues, not in the logistics draft list.
  expect(screen.queryByRole('button', { name: 'Recall' })).not.toBeInTheDocument()
})

it('keeps the Dutse picker default for an unassigned production manager', async () => {
  f.site = null
  openPage('production_manager')
  const form = within(await newRequest())
  expect((await form.findByRole('option', { name: 'Dutse Factory' })).parentElement).toHaveValue(DUTSE_SITE_ID)
  expect(await form.findByRole('option', { name: 'Test Vendor' })).toBeInTheDocument()
})

it('honours supplier access granted through an effective role', async () => {
  openPage('assistant_production_manager', ['assistant_production_manager', 'logistics_manager'])
  const form = within(await newRequest())
  expect(await form.findByRole('option', { name: 'Test Vendor' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /Backfill Entry/ })).toBeInTheDocument()
})

it('shows the union of ICO and granted accountant actions and queues', async () => {
  f.statuses = ['draft', 'ico_approved', 'md_approved', 'funded', 'disbursed']
  openPage('ico', ['ico', 'accountant'])
  expect(await screen.findByRole('button', { name: 'Approve' })).toBeInTheDocument()
  for (const name of ['Mark Funded', 'Mark Disbursed', 'Close', 'Override Close']) {
    expect(screen.getByRole('button', { name })).toBeInTheDocument()
  }
  expect(screen.queryByText('PR-02')).not.toBeInTheDocument()
})

it('keeps approval and backfill for a plain ICO without accountant actions', async () => {
  f.statuses = ['draft', 'md_approved', 'funded', 'disbursed']
  openPage('ico')
  expect(await screen.findByRole('button', { name: 'Approve' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: /Backfill Entry/ })).toBeInTheDocument()
  expect(screen.queryByRole('button', { name: /Mark Funded|Mark Disbursed|Override Close/ })).not.toBeInTheDocument()
})

it('shows Close and Override Close only once for an MD with an accountant grant', async () => {
  f.statuses = ['disbursed']
  openPage('md', ['md', 'accountant'])
  expect(await screen.findByRole('button', { name: 'Close' })).toBeInTheDocument()
  expect(screen.getAllByRole('button', { name: 'Override Close' })).toHaveLength(1)
})

it('requires a site on backfill and passes it to the site-aware RPC', async () => {
  f.site = null
  openPage('accountant')
  fireEvent.click(await screen.findByRole('button', { name: /Backfill Entry/ }))
  const title = screen.getByText(/Backfill Historical Entry/)
  const form = within(title.parentElement)
  const site = form.getByLabelText('Site *')
  const save = form.getByRole('button', { name: 'Record Historical Entry' })
  expect(site).toHaveValue('')
  expect(save).toBeDisabled()
  change(site, 'kado')
  const worker = await form.findByRole('option', { name: 'Test Worker' })
  change(worker.parentElement, worker.value)
  change(title.parentElement.querySelector('input[type=date]'), '2026-11-01')
  change(form.getByPlaceholderText('0'), '1000')
  change(form.getByPlaceholderText(/Brief description/), 'Historical fuel')
  change(form.getByPlaceholderText(/originally authorised/), 'Approved by MD')
  fireEvent.click(form.getByRole('button', { name: 'New Payee' }))
  change(form.getByPlaceholderText('Person or business name'), 'Fuel supplier')
  fireEvent.click(save)
  await waitFor(() => expect(f.calls.find(call => call.rpc === 'backfill_payment_request_at_site')?.args).toMatchObject({
    p_site_id: 'kado', p_requested_by: 'manager', p_amount: 1000, p_payee_name: 'Fuel supplier',
  }))
})

it('keeps the reviewer layout and only lets a reviewer edit their own draft', async () => {
  f.statuses = ['draft', 'draft', 'md_approved', 'funded', 'disbursed']
  f.others = [0]
  openPage('ico', ['ico', 'accountant', 'hr_officer'])
  expect(await screen.findByText('Review and process payment requests')).toBeInTheDocument()
  expect(await screen.findByRole('columnheader', { name: 'Requested By' })).toBeInTheDocument()
  expect(screen.getByText(/these requests across all initiators/)).toBeInTheDocument()
  expect(screen.queryByText(/\(your requests\)/)).not.toBeInTheDocument()
  expect(screen.getByRole('button', { name: /New Request/ })).toBeInTheDocument()
  const other = within(screen.getByText('PR-01').closest('tr'))
  expect(other.getByText('Other Requester')).toBeInTheDocument()
  expect(other.getByRole('button', { name: 'Approve' })).toBeInTheDocument()
  expect(other.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument()
  expect(within(screen.getByText('PR-02').closest('tr')).getByRole('button', { name: 'Edit' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Mark Funded' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Close' })).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Override Close' })).toBeInTheDocument()
  fireEvent.click(other.getByRole('button', { name: 'View' }))
  expect(screen.getByText('Requested by', { exact: true })).toBeInTheDocument()
  expect(screen.getAllByText('Other Requester')).toHaveLength(2)
})

it('keeps the initiator layout and Edit on an owned draft for a production manager', async () => {
  f.site = null
  openPage('production_manager')
  expect(await screen.findByText('Submit and track your payment requests')).toBeInTheDocument()
  expect(await screen.findByRole('button', { name: 'Edit' })).toBeInTheDocument()
  expect(screen.queryByRole('columnheader', { name: 'Requested By' })).not.toBeInTheDocument()
})

it('falls back to the default page when a notification links to a restricted payment page', async () => {
  f.site = null
  render(<App />)
  const link = await screen.findByRole('button', { name: 'Follow payment link' })
  expect(await within(screen.getByRole('main')).findByText('Messages', { exact: true })).toBeInTheDocument()
  fireEvent.click(within(screen.getByRole('navigation')).getByText('My Profile', { exact: true }))
  expect(within(screen.getByRole('main')).getByText('My Profile', { exact: true })).toBeInTheDocument()
  fireEvent.click(link)
  expect(await within(screen.getByRole('main')).findByText('Messages', { exact: true })).toBeInTheDocument()
  expect(within(screen.getByRole('main')).queryByText('Payment Requests', { exact: true })).not.toBeInTheDocument()
  expect(f.calls.some(call => call.table === 'payment_requests')).toBe(false)
})

it('requires a reason for an own-account payment and includes the flags in its payload', async () => {
  openPage('assistant_production_manager')
  const form = within(await newRequest())
  change(form.getByPlaceholderText('0'), '1000')
  change(form.getByPlaceholderText(/Brief description/), 'Pay loading team')
  change(form.getByPlaceholderText('Person or business name'), 'Loader team')
  fireEvent.click(form.getByRole('checkbox', { name: 'Paid into my own account (no vendor or labourer account)' }))
  const submit = form.getByRole('button', { name: 'Submit Request' })
  expect(submit).toBeDisabled()
  expect(form.getByText(/Say why this is paid into your own account/)).toBeInTheDocument()
  change(form.getByLabelText('Why your own account?'), 'short')
  expect(submit).toBeDisabled()
  change(form.getByLabelText('Why your own account?'), '  The labourers have no bank account  ')
  fireEvent.click(submit)
  await waitFor(() => expect(f.create).toHaveBeenCalledWith(expect.objectContaining({ paid_to_requester: true, own_account_reason: 'The labourers have no bank account' })))
})
it('auto-ticks matching payee/account names and lets the requester untick it', async () => {
  openPage('assistant_production_manager')
  const form = within(await newRequest())
  change(form.getByPlaceholderText('Person or business name'), '  TEST   Worker  ')
  const own = form.getByRole('checkbox', { name: 'Paid into my own account (no vendor or labourer account)' })
  await waitFor(() => expect(own).toBeChecked())
  expect(form.getByText('This looks like your own account.')).toBeInTheDocument()
  fireEvent.click(own)
  expect(own).not.toBeChecked()
  change(form.getByPlaceholderText('0'), '1000')
  change(form.getByPlaceholderText(/Brief description/), 'Reimbursement')
  fireEvent.click(form.getByRole('button', { name: 'Submit Request' }))
  await waitFor(() => expect(f.create).toHaveBeenCalledWith(expect.objectContaining({ paid_to_requester: false, own_account_reason: null })))
})
it('shows overdue receipts and the ICO own-account filter includes disbursed requests', async () => {
  f.site = null
  f.statuses = ['draft', 'disbursed']
  f.rowOverrides = { 1: { paid_to_requester: true, own_account_reason: 'Loader has no account', evidence_due_on: '2020-01-01' } }
  openPage('ico')
  fireEvent.click(await screen.findByRole('button', { name: 'Own account — receipts due' }))
  expect(await screen.findByText('Own account', { exact: true })).toBeInTheDocument()
  expect(screen.getByText('Loader has no account')).toBeInTheDocument()
  expect(screen.getByText(/Receipts overdue since/)).toHaveStyle({ color: '#f06b6b' })
  expect(screen.queryByText('PR-01')).toBeNull()
})
it('gives Cost against budget the same role access as the daily scorecard', () => {
  for (const pages of Object.values(ROLE_PAGES)) {
    if (Array.isArray(pages)) expect(pages.includes('site_costs')).toBe(pages.includes('site_scorecard'))
  }
})
it('prefills own-account fields on edit and clears the saved reason when unticked', async () => {
  f.rowOverrides = { 0: { paid_to_requester: true, own_account_reason: 'Existing reason for payment', payee_name: 'Fuel vendor' } }
  openPage('assistant_production_manager')
  fireEvent.click(await screen.findByRole('button', { name: 'Edit', exact: true }))
  const form = within((await screen.findByText(/Edit Request — PR-01/)).parentElement)
  const own = form.getByRole('checkbox', { name: 'Paid into my own account (no vendor or labourer account)' })
  expect(own).toBeChecked()
  expect(form.getByLabelText('Why your own account?')).toHaveValue('Existing reason for payment')
  fireEvent.click(own)
  fireEvent.click(form.getByRole('button', { name: 'Save Changes' }))
  await waitFor(() => expect(f.calls.find(c => c.table === 'payment_requests' && c.ops.some(o => o[0] === 'update'))?.ops.find(o => o[0] === 'update')[1]).toMatchObject({ paid_to_requester: false, own_account_reason: null }))
})
