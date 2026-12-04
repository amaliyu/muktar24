import { todayLagos, shiftDate } from '../utils/lagosDate'
import React, { useEffect, useRef, useState } from 'react'
import { Banknote } from 'lucide-react'
import { hasRole } from '../lib/roles'
import { supabase } from '../lib/supabase'
import { siteAttendance } from '../services/siteAttendance'
import { dailyWagesService } from '../services/labour'

const money = value => Number(value).toLocaleString('en-NG', { style: 'currency', currency: 'NGN', minimumFractionDigits: 0, maximumFractionDigits: 2 })
const control = { minHeight: 44, maxWidth: '100%', borderRadius: 7, padding: '8px 12px', border: '1px solid #474e69', background: '#21263a', color: '#e8eaf0', boxSizing: 'border-box' }
const panel = { padding: 16, marginBottom: 16, border: '1px solid #596078', borderRadius: 10, overflowWrap: 'anywhere' }

function useWages(profile, revision) {
  const allowed = hasRole(profile, 'md', 'accountant', 'ico')
  const [result, setResult] = useState({ rows: [], error: '' })
  useEffect(() => {
    if (!allowed) return
    let active = true
    dailyWagesService.due().then(rows => {
      if (active) setResult({ rows, error: '' })
    }).catch(error => {
      if (active) setResult({ rows: [], error: error.message })
    })
    return () => { active = false }
  }, [allowed, profile?.id, revision])
  return allowed ? result : { rows: [], error: '' }
}

export function WageDashboard({ userProfile, onOpen }) {
  const { rows } = useWages(userProfile)
  if (!hasRole(userProfile, 'md', 'accountant') || !rows.length) return null
  return <button type="button" style={{ ...panel, ...control }} onClick={onOpen}>
    <Banknote size={16} aria-hidden="true" /> Wages to pay: {rows.length} {rows.length === 1 ? 'day' : 'days'}, {money(rows.reduce((sum, row) => sum + Number(row.total), 0))}
  </button>
}

function PaymentForm({ row, onClose, onPaid }) {
  const key = 'daily-wages-paid-to:' + row.site_id
  const [form, setForm] = useState(() => {
    let paidTo = ''
    try { paidTo = localStorage.getItem(key) || '' } catch { /* Storage is optional. */ }
    return { amount: row.total, paidTo, reference: '', account: '', note: '' }
  })
  const bind = field => ({ value: form[field], onChange: e => setForm({ ...form, [field]: e.target.value }), style: { ...control, display: 'block', width: '100%' } })
  const [accounts, setAccounts] = useState([])
  const [error, setError] = useState('')
  const [accountError, setAccountError] = useState('')
  const [saving, setSaving] = useState(false)
  useEffect(() => {
    let active = true
    supabase.from('bank_accounts').select('id, account_name, bank_name').then(({ data, error }) => {
      if (!active) return
      if (error) setAccountError(error.message)
      else setAccounts(data || [])
    })
    return () => { active = false }
  }, [])

  async function save(event) {
    event.preventDefault()
    if (!form.paidTo.trim() || !form.reference.trim() || Number(form.amount) !== Number(row.total)) {
      setError('Enter the full roster total, who received it, and the transfer reference.')
      return
    }
    setSaving(true)
    setError('')
    try {
      await dailyWagesService.pay(row.roster_id, form)
      try { localStorage.setItem(key, form.paidTo.trim()) } catch { /* Storage is optional. */ }
      onPaid()
    } catch (err) { setError(err.message) }
    finally { setSaving(false) }
  }

  return <dialog open aria-label="Record payment" style={{ ...panel, position: 'relative', width: '100%', boxSizing: 'border-box', background: '#1a1d27', color: '#e8eaf0' }}>
    <form onSubmit={save} style={{ display: 'grid', gap: 8 }}>
      <strong>Record payment</strong>
      {error && <div role="alert">{error}</div>}
      <label>Amount (₦) <input {...bind('amount')} type="number" step="0.01" required /></label>
      <label>Paid to <input {...bind('paidTo')} required /></label>
      <label>Transfer reference <input {...bind('reference')} required /></label>
      <label>From account <select {...bind('account')}>
        <option value="">None</option>
        {accounts.map(a => <option key={a.id} value={a.id}>{a.account_name || a.bank_name}</option>)}
      </select></label>
      {accountError && <div role="alert">{accountError}</div>}
      <label>Note <textarea {...bind('note')} /></label>
      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <button style={control} type="submit" disabled={saving}>Save payment</button>
        <button style={control} type="button" onClick={onClose} disabled={saving}>Cancel</button>
      </div>
    </form>
  </dialog>
}

export function OutsidePaymentForm({ rows, onClose, onPaid }) {
  const total = rows.reduce((sum, row) => sum + Number(row.total), 0)
  const earliest = rows.map(row => row.roster_date).sort()[0]
  const key = 'daily-wages-paid-to:' + rows[0].site_id
  const [form, setForm] = useState(() => {
    let paidTo = ''
    try { paidTo = localStorage.getItem(key) || '' } catch { /* Storage is optional. */ }
    return { amount: total, paidOn: '', paidTo, reference: '', reason: '', paymentRequestId: '' }
  })
  const [options, setOptions] = useState([]), [error, setError] = useState(''), [saving, setSaving] = useState(false)
  useEffect(() => {
    let active = true
    dailyWagesService.requestOptions(rows[0].site_id).then(data => { if (active) setOptions(data) })
      .catch(err => { if (active) setError(err.message) })
    return () => { active = false }
  }, [rows[0].site_id])
  const bind = field => ({ value: form[field], onChange: e => setForm(f => ({ ...f, [field]: e.target.value })), 'data-ico-allow': true, style: { ...control, display: 'block', width: '100%' } })
  const missing = [
    (!String(form.amount).trim() || !Number.isFinite(Number(form.amount)) || Number(form.amount) !== total) && 'the selected total',
    (!form.paidOn || form.paidOn < earliest || form.paidOn > todayLagos()) && 'the date paid (from the first day chosen up to today)',
    !form.paidTo.trim() && 'who received it',
    form.reason.trim().length < 10 && 'why it was paid outside the app (at least 10 characters)',
  ].filter(Boolean)
  const invalid = missing.length > 0
  async function save(event) {
    event.preventDefault()
    if (invalid) return
    setSaving(true); setError('')
    try {
      const count = await dailyWagesService.recordOutside(rows.map(row => row.roster_id), { ...form, amount: Number(form.amount), paidTo: form.paidTo.trim(), reason: form.reason.trim(), reference: form.reference.trim() || null, paymentRequestId: form.paymentRequestId || null })
      try { localStorage.setItem(key, form.paidTo.trim()) } catch { /* Storage is optional. */ }
      onPaid(count)
    } catch (err) { setError(err.message) }
    finally { setSaving(false) }
  }
  return <dialog open aria-label="Record payment outside the app" style={{ ...panel, position: 'relative', width: '100%', minWidth: 0, boxSizing: 'border-box', background: '#1a1d27', color: '#e8eaf0' }}>
    <form onSubmit={save} style={{ display: 'grid', gap: 8, minWidth: 0 }}>
      <strong>Record payment outside the app</strong>
      {error && <div role="alert">{error}</div>}
      <label>Amount (₦)<input {...bind('amount')} type="number" step="0.01" required /></label>
      {Number(form.amount) !== total && <div>Enter the selected total: {money(total)}.</div>}
      <label>Date paid<input {...bind('paidOn')} type="date" min={earliest} max={todayLagos()} required /></label>
      <label>Paid to<input {...bind('paidTo')} required /></label>
      <label>Reference<input {...bind('reference')} placeholder="Cash, or the transfer reference" /></label>
      <label>Why outside the app<textarea {...bind('reason')} required minLength={10} /></label>
      <div>e.g. Paid in cash at site before wages were paid in the app</div>
      <label>Paid through a payment request<select {...bind('paymentRequestId')} onChange={e => {
        const request = options.find(option => option.id === e.target.value)
        setForm(f => ({ ...f, paymentRequestId: e.target.value, paidOn: f.paidOn || request?.date || '', paidTo: f.paidTo || request?.payee || '' }))
      }}>
        <option value="">No</option>
        {options.map(option => <option key={option.id} value={option.id}>{option.reference} · {new Date(option.date + 'T12:00:00Z').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'Africa/Lagos' })} · {money(option.remaining)} left · {(option.purpose || '').slice(0, 40)}</option>)}
      </select></label>
      <div>Its cost is already in the accounts; the roster's own cost is removed so wages count once.</div>
      {invalid && <div>To save, enter {missing.join('; ')}.</div>}
      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <button data-ico-allow style={control} type="submit" disabled={saving || invalid}>Save outside payment</button>
        <button data-ico-allow style={control} type="button" onClick={onClose} disabled={saving}>Cancel</button>
      </div>
    </form>
  </dialog>
}

function RosterCoverage({ site, date, workers, revision, md, rosterId }) {
  const [missing, setMissing] = useState(null)
  const [open, setOpen] = useState(false), [reason, setReason] = useState(''), [busy, setBusy] = useState(false), [message, setMessage] = useState(''), [localRevision, setLocalRevision] = useState(0)
  const [error, setError] = useState('')
  useEffect(() => {
    let active = true
    siteAttendance.register(site, date).then(data => {
      if (active && data?.on_roster_not_checked_in) {
        setMissing(data.on_roster_not_checked_in.length)
        setError('')
      }
    }).catch(error => { if (active) setError(error.message) })
    return () => { active = false }
  }, [site, date, revision, localRevision])
  async function record(event) {
    event.preventDefault(); setBusy(true); setError('')
    try {
      const count = await dailyWagesService.recordMissedCheckIns(rosterId, reason)
      setMessage(count + ' check-ins recorded (entered by MD)'); setOpen(false); setLocalRevision(n => n + 1)
    } catch (error) { setError(error.message) }
    finally { setBusy(false) }
  }
  return <>
    {error && <p role="alert">{error}</p>}
    {missing != null && <p>Register: {Math.max(0, workers - missing)} of {workers} checked in</p>}
    {message && <p role="status">{message}</p>}
    {md && missing > 0 && date < todayLagos() && date >= shiftDate(todayLagos(), -7) && <>
      {!open ? <button style={control} onClick={() => setOpen(true)}>Record missed check-ins</button> : <form onSubmit={record}>
        <label>Reason<textarea style={{ ...control, width: '100%' }} minLength={10} required value={reason} onChange={e => setReason(e.target.value)} /></label>
        <p>e.g. Face check paused that day</p>
        <button style={control} disabled={busy || reason.trim().length < 10}>Record</button>{' '}
        <button type="button" style={control} disabled={busy} onClick={() => setOpen(false)}>Cancel</button>
      </form>}
    </>}
  </>
}

export function WagesToPay({ userProfile, onRoster, revision, onPaid }) {
  const { rows, error } = useWages(userProfile, revision)
  const [selected, setSelected] = useState(null)
  const [outsideIds, setOutsideIds] = useState([]), [outsideOpen, setOutsideOpen] = useState(false), [message, setMessage] = useState('')
  const outsideRows = rows.filter(row => outsideIds.includes(row.roster_id))
  const selectedSite = outsideRows[0]?.site_id
  const formRef = useRef(null)
  useEffect(() => { setOutsideIds([]); setOutsideOpen(false) }, [revision, userProfile?.id])
  useEffect(() => { if (outsideOpen) formRef.current?.scrollIntoView?.({ block: 'start' }) }, [outsideOpen])
  if (!rows.length && !error && !message) return null
  return <section aria-label="Wages to pay" style={panel}>
    <h2>Wages to pay</h2>
    {message && <p role="status">{message}</p>}
    {outsideOpen && outsideRows.length > 0 && <div ref={formRef}>
      <OutsidePaymentForm rows={outsideRows} onClose={() => setOutsideOpen(false)} onPaid={count => {
        setMessage(`Recorded ${count} ${count === 1 ? 'day' : 'days'} as paid outside the app`)
        setOutsideIds([]); setOutsideOpen(false); onPaid?.()
      }} />
    </div>}
    {error && <div role="alert">{error}</div>}
    {rows.map(row => {
      const waiting = !hasRole(userProfile, 'md') && row.md_status !== 'approved'
      const blocked = row.days_waiting === 0 ? 'Today — pay it in the app' : waiting ? 'Waiting for MD approval' : selectedSite && row.site_id !== selectedSite ? 'One site at a time' : ''
      return <div key={row.roster_id} style={panel}>
        <button style={control} onClick={() => onRoster(row.roster_id)}>{row.site_name} · {row.roster_date} · View roster</button>
        <p>{row.workers} workers · {money(row.total)} · MD approval: {row.md_status || 'pending'}</p>
        <RosterCoverage md={hasRole(userProfile, 'md')} rosterId={row.roster_id} site={row.site_id} date={row.roster_date} workers={row.workers} revision={revision} />
        <p style={{ color: row.days_waiting > 1 ? '#f06b6b' : undefined }}>{row.days_waiting} days waiting</p>
        <label style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 44 }}><input data-ico-allow type="checkbox" style={{ width: 22, height: 22, flexShrink: 0 }} checked={outsideIds.includes(row.roster_id)} disabled={!!blocked} onChange={e => setOutsideIds(ids => e.target.checked ? [...ids, row.roster_id] : ids.filter(id => id !== row.roster_id))} />Paid outside the app</label>
        {blocked && <p>{blocked}</p>}
        {hasRole(userProfile, 'md', 'accountant') && <button style={control} disabled={waiting} onClick={() => setSelected(row.roster_id)}>{waiting ? 'Waiting for MD approval' : 'Record payment'}</button>}
        {selected === row.roster_id && !waiting && <PaymentForm row={row} onClose={() => setSelected(null)} onPaid={() => {
          setSelected(null)
          onPaid()
        }} />}
      </div>
    })}
    {/* Stays on screen while scrolling the list, so days can be ticked far down and recorded from there. */}
    {outsideRows.length > 0 && !outsideOpen && <div style={{ ...panel, position: 'sticky', bottom: 0, zIndex: 5, marginBottom: 0, background: '#1a1d27', boxShadow: '0 -4px 12px rgba(0,0,0,0.4)' }}>
      <p style={{ marginTop: 0 }}>Paid outside the app: {outsideRows.length} {outsideRows.length === 1 ? 'day' : 'days'}, {money(outsideRows.reduce((sum, row) => sum + Number(row.total), 0))}</p>
      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <button data-ico-allow style={control} onClick={() => setOutsideOpen(true)}>Record</button>
        <button data-ico-allow style={control} onClick={() => { setOutsideIds([]); setOutsideOpen(false) }}>Clear</button>
      </div>
    </div>}
  </section>
}
