import { it, expect, vi, afterEach } from 'vitest'
const pdf = vi.hoisted(() => ({ texts: [] }))
vi.mock('jspdf', () => ({ default: class {
  constructor() { this.internal = { pageSize: { getWidth: () => 210, getHeight: () => 297 }, getNumberOfPages: () => 1 }; this.lastAutoTable = { finalY: 100 } }
  setFontSize() {} setFont() {} setTextColor() {} setDrawColor() {} setFillColor() {} setLineWidth() {} line() {} rect() {} roundedRect() {} circle() {} addImage() {} addPage() {} setPage() {} setLineDashPattern() {}
  getTextWidth(v) { return String(v).length } getStringUnitWidth(v) { return String(v).length / 10 } getFontSize() { return 10 } getNumberOfPages() { return 1 }
  text(value) { pdf.texts.push(Array.isArray(value) ? value.join(' ') : String(value)) }
  splitTextToSize(value) { return [value] }
  save() {} output() { return '' }
} }))
vi.mock('jspdf-autotable', () => ({ default: vi.fn() }))
import { generateInvoicePDF } from './generateInvoicePDF'
import { generatePaymentReceiptPDF } from './generatePaymentReceiptPDF'
import { generateStatementPDF } from './generateStatementPDF'

// The legacy values below appear only as things that must NOT be printed.
const LEGACY = /gmail|09055541433|Dutse Alhaji/

function expectOfficial() {
  const all = pdf.texts.join(' ')
  expect(all).toContain('info@abujaprecast.com')
  expect(all).toContain('+234 905 554 4433')
  expect(all).toContain('No 1 Bmoko Village Road')
  expect(all).toContain('RC: 1838184')
  expect(all).not.toMatch(LEGACY)
}

afterEach(() => { vi.unstubAllGlobals(); pdf.texts.length = 0 })

it('invoice PDF prints the official contact details', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('No logo in test')))
  await generateInvoicePDF({ invoice_number: 'TEST-001', status: 'issued', issued_at: '2026-12-21T08:00:00Z', items: [] }, { name: 'Test customer' })
  expectOfficial()
})

it('payment receipt PDF prints the official contact details', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('No logo in test')))
  await generatePaymentReceiptPDF({ payment: { id: 'abc123', amount_paid: 50000, payment_date: '2026-12-21' }, customer: { name: 'Test customer' }, invoiceNumber: 'TEST-001', invoiceTotal: 100000, totalPaidSoFar: 50000 })
  expectOfficial()
})

it('customer statement PDF prints the official contact details', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('No logo in test')))
  await generateStatementPDF({ name: 'Test customer' }, [], [], '2026-12-01', '2026-12-21')
  expectOfficial()
})
