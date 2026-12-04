import { useEffect } from 'react'
import { lagosToday } from '../../utils/lateEntry'
import { fmtDate, Pill, theme, ui } from './siteUi'

export const ownAccountMessage = 'Say why this is paid into your own account (at least 10 characters) — for example, the labourer or vendor has no bank account.'
const words = value => String(value || '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim().split(/\s+/).filter(Boolean)
export function looksLikeOwnAccount(requester, ...names) {
  const parts = words(requester)
  return parts.length >= 2 && names.some(name => {
    const tokens = words(name)
    return tokens.includes(parts[0]) && tokens.includes(parts[parts.length - 1])
  })
}
export function OwnAccountFields({ form, onChange, requester, payeeName, accountName }) {
  const matches = looksLikeOwnAccount(requester, payeeName, accountName)
  useEffect(() => { if (matches) onChange({ paid_to_requester: true }) }, [requester, payeeName, accountName])
  return <div style={{ marginTop: 12, minWidth: 0 }}>
    <label style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 44 }}>
      <input type="checkbox" checked={!!form.paid_to_requester} onChange={e => onChange({ paid_to_requester: e.target.checked })} />
      Paid into my own account (no vendor or labourer account)
    </label>
    {matches && <div style={ui.hint}>This looks like your own account.</div>}
    {form.paid_to_requester && <div style={ui.field}>
      <label style={ui.label} htmlFor="own-account-reason">Why your own account?</label>
      <textarea id="own-account-reason" style={ui.textarea} required minLength={10} value={form.own_account_reason || ''} onChange={e => onChange({ own_account_reason: e.target.value })} />
      <div style={ui.hint}>At least 10 characters. Upload the receipts within 4 days of payment.</div>
      {(form.own_account_reason || '').trim().length < 10 && <div style={{ ...ui.hint, color: theme.red }}>{ownAccountMessage}</div>}
    </div>}
  </div>
}
export function OwnAccountNotice({ request, today = lagosToday() }) {
  if (!request.paid_to_requester) return null
  const due = request.status === 'disbursed' && request.evidence_due_on
  const overdue = due && due < today
  return <div style={{ minWidth: 0, overflowWrap: 'anywhere', whiteSpace: 'normal', marginTop: 6 }}>
    <Pill label="Own account" color={theme.accent} />
    <div style={ui.hint}>{request.own_account_reason}</div>
    {due && <div style={{ ...ui.hint, color: overdue ? theme.red : theme.accent }}>{overdue ? 'Receipts overdue since ' : 'Receipts due '}{fmtDate(due)}</div>}
  </div>
}
