import { useState } from 'react'
import { hasRole } from '../../lib/roles'
import { stockCounts } from '../../services/stockCounts'
import { lagosToday } from '../../utils/lateEntry'
import { shiftScorecardDate } from '../../utils/siteScorecard'
import { useAssignedSite, withAssignedSite } from '../AssignedSite'
import { FixedSite, useSites } from '../SitePicker'
import { LateReasonField, useLateReason } from '../LateReasonField'
import { ConfirmDialog, ErrorBox, fmtDate, fmtDateTime, fmtDec, fmtNaira, Pill, StackTable, theme, ui, withPhase7Touch } from './siteUi'
import { useSiteRead } from './useSiteRead'

const panel = { ...ui.panel, minWidth: 0, overflowWrap: 'anywhere' }
const row = { display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 8 }
const readControl = { 'data-board-allow': true, 'data-ico-allow': true }
const statusLabel = { submitted: 'Waiting for MD', approved: 'Approved', rejected: 'Rejected' }
const openingText = 'these differences are unrecorded past deliveries or usage, not losses.'
const blockApprovalText = 'On approval, blocks counted short are recorded as lost in the yard against the oldest batches. Extra blocks are not added — the site manager and ICO are told to record the missing production.'
const differenceColor = value => Number(value) > 0 ? theme.green : Number(value) < 0 ? theme.red : theme.textMuted
const blocksQuantity = (value, signed = false) => value == null ? '—' : (signed && Number(value) > 0 ? '+' : '') + fmtDec(value, 0)
const unitLabel = unit => unit === 'kg' ? 'tonnes' : unit
const multiplier = unit => unit === 'kg' ? 1000 : 1

function quantity(value, unit, signed = false) {
  if (value == null) return '—'
  const amount = Number(value) / multiplier(unit)
  const prefix = signed && amount > 0 ? '+' : ''
  const formatted = unit === 'kg' ? amount.toLocaleString('en-NG', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) : fmtDec(amount)
  return prefix + formatted + (unit ? ' ' + unitLabel(unit) : '')
}

function Status({ count }) {
  return <span style={row}>
    <Pill status={count.status} label={statusLabel[count.status]} color={count.status === 'submitted' ? theme.accent : undefined} />
    {count.is_opening && <Pill label="Opening" color={theme.blue} />}
  </span>
}

export function CountForm({ sheet, onSaved, onCancel }) {
  const [date, setDate] = useState(lagosToday)
  const [opening, setOpening] = useState(!sheet.has_approved_count)
  const [notes, setNotes] = useState('')
  const [entries, setEntries] = useState({})
  const [blockEntries, setBlockEntries] = useState({})
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const late = useLateReason(date)
  const today = lagosToday()
  const items = sheet.items || []
  const blockTypes = sheet.block_types || []
  const valid = (items.length > 0 || blockTypes.length > 0) && items.every(({ item_id, unit }) => {
    const value = entries[item_id]?.qty
    return value != null && value.trim() !== '' && Number.isFinite(Number(value) * multiplier(unit)) && Number(value) >= 0
  }) && blockTypes.every(type => {
    const value = blockEntries[type]?.qty
    return value != null && value.trim() !== '' && Number.isInteger(Number(value)) && Number(value) >= 0
  })
  const blocked = busy || !valid || !date || date > today || late.invalid
  const set = (id, field, value) => setEntries(previous => ({
    ...previous, [id]: { ...previous[id], [field]: value },
  }))
  const submit = async event => {
    event.preventDefault()
    if (blocked) return
    setBusy(true)
    setError(null)
    try {
      const lines = items.map(item => ({
        item_id: item.item_id,
        counted_qty: Number(entries[item.item_id].qty) * multiplier(item.unit),
        note: entries[item.item_id].note?.trim() || null,
      }))
      const blockLines = blockTypes.map(type => ({
        block_type: type, counted_qty: Number(blockEntries[type].qty), note: blockEntries[type].note?.trim() || null,
      }))
      const id = await stockCounts.submit(sheet.site_id, date, lines, notes.trim(), opening, late.payload.late_reason, blockLines)
      onSaved(id)
    } catch (error) {
      if (!late.handleError(error)) setError(error)
    } finally { setBusy(false) }
  }

  return <form style={panel} aria-label="Blind stock count" onSubmit={submit}>
    <h2 style={ui.section}>Count stock at {sheet.site_name}</h2>
    <p>{blockTypes.length ? 'Enter the quantity you physically counted for every item and block type. Enter zero when none is left.' : 'Enter the quantity you physically counted for every item. Enter zero when none is left.'}</p>
    <ErrorBox error={error} />
    <label style={ui.label}>Count date
      <input style={ui.input} type="date" required max={today} value={date} disabled={busy}
        onChange={event => { setDate(event.target.value); late.reset(); setError(null) }} />
    </label>
    <label style={{ ...row, minHeight: 44 }}>
      <input type="checkbox" checked={opening} disabled={busy} onChange={event => setOpening(event.target.checked)} /> Opening count
    </label>
    <p style={ui.hint}>Use for the first count at a site — differences are unrecorded past deliveries or usage, not losses.</p>
    {items.map(item => <fieldset key={item.item_id} disabled={busy}
      style={{ border: '1px solid ' + theme.border, borderRadius: 8, margin: '12px 0', padding: 12, minInlineSize: 0 }}>
      <legend style={{ maxWidth: '100%', overflowWrap: 'anywhere' }}>{item.name}</legend>
      {item.owner === 'client' && <Pill label="Client-owned" color={theme.blue} />}
      <label style={ui.label}>Counted {item.name} ({unitLabel(item.unit)})
        <input style={ui.input} type="number" step="any" min="0" inputMode="decimal" required value={entries[item.item_id]?.qty ?? ''}
          onChange={event => set(item.item_id, 'qty', event.target.value)} />
      </label>
      <label style={ui.label}>Note for {item.name} (optional)
        <input style={ui.input} value={entries[item.item_id]?.note ?? ''} onChange={event => set(item.item_id, 'note', event.target.value)} />
      </label>
    </fieldset>)}
    {blockTypes.length > 0 && <section aria-label="Blocks in the yard">
      <h3 style={ui.section}>Blocks in the yard</h3>
      <p style={ui.hint}>Count every good block in the yard that has not been handed over, including blocks still curing. Leave out broken blocks. Count after the day's blocks are stacked and the last load has left. If you count before work starts, set the count date to the day before.</p>
      {blockTypes.map(type => {
        const entry = blockEntries[type] || {}
        const setBlock = (field, value) => setBlockEntries(previous => ({ ...previous, [type]: { ...previous[type], [field]: value } }))
        const decimal = entry.qty?.trim() && Number.isFinite(Number(entry.qty)) && !Number.isInteger(Number(entry.qty))
        return <fieldset key={type} disabled={busy} style={{ border: '1px solid ' + theme.border, borderRadius: 8, margin: '12px 0', padding: 12, minInlineSize: 0 }}>
          <legend style={{ maxWidth: '100%', overflowWrap: 'anywhere' }}>{type}</legend>
          <label style={ui.label}>Counted {type} (blocks)
            <input style={ui.input} type="number" step="1" min="0" inputMode="numeric" required value={entry.qty ?? ''} onChange={event => setBlock('qty', event.target.value)} />
          </label>
          {decimal && <div style={{ ...ui.hint, color: theme.red }}>Whole blocks only</div>}
          <label style={ui.label}>Note for {type} (optional)
            <input style={ui.input} value={entry.note ?? ''} onChange={event => setBlock('note', event.target.value)} />
          </label>
        </fieldset>
      })}
    </section>}
    <label style={ui.label}>Overall notes (optional)
      <textarea style={ui.textarea} value={notes} disabled={busy} onChange={event => setNotes(event.target.value)} />
    </label>
    <LateReasonField entry={late} />
    <div style={row}>
      <button type="submit" style={ui.btn('primary')} disabled={blocked}>{busy ? 'Sending…' : 'Submit count'}</button>
      <button type="button" style={ui.btn()} disabled={busy} onClick={onCancel}>Cancel</button>
    </div>
  </form>
}

export function CountDetail({ count, canReview, canSeeCurrent, onReviewed }) {
  const [action, setAction] = useState(null)
  const [note, setNote] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const showCurrent = canSeeCurrent && count.status === 'submitted'
  const current = useSiteRead(() => showCurrent ? stockCounts.currentFigures(count.id) : null, [showCurrent, count])
  const figures = showCurrent && current.data?.count_id === count.id ? current.data : null
  const blockLines = count.block_lines || []
  const select = value => { setAction(value); setNote(''); setError(null) }
  const review = async () => {
    if (busy || !action || (action === 'reject' && !note.trim())) return
    setBusy(true)
    try {
      await stockCounts.review(count.id, action, note.trim())
      select(null)
      onReviewed()
    } catch (error) { setError(error) }
    finally { setBusy(false) }
  }
  return <section style={panel} aria-label="Stock count detail">
    <h2 style={ui.section}>Stock count · {fmtDate(count.count_date)}</h2>
    {figures?.changed_since_submit && <p style={{ ...panel, color: theme.accent }}>Records have changed since this count was submitted. The figures marked Now are what approval will use.</p>}
    {showCurrent && current.error && <p style={ui.hint}>Could not load the figures now — the figures shown are from when the count was submitted.</p>}
    <Status count={count} />
    <p>Counted by {count.counted_by_name || '—'}</p>
    {count.notes && <p style={{ whiteSpace: 'pre-wrap' }}>{count.notes}</p>}
    {(count.reviewed_by_name || count.reviewed_at) && <p>Reviewed by {count.reviewed_by_name || '—'}
      {count.reviewed_at && ' · ' + fmtDateTime(count.reviewed_at)}</p>}
    {count.review_note && <p style={{ whiteSpace: 'pre-wrap' }}>{count.review_note}</p>}
    {count.is_opening && <p style={{ ...panel, color: theme.blue }}>Opening count — {openingText}</p>}
    <StackTable headers={['Item', 'Counted', 'App figure', 'Difference', '%', 'Value', 'Note']}>
      {(count.lines || []).map(line => {
        const unit = line.item?.unit
        const color = differenceColor(line.variance_qty)
        const now = figures?.items?.find(item => item.line_id === line.id)
        const changed = now && Number(now.system_now) !== Number(line.system_qty)
        return <tr key={line.id || line.item_id}>
          <td style={ui.td}>{line.item?.name || 'Item'}</td>
          <td style={ui.td}>{quantity(line.counted_qty, unit)}</td>
          <td style={ui.td}>{quantity(line.system_qty, unit)}{changed && <div style={ui.hint}>Now {quantity(now.system_now, unit)}</div>}</td>
          <td style={{ ...ui.td, color }}>
            {quantity(line.variance_qty, unit, true)}
            {changed && <div style={{ ...ui.hint, color: differenceColor(now.variance_now) }}>Now {quantity(now.variance_now, unit, true)}</div>}
            {line.over_tolerance && <div><Pill label="Outside tolerance" color={theme.red} /></div>}
          </td>
          <td style={ui.td}>{line.variance_pct == null ? '—' : fmtDec(line.variance_pct) + '%'}</td>
          <td style={ui.td}>{line.item?.owner === 'client' ? '—' : fmtNaira(line.variance_value)}
            {changed && line.item?.owner !== 'client' && line.variance_value != null && now.value_now != null && <div style={ui.hint}>Now {fmtNaira(now.value_now)}</div>}
          </td>
          <td style={ui.td}>{line.note || '—'}</td>
        </tr>
      })}
    </StackTable>
    {blockLines.length > 0 && <section aria-label="Blocks in the yard">
      <h3 style={ui.section}>Blocks in the yard</h3>
      <StackTable headers={['Block type', 'Counted', 'App figure', 'Difference', 'Posted as lost', 'Note']}>
        {blockLines.map(line => {
          const now = figures?.blocks?.find(block => block.line_id === line.id)
          const changed = now && Number(now.system_now) !== Number(line.system_qty)
          return <tr key={line.id || line.block_type}>
            <td style={ui.td}>{line.block_type}</td>
            <td style={ui.td}>{blocksQuantity(line.counted_qty)}</td>
            <td style={ui.td}>{blocksQuantity(line.system_qty)}
              {changed && <div style={ui.hint}>Now {blocksQuantity(now.system_now)}</div>}
            </td>
            <td style={{ ...ui.td, color: differenceColor(line.variance_qty) }}>{blocksQuantity(line.variance_qty, true)}
              {changed && <div style={{ ...ui.hint, color: differenceColor(now.variance_now) }}>Now {blocksQuantity(now.variance_now, true)}</div>}
              {line.over_tolerance && <div><Pill label="Outside tolerance" color={theme.red} /></div>}
            </td>
            <td style={{ ...ui.td, color: line.lost_posted > 0 ? theme.red : theme.textMuted }}>{line.lost_posted > 0 ? blocksQuantity(line.lost_posted) : '—'}</td>
            <td style={ui.td}>{line.note || '—'}</td>
          </tr>
        })}
      </StackTable>
      {count.status === 'submitted' && <p style={ui.hint}>{blockApprovalText}</p>}
    </section>}
    {canReview && count.status === 'submitted' && <div style={{ ...row, marginTop: 12 }}>
      <button type="button" style={ui.btn('primary')} onClick={() => select('approve')}>Approve</button>
      <button type="button" style={ui.btn('danger')} onClick={() => select('reject')}>Reject</button>
    </div>}
    {action && <ConfirmDialog title={action === 'approve' ? 'Approve stock count?' : 'Reject stock count?'}
      body={action === 'approve' ? 'Approval updates stock to the count and locks stock movements on and before the counted day.' + (blockLines.some(line => Number(line.variance_qty) !== 0) ? ' ' + blockApprovalText : '') : undefined}
      confirmLabel={action === 'approve' ? 'Approve count' : 'Reject count'} danger={action === 'reject'}
      busy={busy} confirmDisabled={action === 'reject' && !note.trim()} onConfirm={review} onCancel={() => select(null)}>
      <label style={ui.label}>{action === 'reject' ? 'Reason (required)' : 'Note (optional)'}
        <textarea style={ui.textarea} value={note} disabled={busy} onChange={event => setNote(event.target.value)} />
      </label>
      <ErrorBox error={error} />
    </ConfirmDialog>}
  </section>
}

function totalValue(lines) {
  const valued = (lines || []).filter(line => line.item?.owner !== 'client' && line.variance_value != null)
  return valued.length ? fmtNaira(valued.reduce((total, line) => total + Number(line.variance_value), 0)) : '—'
}

export function StockCountPage({ userProfile, assignedSiteId, initial }) {
  const canReview = hasRole(userProfile, 'md')
  const canSeeCurrent = hasRole(userProfile, 'md', 'ico')
  const canCount = hasRole(userProfile, 'md', 'ico')
  const { sites, error: siteError } = useSites()
  const [selected, setSelected] = useState('')
  const [countId, setCountId] = useState(initial?.id || null)
  const [counting, setCounting] = useState(false)
  const [revision, setRevision] = useState(0)
  const [sent, setSent] = useState(false)
  const eligible = useSiteRead(() => canCount ? stockCounts.sitesWithItems() : null, [canCount])
  const eligibleIds = new Set((eligible.data || []).map(site => site.id))
  const detail = useSiteRead(async () => countId ? { id: countId, count: await stockCounts.get(countId) } : null, [countId, revision])
  const displayed = detail.data?.id === countId ? detail.data.count : null
  const siteId = assignedSiteId || selected || displayed?.site_id ||
    (canCount ? eligible.data?.[0]?.id : sites[0]?.id) || ''
  const list = useSiteRead(async () => siteId && !counting
    ? { siteId, rows: await stockCounts.list(siteId) } : null, [siteId, revision, counting])
  const sheetRead = useSiteRead(() => counting && siteId && canCount ? stockCounts.sheet(siteId) : null, [counting, siteId, canCount])
  const sheet = sheetRead.data?.site_id === siteId ? sheetRead.data : null
  const choices = canCount ? [
    ...(eligible.data || []),
    ...sites.filter(site => site.id === siteId && !eligibleIds.has(site.id)),
  ] : sites
  const refresh = () => setRevision(previous => previous + 1)

  return <div style={{ minWidth: 0 }}>
    <h1 style={ui.title}>Stock Count</h1>
    <ErrorBox error={siteError || eligible.error} />
    <div style={panel}>
      <label style={ui.label} htmlFor="stock-count-site">Site</label>
      {assignedSiteId ? <FixedSite id="stock-count-site" siteId={assignedSiteId} sites={choices} style={ui.input} />
        : <select {...readControl} id="stock-count-site" style={ui.input} value={siteId} disabled={counting} onChange={event => {
          setSelected(event.target.value); setCountId(null); setSent(false); setCounting(false)
        }}>
          {!siteId && <option value="">Choose site</option>}
          {choices.map(site => <option key={site.id} value={site.id}>{site.name}</option>)}
        </select>}
      {!counting && canCount && eligibleIds.has(siteId) && <button type="button" style={{ ...ui.btn('primary'), marginTop: 10 }}
        onClick={() => { setCounting(true); setSent(false); setCountId(null) }}>Start count</button>}
      {!counting && canCount && siteId && eligible.data && !eligibleIds.has(siteId) && <p style={ui.hint}>There are no items to count at this site.</p>}
    </div>
    {counting ? <>
      <ErrorBox error={sheetRead.error} />
      {sheetRead.loading && <p role="status">Loading count sheet…</p>}
      {sheet && (sheet.items?.length || sheet.block_types?.length) ? <CountForm key={siteId} sheet={sheet} onSaved={id => {
        setSelected(siteId); setCountId(id); setCounting(false); setSent(true); refresh()
      }} onCancel={() => setCounting(false)} /> :
        <button type="button" style={ui.btn()} onClick={() => setCounting(false)}>Cancel</button>}
    </> : <>
      {sent && <p role="status" style={{ ...panel, color: theme.green }}>Sent to the MD for approval</p>}
      <ErrorBox error={detail.error} />
      {countId && !displayed && !detail.error && (detail.loading || detail.data?.id !== countId
        ? <p role="status">Loading count…</p> : <p>This stock count is unavailable.</p>)}
      {displayed && <CountDetail key={displayed.id} count={displayed} canReview={canReview} canSeeCurrent={canSeeCurrent} onReviewed={refresh} />}
      <section style={panel} aria-label="Recent counts">
        <h2 style={ui.section}>Recent counts</h2>
        <ErrorBox error={list.error} />
        {list.loading && siteId && <p role="status">Loading counts…</p>}
        {list.data?.siteId === siteId && (list.data.rows?.length ? list.data.rows.map(count => <button key={count.id} {...readControl} type="button"
          style={{ ...ui.btn(), display: 'block', textAlign: 'left', width: '100%', padding: '10px 12px', marginBottom: 8, overflowWrap: 'anywhere' }}
          onClick={() => { setCountId(count.id); setSent(false) }}>
          <strong>{fmtDate(count.count_date)}</strong>
          <Status count={count} />
          <div>{count.counted_by_name || '—'} · Total difference {totalValue(count.lines)}{count.block_lines?.length > 0 && <> · Blocks difference {blocksQuantity(count.block_lines.reduce((sum, line) => sum + Number(line.variance_qty || 0), 0), true)}</>}</div>
        </button>) : <p>No counts recorded for this site.</p>)}
      </section>
    </>}
  </div>
}

export function StockCountDashboard({ userProfile, onOpen, today = lagosToday() }) {
  const { siteId: assignedSiteId, loading: assignmentLoading, error: assignmentError } = useAssignedSite()
  const md = hasRole(userProfile, 'md')
  const ico = hasRole(userProfile, 'ico')
  const weekday = new Date(today + 'T00:00:00Z').getUTCDay()
  const dueDay = ico && (weekday === 5 || weekday === 6)
  const result = useSiteRead(async () => {
    if (assignmentLoading || assignmentError) return null
    const pending = md ? stockCounts.waitingCount().catch(() => 0) : 0
    const due = dueDay ? Promise.all([
      stockCounts.activeSites(), stockCounts.thisWeek(shiftScorecardDate(today, 1 - weekday), today),
    ]).then(([sites, counts]) => {
      const counted = new Set(counts.map(count => count.site_id))
      return sites.filter(site => (!assignedSiteId || assignedSiteId === site.id) && !counted.has(site.id)).map(site => site.name)
    }).catch(() => []) : []
    return { pending: await pending, due: await due }
  }, [md, dueDay, today, assignedSiteId, assignmentLoading, assignmentError])
  const pending = md ? result.data?.pending : 0
  const due = dueDay ? result.data?.due : null
  if (assignmentLoading || assignmentError || (!pending && !due?.length)) return null
  return <section style={{ ...panel, ...row }} aria-label="Stock count reminders">
    {pending > 0 && <button {...readControl} type="button" style={ui.btn('primary')} onClick={() => onOpen()}>
      {pending} stock {pending === 1 ? 'count' : 'counts'} waiting for approval
    </button>}
    {due?.length > 0 && <button {...readControl} type="button" style={{ ...ui.btn(), color: theme.accent, overflowWrap: 'anywhere' }} onClick={() => onOpen()}>
      Stock count due: {due.join(', ')}
    </button>}
  </section>
}

export default withPhase7Touch(withAssignedSite(StockCountPage))
