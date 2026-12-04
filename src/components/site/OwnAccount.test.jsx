import { cleanup, render, screen } from '@testing-library/react'
import { afterEach, expect, it, vi } from 'vitest'
import { looksLikeOwnAccount, OwnAccountNotice } from './OwnAccount'
vi.mock('../../services/storage', () => ({ getSignedDocUrl: vi.fn() }))
afterEach(cleanup)
it('matches both requester name words in payee or account name, ignoring case and spaces', () => {
  expect(looksLikeOwnAccount(' Test   Worker ', 'TEST WORKER')).toBe(true)
  expect(looksLikeOwnAccount('Test Middle Worker', 'Fuel seller', 'MR worker Test')).toBe(true)
  expect(looksLikeOwnAccount('Test Worker', 'Testing Worker')).toBe(false)
  expect(looksLikeOwnAccount('Test Worker', 'Test Vendor')).toBe(false)
  expect(looksLikeOwnAccount('', 'Test Worker')).toBe(false)
  expect(looksLikeOwnAccount('Test', 'Test')).toBe(false)
})
it('shows an amber own-account pill and due date, switching to red only after the due date', () => {
  const request = { paid_to_requester: true, own_account_reason: 'The labourer has no account', status: 'disbursed', evidence_due_on: '2026-12-04' }
  const { rerender } = render(<OwnAccountNotice request={request} today="2026-12-04" />)
  expect(screen.getByText('Own account')).toHaveStyle({ color: '#f5a623' })
  expect(screen.getByText(/Receipts due/)).toHaveStyle({ color: '#f5a623' })
  rerender(<OwnAccountNotice request={request} today="2026-12-05" />)
  expect(screen.getByText(/Receipts overdue since/)).toHaveStyle({ color: '#f06b6b' })
  rerender(<OwnAccountNotice request={{ ...request, status: 'closed' }} today="2026-12-05" />)
  expect(screen.queryByText(/Receipts overdue since/)).toBeNull()
})
