import DeliveryCost, { DELIVERY_COST_ROLES, deliveryMonthStart } from './DeliveryCost'
import { useSiteRead } from './useSiteRead'
import { emptyTransport, TransportFields, TransportLabel, transportProblem, useTransportOptions } from './HandoverTransport'
import { withAssignedSite } from '../AssignedSite'
import { LateReasonField, useLateReason } from '../LateReasonField'
import { withPhase7Touch } from './siteUi'
import { useEffect, useMemo, useRef, useState } from 'react'
import { FixedSite, useSites } from '../SitePicker'
import { siteName } from '../../services/sites'
import { productsService } from '../../services/products'
import { siteContractsService, lagosToday } from '../../services/siteContracts'
import { hasRole } from '../../lib/roles'
import { compressImage } from '../../utils/compressImage'
import { handoverYardWarning } from '../../utils/handoverYard'
import { theme, ui, Pill, fmtQty, fmtNaira, fmtDate, countdown, daysFrom, ErrorBox, SkeletonRows, PhotoLink, ConfirmDialog, StackTable } from './siteUi'

// Phase 7B-1 — blocks handed to the client and the client's verdict.
// status, deemed_accept_due and rectify_due are computed by the DB trigger and
// shown read-only. Sequoia deemed acceptance is applied by the nightly job,
// never from the UI.

export const HANDOVER_WRITE_ROLES = ['md', 'production_manager', 'assistant_production_manager', 'store_officer']

const emptyForm = (siteId = '') => ({ siteId, date: lagosToday(), blockType: '', qty: '', clientRep: '', notes: '', photo: null, broken_loading: '0', broken_offloading: '0', loading_paid: '', loadingPayInvalid: false })

// Look up while typing so a repeated waybill stays visible without disabling Save.
function useWaybillWarning(siteId, value, excludeId) {
  const [result, setResult] = useState({ key: '', rows: [], error: null })
  const number = value?.trim().toUpperCase() || ''
  const key = JSON.stringify([siteId, number, excludeId])
  useEffect(() => {
    let active = true
    setResult({ key: '', rows: [], error: null })
    if (siteId && number) siteContractsService.findByWaybill(siteId, number, excludeId)
      .then(rows => { if (active) setResult({ key, rows, error: null }) })
      .catch(error => { if (active) setResult({ key, rows: [], error }) })
    return () => { active = false }
  }, [key])
  return {
    rows: result.key === key ? result.rows : [], error: result.key === key ? result.error : null,
    async check() {
      const rows = await siteContractsService.findByWaybill(siteId, number, excludeId)
      setResult({ key, rows, error: null })
      // If a duplicate only appeared at save time, let the user see it first.
      return !rows.length || (result.key === key && rows.every(row => result.rows.some(old => old.id === row.id)))
    },
  }
}
function WaybillWarning({ number, result }) {
  return <><ErrorBox error={result.error} />{result.rows.map(row => <p key={row.id} role="status" style={{ color: theme.accent }}>
    Waybill {number.trim().toUpperCase()} is already on the handover of {fmtDate(row.handover_date)} ({fmtQty(row.qty_handed_over)} {row.block_type}). Only save if the same trip carried two block types.
  </p>)}</>
}

function useCuredStock(siteId, blockType, date, excludeId) {
  const [state, setState] = useState({})
  const request = useRef(0)
  const key = JSON.stringify([siteId, blockType, date, excludeId])
  const currentKey = useRef(key)
  currentKey.current = key
  const refresh = async () => {
    const id = ++request.current
    setState({ key, loading: true })
    if (!siteId || !blockType || !date) { setState({ key }); return }
    try {
      const data = await siteContractsService.curedStock(siteId, blockType, date, excludeId)
      if (id === request.current && currentKey.current === key) setState({ key, data })
    } catch (error) {
      if (id === request.current && currentKey.current === key) setState({ key, error })
    }
  }
  useEffect(() => {
    refresh()
    return () => { request.current++ }
  }, [key])
  return { ...(state.key === key ? state : { loading: true }), refresh }
}

const breakageProblem = value => [value.broken_loading, value.broken_offloading].some(raw => !Number.isInteger(Number(raw || 0)) || Number(raw || 0) < 0)
  ? 'Enter broken blocks as whole numbers (0 or more).' : null

function BreakageFields({ value, onChange, id }) {
  return <>{[['broken_loading', 'Broken while loading'], ['broken_offloading', 'Broken while offloading']].map(([key, label]) => <div key={key} style={ui.field}>
    <label style={ui.label} htmlFor={id + key}>{label}</label>
    <input id={id + key} style={ui.input} type="number" inputMode="numeric" min="0" step="1" value={value[key]} onChange={e => onChange({ [key]: e.target.value })} />
    <div style={ui.hint}>Not counted in the quantity handed over.</div>
  </div>)}</>
}

function CuringWarning({ data, total, reason, onChange, id }) {
  return <div style={{ ...ui.panel, color: theme.accent, borderColor: theme.accent }}>
    <p>Only {fmtQty(data.available)} blocks here are {data.min_cure_days} days old (made on or before {fmtDate(data.cutoff)}). {fmtQty(total - Number(data.available))} of these {fmtQty(total)} would be younger than {data.min_cure_days} days.</p>
    <label style={ui.label} htmlFor={id}>Reason for handing over early</label>
    <textarea id={id} style={ui.textarea} required minLength={10} value={reason} onChange={e => onChange(e.target.value)} />
    {reason.trim().length < 10 && <div style={ui.hint}>Give a reason for handing over early (at least 10 characters).</div>}
  </div>
}

function BreakageDialog({ row, onCancel, onSaved }) {
  const [value, setValue] = useState({ broken_loading: String(row.broken_loading || 0), broken_offloading: String(row.broken_offloading || 0) })
  const [reason, setReason] = useState(row.early_reason || '')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const cured = useCuredStock(row.site_id, row.block_type, row.handover_date, row.id)
  const total = Number(row.qty_handed_over) + Number(value.broken_loading || 0) + Number(value.broken_offloading || 0)
  const above = cured.data?.applies && total > Number(cured.data.available)
  const problem = breakageProblem(value) || (above && reason.trim().length < 10 ? 'Give a reason for handing over early (at least 10 characters).' : null)
  return <ConfirmDialog title="Edit breakage" confirmLabel="Save breakage" busy={busy} confirmDisabled={cured.loading || !!problem} onCancel={onCancel} onConfirm={async () => {
    if (cured.loading || problem || busy) return
    setBusy(true); setError(null)
    try {
      await siteContractsService.updateBreakage(row.id, { broken_loading: Number(value.broken_loading || 0), broken_offloading: Number(value.broken_offloading || 0), early_reason: above ? reason.trim() : null })
      await onSaved()
    } catch (e) { setError(e) }
    finally { setBusy(false) }
  }}>
    <BreakageFields value={value} onChange={patch => setValue(v => ({ ...v, ...patch }))} id="edit-breakage" />
    <ErrorBox error={cured.error} />
    {above && <CuringWarning data={cured.data} total={total} reason={reason} onChange={setReason} id="edit-early-reason" />}
    {breakageProblem(value) && <div style={{ color: theme.red }}>{breakageProblem(value)}</div>}
    <ErrorBox error={error} />
  </ConfirmDialog>
}

const loaderPayProblem = (value, invalid = false) => invalid || (String(value ?? '').trim() !== '' && (!Number.isFinite(Number(value)) || Number(value) < 0))
  ? 'Enter what the loaders were paid, or leave it blank.' : null
const loaderPayValue = value => String(value ?? '').trim() === '' ? null : Number(value)

function LoaderPayField({ value, invalid, onChange, rate, qty, id }) {
  const budget = rate == null ? null : Number(rate) * Number(qty || 0)
  const problem = loaderPayProblem(value, invalid)
  return <div style={ui.field}>
    <label style={ui.label} htmlFor={id}>Loaders paid (₦)</label>
    <input id={id} style={ui.input} type="number" min="0" step="any" inputMode="decimal" value={value} onChange={e => onChange(e.target.value, e.target.validity.badInput)} />
    {budget != null && <div style={ui.hint}>Budget: {fmtNaira(budget)} ({fmtNaira(rate)} per block)</div>}
    {problem && <div style={{ ...ui.hint, color: theme.red }}>{problem}</div>}
  </div>
}

function LoaderPayDialog({ row, rate, onCancel, onSaved }) {
  const [value, setValue] = useState(row.loading_paid == null ? '' : String(row.loading_paid))
  const [invalid, setInvalid] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const problem = loaderPayProblem(value, invalid)
  return <ConfirmDialog title="Edit loader pay" confirmLabel="Save loader pay" onCancel={onCancel} busy={busy} confirmDisabled={!!problem} onConfirm={async () => {
    if (busy || problem) return
    setBusy(true); setError(null)
    try {
      await siteContractsService.updateLoadingPaid(row.id, loaderPayValue(value))
      await onSaved()
    } catch (e) { setError(e) }
    finally { setBusy(false) }
  }}>
    <LoaderPayField id="edit-loader-pay" value={value} invalid={invalid} onChange={(v, bad) => { setValue(v); setInvalid(bad) }} rate={rate} qty={row.qty_handed_over} />
    <ErrorBox error={error} />
  </ConfirmDialog>
}

function Handovers({ userProfile, assignedSiteId }) {
  const canWrite = hasRole(userProfile, ...HANDOVER_WRITE_ROLES)
  const isMD = userProfile?.role === 'md'
  const today = lagosToday()
  const { sites, error: sitesErr } = useSites()
  const clientSites = sites.filter(s => s.site_type === 'client_site')
  const [siteFilter, setSiteFilter] = useState('')
  const [deliveryRevision, setDeliveryRevision] = useState(0)
  const refreshDelivery = () => setDeliveryRevision(n => n + 1)
  const canSeeDelivery = hasRole(userProfile, ...DELIVERY_COST_ROLES)
  const [loaderPayTarget, setLoaderPayTarget] = useState(null)
  const [rows, setRows] = useState([])
  const [yard, setYard] = useState([])
  const [products, setProducts] = useState([])
  const [loading, setLoading] = useState(true)
  const [err, setErr] = useState(null)
  const [form, setForm] = useState(() => emptyForm(assignedSiteId || ''))
  const deliverySiteId = assignedSiteId || siteFilter || form.siteId
  const rateSites = [...new Set([form.siteId, ...rows.map(r => r.site_id)].filter(Boolean))].sort()
  const rateKey = JSON.stringify(rateSites)
  const yardsticks = useSiteRead(async () => {
    if (!canSeeDelivery) return null
    const results = await Promise.all(rateSites.map(async id => {
      try { return [id, (await siteContractsService.deliveryCost(id, deliveryMonthStart(today), today))?.yardsticks?.by_block_type || []] }
      catch (error) { if (error.code === '42501') return [id, []]; throw error }
    }))
    return Object.fromEntries(results)
  }, [canSeeDelivery, rateKey, today, deliveryRevision])
  const loadingRate = (siteId, blockType) => yardsticks.data?.[siteId]?.find(r => r.block_type === blockType)?.loading_rate_per_block
  const lateEntry = useLateReason(form.date)
  const cured = useCuredStock(form.siteId, form.blockType, form.date)
  const [earlyReason, setEarlyReason] = useState('')
  const handoverTotal = Number(form.qty) + Number(form.broken_loading || 0) + Number(form.broken_offloading || 0)
  const aboveCured = cured.data?.applies && handoverTotal > Number(cured.data.available)
  useEffect(() => { setEarlyReason('') }, [form.siteId, form.blockType, form.date])
  useEffect(() => { if (!aboveCured) setEarlyReason('') }, [aboveCured])
  const [transport, setTransport] = useState(emptyTransport)
  const options = useTransportOptions(form.siteId, form.date)
  const [breakageTarget, setBreakageTarget] = useState(null)
  const [transportTarget, setTransportTarget] = useState(null)
  const repairOptions = useTransportOptions(transportTarget?.site_id, transportTarget?.handover_date)
  const [repair, setRepair] = useState(emptyTransport)
  const duplicate = useWaybillWarning(form.siteId, transport.waybill_no)
  const repairDuplicate = useWaybillWarning(transportTarget?.site_id, repair.waybill_no, transportTarget?.id)
  useEffect(() => { setTransport(emptyTransport()) }, [form.siteId, form.date])
  const [busy, setBusy] = useState(false)
  const [formErr, setFormErr] = useState(null)
  const [ok, setOk] = useState('')
  const [verdict, setVerdict] = useState(null)   // { row, accepted, rejected, reason, date }
  const [rectify, setRectify] = useState(null)   // { row, date, notes }
  const [delTarget, setDelTarget] = useState(null)
  const [dlgBusy, setDlgBusy] = useState(false)
  const [dlgErr, setDlgErr] = useState(null)
  const [yardConfirm, setYardConfirm] = useState(null)   // warning text awaiting "Save anyway"

  useEffect(() => {
    productsService.getActive().then(p => setProducts(p.filter(x => x.is_own_production !== false))).catch(e => setFormErr(e))
  }, [])
  useEffect(() => {
    if (!form.siteId && clientSites.length) setForm(f => ({ ...f, siteId: clientSites[0].id }))
  }, [clientSites.length])

  const load = async () => {
    setLoading(true); setErr(null)
    try {
      const [h, y] = await Promise.all([
        siteContractsService.listHandovers({ siteId: siteFilter || null }),
        siteContractsService.listYard(null),
      ])
      setRows(h); setYard(y)
    } catch (e) {
      setErr(e)
    } finally {
      setLoading(false)
    }
  }
  useEffect(() => { load() }, [siteFilter])

  const isFullSupply = (siteId) => sites.find(s => s.id === siteId)?.contract_model === 'full_supply'
  const yardFor = (siteId, blockType) => yard.find(y => y.site_id === siteId && y.block_type === blockType)
  const shownYard = yard.filter(y => !siteFilter || y.site_id === siteFilter)
  const formYard = form.blockType ? yardFor(form.siteId, form.blockType) : null
  const overYard = formYard && Number(form.qty) > Number(formYard.in_yard)
  const set = (k) => (e) => setForm(f => ({ ...f, [k]: e.target.value }))
  const formProblem = !form.siteId ? 'Choose the site.' : !form.blockType ? 'Choose the block type.' : !(Number(form.qty) > 0) ? 'Enter the quantity handed over.' : !form.date ? 'Enter the date.' : loaderPayProblem(form.loading_paid, form.loadingPayInvalid) ? loaderPayProblem(form.loading_paid, form.loadingPayInvalid) : breakageProblem(form) ? breakageProblem(form) : cured.loading ? 'Wait for the curing check.' : aboveCured && earlyReason.trim().length < 10 ? 'Give a reason for handing over early (at least 10 characters).' : !options.data ? 'Wait for transport options.' : transportProblem(transport, options.data, form.notes)

  const submit = (e) => {
    e.preventDefault()
    if (formProblem || lateEntry.invalid || busy) return
    // Compare with the yard balance first; a missing yard row means 0 in the
    // yard. If the yard did not load, there is nothing to compare against.
    const warning = cured.data?.applies ? null : handoverYardWarning({
      qty: form.qty,
      balance: err || loading ? null : (formYard ? formYard.in_yard : 0),
      blockType: form.blockType,
      siteName: siteName(form.siteId, sites),
    })
    if (warning) { setYardConfirm(warning); return }
    save()
  }

  const save = async () => {
    if (formProblem || lateEntry.invalid) return
    setBusy(true); setFormErr(null); setOk('')
    let photoPath = null
    let photoWarn = ''
    try {
      if (!await duplicate.check()) return
      if (form.photo) {
        try {
          const site = sites.find(s => s.id === form.siteId)
          photoPath = await siteContractsService.uploadPhoto({ siteCode: site?.code, kind: 'handovers', date: form.date, file: await compressImage(form.photo) })
        } catch (pe) {
          photoWarn = ` The photo did not upload (${pe.message}); the handover was saved without it.`
        }
      }
      await siteContractsService.createHandover({
        ...lateEntry.payload,
        loading_paid: loaderPayValue(form.loading_paid),
        early_reason: aboveCured ? earlyReason.trim() : null,
        ...transport, waybill_no: transport.waybill_no.trim().toUpperCase(), vehicle_id: transport.vehicle_id || null, vehicle_plate: transport.vehicle_id ? null : transport.vehicle_plate.trim(), driver_staff_id: transport.driver_staff_id || null, driver_name: transport.driver_staff_id ? null : transport.driver_name.trim(),
        site_id: form.siteId, handover_date: form.date, block_type: form.blockType,
        qty_handed_over: Math.round(Number(form.qty)), broken_loading: Number(form.broken_loading || 0), broken_offloading: Number(form.broken_offloading || 0), client_rep: form.clientRep.trim() || null,
        photo_path: photoPath, notes: form.notes.trim() || null,
      })
      refreshDelivery()
      setOk(`Handover recorded: ${fmtQty(form.qty)} ${form.blockType}.${photoWarn}`)
      setTransport(emptyTransport())
      lateEntry.reset()
      setEarlyReason('')
      await cured.refresh()
      setForm(f => ({ ...emptyForm(f.siteId), date: f.date }))
      await load()
    } catch (e2) {
      if (!lateEntry.handleError(e2)) setFormErr(e2)
    } finally {
      setBusy(false)
    }
  }

  const verdictProblem = useMemo(() => {
    if (!verdict) return null
    const a = Number(verdict.accepted || 0), r = Number(verdict.rejected || 0)
    if (a < 0 || r < 0) return 'Quantities cannot be negative.'
    if (a + r === 0) return 'Enter the accepted and/or rejected quantity.'
    if (a + r > verdict.row.qty_handed_over) return `Accepted + rejected cannot exceed ${fmtQty(verdict.row.qty_handed_over)} handed over.`
    if (r > 0 && !verdict.reason.trim()) return 'Give the rejection reason.'
    if (!verdict.date) return 'Enter the verdict date.'
    return null
  }, [verdict])

  const runDialog = async (fn) => {
    setDlgBusy(true); setDlgErr(null)
    try {
      await fn()
      refreshDelivery()
      setVerdict(null); setRectify(null); setDelTarget(null)
      await load()
    } catch (e) {
      setDlgErr(e)
    } finally {
      setDlgBusy(false)
    }
  }

  return (
    <div>
      <div style={ui.header}>
        <div>
          <div style={ui.title}>Block Handovers</div>
          <div style={ui.subtitle}>Blocks handed to the client, the client's verdict, and the rectification clock.</div>
        </div>
      </div>
      <ErrorBox error={sitesErr && `Could not load sites: ${sitesErr.message}`} />

      <ErrorBox error={yardsticks.error} />
      {canSeeDelivery && clientSites.length > 0 && <div style={ui.panel}>
        <label style={ui.label} htmlFor="delivery-site">Delivery cost site</label>
        {assignedSiteId ? <FixedSite id="delivery-site" siteId={assignedSiteId} sites={sites} style={ui.input} /> :
          <select id="delivery-site" data-board-allow data-ico-allow style={ui.input} value={deliverySiteId} onChange={e => setSiteFilter(e.target.value)}>
            {clientSites.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}
          </select>}
      </div>}
      <DeliveryCost siteId={deliverySiteId} userProfile={userProfile} revision={deliveryRevision} />
      {/* Yard balance per block type */}
      <div style={ui.panel}>
        <div style={ui.section}>Site yard balance</div>
        {loading ? <SkeletonRows rows={1} /> : shownYard.length === 0 ? (
          <div style={{ color: theme.textMuted, fontSize: '13px' }}>No batches or handovers at client sites yet.</div>
        ) : (
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(200px, 1fr))', gap: '12px' }}>
            {shownYard.map(y => (
              <div key={`${y.site_id}-${y.block_type}`} style={{ border: `1px solid ${theme.border}`, borderRadius: '8px', padding: '12px', background: theme.surface }}>
                <div style={ui.micro}>{y.site_name} · {y.block_type}</div>
                <div style={{ fontSize: '24px', fontWeight: '700', color: Number(y.in_yard) < 0 ? theme.red : theme.text, ...ui.num, marginTop: '4px' }}>{fmtQty(y.in_yard)}</div>
                <div style={ui.hint}>in yard · {fmtQty(y.batched)} batched − {fmtQty(y.damaged_after_batch)} damaged − {fmtQty(y.handed_over)} handed over</div>
              </div>
            ))}
          </div>
        )}
      </div>

      {canWrite && (
        <form style={ui.panel} onSubmit={submit} aria-label="Record a handover">
          <div style={ui.section}>Record a handover</div>
          <ErrorBox error={formErr} />
          {ok && <div style={ui.ok}>{ok}</div>}
          <div style={ui.formGrid}>
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-site">Site *</label>
              {assignedSiteId ? <FixedSite id="ho-site" siteId={assignedSiteId} sites={sites} style={ui.input} /> : <select id="ho-site" style={ui.input} value={form.siteId} onChange={set('siteId')}>
                {clientSites.length === 0 && <option value="">No client sites</option>}
                {clientSites.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}
              </select>}
            </div>
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-date">Handover date *</label>
              <input id="ho-date" type="date" max={lagosToday()} style={ui.input} value={form.date} onChange={e => { lateEntry.reset(); set('date')(e) }} />
            </div>
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-type">Block type *</label>
              <select id="ho-type" style={ui.input} value={form.blockType} onChange={set('blockType')}>
                <option value="">— Select —</option>
                {products.map(p => <option key={p.id} value={p.name}>{p.name}</option>)}
              </select>
            </div>
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-qty">Quantity handed over *</label>
              <input id="ho-qty" type="number" inputMode="numeric" min="1" step="1" style={ui.input} value={form.qty} onChange={set('qty')} />
              <BreakageFields value={form} onChange={patch => setForm(f => ({ ...f, ...patch }))} id="ho" />
              {breakageProblem(form) && <div style={{ color: theme.red }}>{breakageProblem(form)}</div>}
              <ErrorBox error={cured.error} />
              {cured.data?.applies && <div style={ui.hint}>Ready to hand over (14+ days old): {fmtQty(cured.data.available)}.{cured.data.next_ready_on && <> Next {fmtQty(cured.data.next_ready_qty)} ready on {fmtDate(cured.data.next_ready_on)}.</>}</div>}
              {aboveCured && <CuringWarning data={cured.data} total={handoverTotal} reason={earlyReason} onChange={setEarlyReason} id="ho-early-reason" />}
              {formYard && <div style={ui.hint}>In yard: {fmtQty(formYard.in_yard)}</div>}
              {!cured.loading && !cured.data?.applies && overYard && <div style={{ ...ui.fieldError, color: theme.accent }}>More than the {fmtQty(formYard.in_yard)} recorded in the yard. Check batches and damages — you can still save.</div>}
            </div>
            <LoaderPayField id="ho-loader-pay" value={form.loading_paid} invalid={form.loadingPayInvalid} onChange={(value, bad) => setForm(f => ({ ...f, loading_paid: value, loadingPayInvalid: bad }))} rate={loadingRate(form.siteId, form.blockType)} qty={form.qty} />
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-rep">Client representative</label>
              <input id="ho-rep" style={ui.input} value={form.clientRep} onChange={set('clientRep')} />
            </div>
            <div style={ui.field}>
              <label style={ui.label} htmlFor="ho-photo">Photo</label>
              <input id="ho-photo" type="file" accept="image/*" capture="environment" style={{ ...ui.input, paddingTop: '10px' }} onChange={e => setForm(f => ({ ...f, photo: e.target.files?.[0] || null }))} />
            </div>
          </div>
          <div style={ui.field}>
            <label style={ui.label} htmlFor="ho-notes">Notes</label>
            <textarea id="ho-notes" style={ui.textarea} value={form.notes} onChange={set('notes')} />
            <div style={ui.hint}>Where the blocks went</div>
          </div>
          <TransportFields value={transport} onChange={setTransport} options={options.data} error={options.error} />
          <WaybillWarning number={transport.waybill_no} result={duplicate} />
          <LateReasonField entry={lateEntry} />
          <button type="submit" style={{ ...ui.btn('primary', !!formProblem || lateEntry.invalid || busy), width: '100%', minHeight: '52px' }} disabled={!!formProblem || lateEntry.invalid || busy}>
            {busy ? 'Saving…' : 'Record handover'}
          </button>
        </form>
      )}

      <div style={ui.panel}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px', flexWrap: 'wrap', marginBottom: '12px' }}>
          <div style={{ ...ui.section, marginBottom: 0 }}>Handovers</div>
          <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
            {[{ id: '', name: 'All sites' }, ...clientSites].map(s => (
              <button key={s.id || 'all'} data-board-allow data-ico-allow type="button" onClick={() => setSiteFilter(s.id)}
                style={{ ...ui.small(siteFilter === s.id ? theme.accent : theme.textMuted), minHeight: '36px' }}>{s.name}</button>
            ))}
          </div>
        </div>
        <ErrorBox error={err && `Could not load handovers: ${err.message}`} onRetry={load} />
        {loading ? <SkeletonRows /> : !err && rows.length === 0 ? (
          <div style={{ color: theme.textMuted, fontSize: '13px', padding: '12px 0' }}>No handovers recorded yet.</div>
        ) : !err && (
          <div>
            <StackTable headers={['Date', 'Site', 'Block type', 'Handed', 'Accepted', 'Rejected', 'Status', 'Clock', 'Rep / notes', 'Photo', '']} rightCols={[3, 4, 5]}>
                {rows.map(r => {
                  const rate = loadingRate(r.site_id, r.block_type)
                  const loadingBudget = rate == null ? null : Number(rate) * Number(r.qty_handed_over)
                  const fullSupply = isFullSupply(r.site_id)
                  const openRejection = r.qty_rejected > 0 && !r.rectified_on
                  const rectOverdue = openRejection && daysFrom(today, r.rectify_due) < 0
                  return (
                    <tr key={r.id}>
                      <td style={ui.td}>{fmtDate(r.handover_date)}</td>
                      <td style={ui.td}>{siteName(r.site_id, sites)}</td>
                      <td style={ui.td}>{r.block_type}</td>
                      <td style={{ ...ui.td, ...ui.right }}>{fmtQty(r.qty_handed_over)}</td>
                      <td style={{ ...ui.td, ...ui.right }}>{fmtQty(r.qty_accepted)}</td>
                      <td style={{ ...ui.td, ...ui.right, color: r.qty_rejected > 0 ? theme.red : theme.text }}>{fmtQty(r.qty_rejected)}</td>
                      <td style={ui.td}>
                        <Pill status={r.status} />
                        {r.loading_paid != null ? <div style={{ ...ui.hint, color: loadingBudget == null ? theme.textMuted : Number(r.loading_paid) > loadingBudget ? theme.red : theme.green }}>
                          Loaders paid {fmtNaira(r.loading_paid)}{loadingBudget != null && <> (budget {fmtNaira(loadingBudget)})</>}
                        </div> : <div style={ui.hint}>Loader pay not recorded</div>}
                        {(r.broken_loading > 0 || r.broken_offloading > 0) && <div style={ui.hint}>Broken: {fmtQty(r.broken_loading || 0)} loading · {fmtQty(r.broken_offloading || 0)} offloading</div>}
                        {r.under_cure_qty > 0 && <div style={{ ...ui.hint, color: theme.accent }}>{fmtQty(r.under_cure_qty)} under 14 days — {r.early_reason || 'no reason given'}</div>}
                        {r.verdict_on && <div style={ui.hint}>verdict {fmtDate(r.verdict_on)}</div>}
                        {r.rejection_reason && <div style={ui.hint}>{r.rejection_reason}</div>}
                      </td>
                      <td style={ui.td}>
                        {r.status === 'pending' && fullSupply && r.deemed_accept_due && (
                          <div style={{ color: theme.accent, fontSize: '12px' }}>Deemed accepted after {fmtDate(r.deemed_accept_due)} ({countdown(today, r.deemed_accept_due)})</div>
                        )}
                        {openRejection && (
                          <div style={{ color: rectOverdue ? theme.red : theme.accent, fontSize: '12px', fontWeight: rectOverdue ? 700 : 400 }}>
                            {rectOverdue ? 'OVERDUE — ' : ''}Rectify by {fmtDate(r.rectify_due)} ({countdown(today, r.rectify_due)})
                          </div>
                        )}
                        {r.rectified_on && <div style={{ color: theme.green, fontSize: '12px' }}>Rectified {fmtDate(r.rectified_on)}{r.rectification_notes ? ` — ${r.rectification_notes}` : ''}</div>}
                        {r.deemed && <div style={ui.hint}>Applied by the nightly job</div>}
                      </td>
                      <td style={ui.td}>{r.client_rep || '—'}{r.notes && <div style={ui.hint}>{r.notes}</div>}<TransportLabel row={r} vehicles={options.data?.vehicles} />{canWrite && ((!r.vehicle_id && !r.vehicle_plate) || !r.waybill_no) && <button style={ui.btn()} onClick={() => { setTransportTarget(r); setRepair({ ...emptyTransport(), waybill_no: r.waybill_no || '', vehicle_id: r.vehicle_id || '', vehicle_plate: r.vehicle_plate || '', driver_staff_id: r.driver_staff_id || '', driver_name: r.driver_name || '', loader_ids: r.loader_ids || [], otherTruck: !!r.vehicle_plate && !r.vehicle_id, otherDriver: !!r.driver_name && !r.driver_staff_id }); setDlgErr(null) }}>Add waybill, truck &amp; loaders</button>}</td>
                      <td style={ui.td}><PhotoLink path={r.photo_path} /></td>
                      <td style={ui.td}>
                        <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', alignItems: 'flex-start' }}>
                          {canWrite && <button type="button" style={ui.btn()} onClick={() => setLoaderPayTarget(r)}>Edit loader pay</button>}
                          {canWrite && <button type="button" style={ui.btn()} onClick={() => setBreakageTarget(r)}>Edit breakage</button>}
                          {canWrite && r.status === 'pending' && (
                            <button type="button" style={ui.small()} onClick={() => { setDlgErr(null); setVerdict({ row: r, accepted: String(r.qty_handed_over), rejected: '0', reason: '', date: today }) }}>Verdict</button>
                          )}
                          {canWrite && openRejection && (
                            <button type="button" style={ui.small(theme.green)} onClick={() => { setDlgErr(null); setRectify({ row: r, date: today, notes: '' }) }}>Rectified</button>
                          )}
                          {isMD && (
                            <button type="button" style={ui.small(theme.red)} onClick={() => { setDlgErr(null); setDelTarget(r) }}>Delete</button>
                          )}
                        </div>
                      </td>
                    </tr>
                  )
                })}
            </StackTable>
          </div>
        )}
      </div>

      {loaderPayTarget && <LoaderPayDialog key={loaderPayTarget.id} row={loaderPayTarget} rate={loadingRate(loaderPayTarget.site_id, loaderPayTarget.block_type)} onCancel={() => setLoaderPayTarget(null)} onSaved={async () => {
        setLoaderPayTarget(null)
        refreshDelivery()
        await load()
      }} />}
      {breakageTarget && <BreakageDialog row={breakageTarget} onCancel={() => setBreakageTarget(null)} onSaved={async () => {
        setBreakageTarget(null)
        refreshDelivery()
        await load()
        await cured.refresh()
      }} />}
      {transportTarget && <ConfirmDialog title="Add waybill, truck & loaders" confirmLabel="Save transport" busy={dlgBusy} confirmDisabled={!repairOptions.data || !!transportProblem(repair, repairOptions.data, transportTarget.notes || 'Legacy handover')} onCancel={() => setTransportTarget(null)} onConfirm={() => runDialog(async () => {
        if (!await repairDuplicate.check()) return
        await siteContractsService.updateTransport(transportTarget.id, { waybill_no: repair.waybill_no.trim().toUpperCase(), vehicle_id: repair.vehicle_id || null, vehicle_plate: repair.vehicle_id ? null : repair.vehicle_plate.trim(), driver_staff_id: repair.driver_staff_id || null, driver_name: repair.driver_staff_id ? null : repair.driver_name.trim(), loader_ids: repair.loader_ids }); setTransportTarget(null)
      })}><TransportFields value={repair} onChange={setRepair} options={repairOptions.data} error={repairOptions.error} /><WaybillWarning number={repair.waybill_no} result={repairDuplicate} /><ErrorBox error={dlgErr} /></ConfirmDialog>}
      {verdict && (
        <ConfirmDialog
          title={`Client verdict — ${fmtQty(verdict.row.qty_handed_over)} ${verdict.row.block_type}`}
          body={`Handed over ${fmtDate(verdict.row.handover_date)} at ${siteName(verdict.row.site_id, sites)}. A rejection opens a 2-day rectification clock.`}
          confirmLabel="Save verdict" busy={dlgBusy} confirmDisabled={!!verdictProblem}
          onCancel={() => setVerdict(null)}
          onConfirm={() => runDialog(() => siteContractsService.recordVerdict(verdict.row.id, {
            qty_accepted: Math.round(Number(verdict.accepted || 0)), qty_rejected: Math.round(Number(verdict.rejected || 0)),
            rejection_reason: Number(verdict.rejected) > 0 ? verdict.reason.trim() : null, verdict_on: verdict.date,
          }))}
        >
          <div style={ui.field}><label style={ui.label} htmlFor="v-acc">Accepted</label>
            <input id="v-acc" type="number" inputMode="numeric" min="0" style={ui.input} value={verdict.accepted} onChange={e => setVerdict(v => ({ ...v, accepted: e.target.value }))} /></div>
          <div style={ui.field}><label style={ui.label} htmlFor="v-rej">Rejected</label>
            <input id="v-rej" type="number" inputMode="numeric" min="0" style={ui.input} value={verdict.rejected} onChange={e => setVerdict(v => ({ ...v, rejected: e.target.value }))} /></div>
          <div style={ui.field}><label style={ui.label} htmlFor="v-reason">Rejection reason {Number(verdict.rejected) > 0 ? '*' : ''}</label>
            <input id="v-reason" style={ui.input} value={verdict.reason} disabled={!(Number(verdict.rejected) > 0)} onChange={e => setVerdict(v => ({ ...v, reason: e.target.value }))} /></div>
          <div style={ui.field}><label style={ui.label} htmlFor="v-date">Verdict date *</label>
            <input id="v-date" type="date" style={ui.input} value={verdict.date} onChange={e => setVerdict(v => ({ ...v, date: e.target.value }))} /></div>
          {verdictProblem && <div style={ui.hint}>{verdictProblem}</div>}
          <ErrorBox error={dlgErr} />
        </ConfirmDialog>
      )}

      {rectify && (
        <ConfirmDialog
          title={`Rectification — ${fmtQty(rectify.row.qty_rejected)} rejected ${rectify.row.block_type}`}
          body={`Rejected ${fmtDate(rectify.row.verdict_on)}: ${rectify.row.rejection_reason}. Due by ${fmtDate(rectify.row.rectify_due)}.`}
          confirmLabel="Save rectification" busy={dlgBusy} confirmDisabled={!rectify.date}
          onCancel={() => setRectify(null)}
          onConfirm={() => runDialog(() => siteContractsService.recordRectification(rectify.row.id, { rectified_on: rectify.date, rectification_notes: rectify.notes.trim() }))}
        >
          <div style={ui.field}><label style={ui.label} htmlFor="r-date">Rectified on *</label>
            <input id="r-date" type="date" style={ui.input} value={rectify.date} onChange={e => setRectify(v => ({ ...v, date: e.target.value }))} /></div>
          <div style={ui.field}><label style={ui.label} htmlFor="r-notes">What was done</label>
            <textarea id="r-notes" style={ui.textarea} value={rectify.notes} onChange={e => setRectify(v => ({ ...v, notes: e.target.value }))} /></div>
          <ErrorBox error={dlgErr} />
        </ConfirmDialog>
      )}

      {yardConfirm && !cured.data?.applies && (
        <ConfirmDialog
          title="Yard balance too low"
          body={yardConfirm}
          confirmLabel="Save anyway"
          onCancel={() => setYardConfirm(null)}
          onConfirm={() => { setYardConfirm(null); save() }}
        />
      )}

      {delTarget && (
        <ConfirmDialog
          title={`Delete handover of ${fmtQty(delTarget.qty_handed_over)} ${delTarget.block_type} on ${fmtDate(delTarget.handover_date)}?`}
          body={`At ${siteName(delTarget.site_id, sites)}. The blocks return to the site yard balance. This cannot be undone.`}
          confirmLabel="Delete handover" danger busy={dlgBusy}
          onCancel={() => setDelTarget(null)}
          onConfirm={() => runDialog(() => siteContractsService.deleteHandover(delTarget.id))}
        >
          <ErrorBox error={dlgErr} />
        </ConfirmDialog>
      )}
    </div>
  )
}

export default withPhase7Touch(withAssignedSite(Handovers))
