import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import MaterialReceiving, { ReceivingForm } from './MaterialReceiving'
import { siteContractsService as api } from '../../services/siteContracts'
import { requisitionsService } from '../../services/requisitions'
import { compressImage } from '../../utils/compressImage'
const f = vi.hoisted(() => ({
  rows: [], sites: [{ id: 'dutse', code: 'DUTSE', name: 'Dutse', site_type: 'factory' }, { id: 'other', code: 'OTHER', name: 'Other', site_type: 'factory' }],
}))
vi.mock('../../lib/supabase', () => ({ supabase: {} }))
vi.mock('../../services/sites', () => ({ DUTSE_SITE_ID: 'dutse', siteName: () => 'Dutse' }))
vi.mock('../SitePicker', () => ({
  useSites: () => ({ sites: f.sites }),
  default: ({ value, onChange, allowAll, style }) => <select aria-label={allowAll ? 'Filter site' : 'Entry site'} style={style} value={value} onChange={e => onChange(e.target.value)}>
    {allowAll && <option value="">All</option>}<option value="dutse">Dutse</option><option value="other">Other</option>
  </select>,
}))
vi.mock('../../services/storage', () => ({ getSignedDocUrl: vi.fn(async () => 'signed-photo') }))
vi.mock('../../utils/compressImage', () => ({ compressImage: vi.fn() }))
vi.mock('../../services/requisitions', () => ({ requisitionsService: { list: vi.fn() } }))
vi.mock('../../services/siteContracts', () => ({
  lagosToday: () => '2026-12-21',
  siteContractsService: {
    listReceipts: vi.fn(async () => f.rows),
    lastApprovedCountDate: vi.fn(),
    listSiteItems: vi.fn(async () => [{ id: 'cement', name: 'Cement', unit: 'bags', owner: 'apcl', site_id: 'dutse' }]),
    openMaterialRequests: vi.fn(async () => []), listSupplierNames: vi.fn(async () => []),
    recordReceipt: vi.fn(), updateReceiptDetails: vi.fn(), uploadPhoto: vi.fn(),
  },
}))
const receipt = {
  id: 'r', site_id: 'dutse', item_id: 'cement', item: { name: 'Cement', unit: 'bags', owner: 'apcl' },
  received_on: '2026-11-20', received_by_name: 'Recorder Name',
  supplier_or_source: 'Recorder Name', truck_or_waybill_ref: 'WB123', notes: 'Original note',
  requisition_id: 'closed-req', photo_path: 'existing.jpg', qty_delivered: 10, qty_accepted: 10, supply_only: true,
}
const change = (label, value) => fireEvent.change(screen.getByLabelText(label), { target: { value } })
beforeEach(() => {
  vi.setSystemTime(new Date('2026-12-21T10:00:00Z'))
  vi.clearAllMocks()
  f.rows = [{ ...receipt }]
  api.lastApprovedCountDate.mockResolvedValue(null)
  api.recordReceipt.mockResolvedValue('new')
  api.updateReceiptDetails.mockResolvedValue(receipt)
  api.uploadPhoto.mockResolvedValue('DUTSE/receipts/2026-11-20/new.jpg')
  compressImage.mockImplementation(async file => file)
  requisitionsService.list.mockResolvedValue([
    { id: 'closed-req', site_id: 'dutse', reference: 'REQ-CLOSED', status: 'closed', qty_total: 500 },
    { id: 'sent', site_id: 'dutse', reference: 'REQ-SENT', status: 'sent', qty_total: 100 },
    { id: 'approved', site_id: 'dutse', reference: 'REQ-APPROVED', status: 'client_approved', qty_total: 200 },
    { id: 'draft', site_id: 'dutse', reference: 'REQ-DRAFT', status: 'draft' },
    { id: 'foreign', site_id: 'other', reference: 'REQ-OTHER', status: 'sent' },
  ])
})
afterEach(() => { cleanup(); vi.useRealTimers() })
async function details(role = 'store_officer') {
  render(<MaterialReceiving userProfile={{ role }} />)
  fireEvent.click(await screen.findByRole('button', { name: 'Add details' }))
  return within(screen.getByRole('button', { name: 'Save details' }).parentElement.parentElement)
}
async function fillForm() {
  await screen.findByRole('option', { name: 'Cement (bags)' })
  change('Item *', 'cement'); change('Delivered *', '10')
}
it('shows the supply-only pill and prefills editable details including a closed requisition', async () => {
  const dlg = await details()
  expect(screen.getByText('Supply only')).toBeInTheDocument()
  expect(screen.getByText('Before a stock count — stock not changed')).toBeInTheDocument()
  expect(dlg.getByLabelText('Supplier / vendor')).toHaveValue('Recorder Name')
  expect(dlg.getByLabelText('Truck / waybill / delivery note no.')).toHaveValue('WB123')
  expect(dlg.getByLabelText('Notes')).toHaveValue('Original note')
  await dlg.findByRole('option', { name: /REQ-CLOSED/ })
  expect(dlg.getByLabelText('Requisition')).toHaveValue('closed-req')
  expect(dlg.getAllByRole('option').map(x => x.value)).toEqual(['', 'closed-req', 'sent', 'approved'])
  expect(requisitionsService.list).toHaveBeenCalledWith('dutse', ['sent', 'client_approved', 'closed'])
  expect(dlg.getByText("Quantities and dates can't change here — to correct those, the MD or Store Officer voids the delivery and it is recorded again.")).toBeInTheDocument()
  expect(dlg.getByText('Enter the vendor who supplied it, not your own name.')).toBeInTheDocument()
  fireEvent.change(dlg.getByLabelText('Supplier / vendor'), { target: { value: ' recorder NAME ' } })
  expect(dlg.getByText('Enter the vendor who supplied it, not your own name.')).toBeInTheDocument()
})
it('saves trimmed details, unlinks the requisition, keeps the photo when none is chosen, and reloads', async () => {
  const dlg = await details('md')
  fireEvent.change(dlg.getByLabelText('Supplier / vendor'), { target: { value: ' Quarry Vendor ' } })
  expect(dlg.queryByText('Enter the vendor who supplied it, not your own name.')).toBeNull()
  fireEvent.change(dlg.getByLabelText('Truck / waybill / delivery note no.'), { target: { value: ' WB456 ' } })
  fireEvent.change(dlg.getByLabelText('Notes'), { target: { value: ' Added details ' } })
  fireEvent.change(dlg.getByLabelText('Requisition'), { target: { value: '' } })
  fireEvent.click(dlg.getByRole('button', { name: 'Save details' }))
  await waitFor(() => expect(api.updateReceiptDetails).toHaveBeenCalledWith('r', { supplier: 'Quarry Vendor', ref: 'WB456', notes: 'Added details', requisitionId: null, photoPath: null }))
  expect(api.uploadPhoto).not.toHaveBeenCalled()
  await waitFor(() => expect(api.listReceipts).toHaveBeenCalledTimes(2))
  expect(screen.queryByRole('button', { name: 'Save details' })).toBeNull()
})
it('compresses and uploads a chosen photo using the receipt site and original date', async () => {
  const dlg = await details()
  const file = new File(['photo'], 'delivery.jpg', { type: 'image/jpeg' })
  fireEvent.change(dlg.getByLabelText('Photo'), { target: { files: [file] } })
  fireEvent.click(dlg.getByRole('button', { name: 'Save details' }))
  await waitFor(() => expect(compressImage).toHaveBeenCalledWith(file))
  expect(api.uploadPhoto).toHaveBeenCalledWith({ siteCode: 'DUTSE', kind: 'receipts', date: '2026-11-20', file })
  await waitFor(() => expect(api.updateReceiptDetails).toHaveBeenCalledWith('r', expect.objectContaining({ photoPath: 'DUTSE/receipts/2026-11-20/new.jpg', requisitionId: 'closed-req' })))
})
it.each(['accountant','ico','board_member'])('hides Add details from %s', async role => {
  render(<MaterialReceiving userProfile={{ role }} />)
  await screen.findByText('Supply only')
  expect(screen.queryByRole('button', { name: 'Add details' })).toBeNull()
})
it('hides Add details on voided receipts', async () => {
  f.rows = [{ ...receipt, voided: true }]
  render(<MaterialReceiving userProfile={{ role: 'md' }} />)
  await screen.findByText('Supply only')
  expect(screen.queryByRole('button', { name: 'Add details' })).toBeNull()
})
it('shows details RPC errors verbatim and keeps the dialog open', async () => {
  api.updateReceiptDetails.mockRejectedValueOnce(new Error('This delivery is voided.'))
  const dlg = await details()
  fireEvent.click(dlg.getByRole('button', { name: 'Save details' }))
  expect(await dlg.findByText('This delivery is voided.')).toBeInTheDocument()
  expect(screen.getByRole('button', { name: 'Save details' })).toBeEnabled()
})
it('shows upload errors without saving incomplete details', async () => {
  api.uploadPhoto.mockRejectedValueOnce(new Error('Photo upload failed.'))
  const dlg = await details()
  fireEvent.change(dlg.getByLabelText('Photo'), { target: { files: [new File(['p'], 'p.jpg', { type: 'image/jpeg' })] } })
  fireEvent.click(dlg.getByRole('button', { name: 'Save details' }))
  expect(await dlg.findByText('Photo upload failed.')).toBeInTheDocument()
  expect(api.updateReceiptDetails).not.toHaveBeenCalled()
})
it('shows the date hint on and before the count date, hides it after, and uses supply-only success text', async () => {
  api.lastApprovedCountDate.mockResolvedValue('2026-12-21')
  render(<ReceivingForm />)
  await fillForm()
  expect(await screen.findByText(/this will be recorded for supply only/)).toBeInTheDocument()
  change('Date received *', '2026-12-20')
  expect(screen.getByText(/this will be recorded for supply only/)).toBeInTheDocument()
  change('Date received *', '2026-12-22')
  expect(screen.queryByText(/this will be recorded for supply only/)).toBeNull()
  change('Date received *', '2026-12-21')
  fireEvent.click(screen.getByRole('button', { name: 'Record delivery' }))
  expect(await screen.findByText(/Delivery recorded for supply only .*Stock not changed/)).toBeInTheDocument()
  expect(api.listSiteItems).toHaveBeenCalledTimes(1)
})
it('keeps the normal stock-added success message after the count', async () => {
  api.lastApprovedCountDate.mockResolvedValue('2026-12-20')
  render(<ReceivingForm />)
  await fillForm()
  fireEvent.click(screen.getByRole('button', { name: 'Record delivery' }))
  expect(await screen.findByText('Delivery recorded. 10 bags added to Cement stock.')).toBeInTheDocument()
  expect(api.listSiteItems).toHaveBeenCalledTimes(2)
})
it('ignores an old site count response after the selected site changes', async () => {
  let resolve
  api.lastApprovedCountDate.mockImplementationOnce(() => new Promise(done => { resolve = done }))
  render(<ReceivingForm />)
  await fillForm()
  change('Entry site', 'other')
  await waitFor(() => expect(api.lastApprovedCountDate).toHaveBeenCalledWith('other'))
  await act(async () => { resolve('2026-12-21') })
  expect(screen.queryByText(/this will be recorded for supply only/)).toBeNull()
})
