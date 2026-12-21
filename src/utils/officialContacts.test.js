import { it, expect, vi, afterEach } from 'vitest'
const pdf = vi.hoisted(() => ({ texts: [] }))
vi.mock('jspdf', () => ({ default: class {
  constructor() { this.internal = { pageSize: { getWidth: () => 210, getHeight: () => 297 }, getNumberOfPages: () => 1 }; this.lastAutoTable = { finalY: 100 } }
  setFontSize() {} setFont() {} setTextColor() {} setDrawColor() {} setFillColor() {} setLineWidth() {} line() {} rect() {} roundedRect() {} circle() {} addImage() {} addPage() {} setPage() {} setLineDashPattern() {}
  getTextWidth(v) { return String(v).length } getStringUnitWidth(v) { return String(v).length / 10 } getFontSize() { return 10 }
  text(value) { pdf.texts.push(Array.isArray(value) ? value.join(' ') : String(value)) }
  splitTextToSize(value) { return [value] }
  save() {} output() { return '' }
} }))
vi.mock('jspdf-autotable', () => ({ default: vi.fn() }))
import { generateInvoicePDF } from './generateInvoicePDF'

afterEach(() => { vi.unstubAllGlobals(); pdf.texts.length = 0 })

it('invoice PDF prints the official contact details, not the old Gmail or number', async () => {
  vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new Error('No logo in test')))
  await generateInvoicePDF({ invoice_number: 'TEST-001', status: 'issued', issued_at: '2026-12-21T08:00:00Z', items: [] }, { name: 'Test customer' })
  const all = pdf.texts.join(' ')
  expect(all).toContain('info@abujaprecast.com')
  expect(all).toContain('+234 905 554 4433')
  expect(all).toContain('No 1 Bmoko Village Road')
  expect(all).not.toMatch(/gmail|09055541433|Dutse Alhaji/)
})
