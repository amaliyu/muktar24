import { useSiteRead } from './useSiteRead'
import { requisitionsService } from '../../services/requisitions'
import { RECEIPT_STATUSES, number } from '../../utils/requisitionText'
import { withAssignedSite } from '../AssignedSite'
import { LateReasonField, useLateReason } from '../LateReasonField'
import { withPhase7Touch } from './siteUi'
import { useEffect, useMemo, useState } from 'react'
import SitePicker, { useSites } from '../SitePicker'
import { DUTSE_SITE_ID, siteName } from '../../services/sites'
import { siteContractsService, lagosToday } from '../../services/siteContracts'
import { hasRole } from '../../lib/roles'
import { compressImage } from '../../utils/compressImage'
import { buildRejectionNoticeText } from '../../utils/siteNotices'
import { theme, ui, Pill, fmtDec, fmtNaira, fmtDate, ErrorBox, SkeletonRows, PhotoLink, CopyButton, ConfirmDialog, StackTable } from './siteUi'

// Phase 7B-1 — every material delivery checked on arrival. Writes go through
// the record_material_receipt RPC, which adds ONLY the accepted quantity to
// stock; corrections are void + re-record (void_material_receipt adds an
// offsetting 'out' movement). Supply-only receipts do not change stock;
// descriptive details can be updated without changing quantities or dates.

export const RECEIVING_WRITE_ROLES = ['md', 'store_officer', 'production_manager', 'assistant_production_manager']
export const RECEIVING_VOID_ROLES = ['md', 'store_officer']

const paymentStatuses = { disbursed: 'Paid', md_approved: 'Approved', funded: 'Funded' }

const toNum = (v) => (v === '' || v == null ? NaN : Number(v))

// Why the form can't be submitted yet, or null when it can. The DB enforces
// the same rules; this keeps the button honest.
export function receiptFormProblem(form, item) {
  if (!item) return 'Choose the item delivered.'
  const del = toNum(form.delivered)
  const acc = toNum(form.accepted === '' ? form.delivered : form.accepted)
  if (!(del > 0)) return 'Enter the delivered quantity.'
  if (!(acc >= 0) || acc > del) return 'Accepted must be between 0 and the delivered quantity.'
  if (acc < del && !form.reason.trim()) return 'Give a reason for the rejected quantity.'
  if (!form.receivedOn) return 'Enter the date received.'
  return null
}

const isDustOrChippings = (item) => item?.material === 'dust' || item?.material === 'chippings'
const itemFields = (item) => ({
  itemId: item?.id ?? '',
  price: '',
  paymentRequestId: '',
  unit: item?.unit === 'kg' && isDustOrChippings(item) ? 'tonnes' : 'kg',
})
const emptyForm = () => ({ ...itemFields(), receivedOn: lagosToday(), delivered: '', accepted: '', reason: '', supplier: '', ref: '', notes: '', photo: null })

export const ReceivingForm = withAssignedSite(MaterialReceiptForm)
function MaterialReceiptForm({ onSaved, assignedSiteId, initialSiteId, receipts = [], onNavigate }) {
  const { sites, error: sitesError } = useSites()
  const [siteId, setSiteId] = useState(assignedSiteId || initialSiteId || DUTSE_SITE_ID)
  const count = useSiteRead(async () => ({ siteId, date: await siteContractsService.lastApprovedCountDate(siteId) }), [siteId])
  const countDate = count.data?.siteId === siteId ? count.data.date : null
  const [items, setItems] = useState([])
  const [itemsErr, setItemsErr] = useState(null)
  const [form, setForm] = useState(emptyForm)
  const supplyOnly = !!countDate && !!form.receivedOn && form.receivedOn <= countDate
  const lateEntry = useLateReason(form.receivedOn)
  const [busy, setBusy] = useState(false)
  const [confirmWeight, setConfirmWeight] = useState(false)
  const [err, setErr] = useState(null)
  const [ok, setOk] = useState('')

  useEffect(() => {
    let alive = true
    setItems([]); setItemsErr(null)
    setForm(f => ({ ...f, ...itemFields() }))
    siteContractsService.listSiteItems(siteId)
      .then(r => { if (alive) setItems(r) })
      .catch(e => { if (alive) setItemsErr(e) })
    return () => { alive = false }
  }, [siteId])

  const item = items.find(i => i.id === form.itemId)
  const site = sites.find(row => row.id === siteId)
  const clientItem = item?.owner === 'client' && site?.site_type === 'client_site'
  const [requisitionChoice, setRequisitionChoice] = useState(null)
  useEffect(() => { setRequisitionChoice(null) }, [siteId, clientItem])
  const requisitions = useSiteRead(() => clientItem ? requisitionsService.list(siteId, RECEIPT_STATUSES) : [], [siteId, clientItem])
  const requisitionOptions = (requisitions.data || []).filter(row => row.site_id === siteId)
  const suppliers = useSiteRead(() => item?.owner === 'apcl'
    ? siteContractsService.listSupplierNames().catch(() => []) : [], [item?.owner])
  const sources = [...new Set([
    ...receipts.filter(receipt => receipt.site_id === siteId).map(receipt => receipt.supplier_or_source),
    ...(item?.owner === 'apcl' ? suppliers.data || [] : []),
  ].map(value => value?.trim()).filter(Boolean))].sort((a, b) => a.localeCompare(b))
  const requisitionId = clientItem ? (requisitionChoice ?? requisitionOptions.find(row => row.site_id === siteId && row.status === 'client_approved')?.id ?? '') : ''
  const isKg = item?.unit === 'kg'
  const bulkMaterial = isKg && isDustOrChippings(item)
  const deliveredKg = Number(form.delivered)
  const factor = isKg && form.unit === 'tonnes' ? 1000 : 1
  const accRaw = form.accepted === '' ? form.delivered : form.accepted
  const rejected = (toNum(form.delivered) || 0) - (toNum(accRaw) || 0)
  const apclItem = item?.owner === 'apcl'
  const [requestsVersion, setRequestsVersion] = useState(0)
  const refreshRequests = () => setRequestsVersion(version => version + 1)
  const requests = useSiteRead(async () => ({
    siteId, rows: await siteContractsService.openMaterialRequests(siteId),
  }), [siteId, requestsVersion])
  const paymentCategory = item?.material === 'diesel' ? 'Production Fuel' : 'Raw Materials'
  const paymentOptions = apclItem && requests.data?.siteId === siteId
    ? requests.data.rows.filter(request => request.category === paymentCategory)
    : []
  const chosenPayment = paymentOptions.find(request => request.id === form.paymentRequestId)
  useEffect(() => {
    if (form.paymentRequestId && !chosenPayment) {
      setForm(current => ({ ...current, paymentRequestId: '' }))
    }
  }, [form.paymentRequestId, chosenPayment])
  const priceRequired = apclItem && site?.site_type === 'client_site'
  const priceUnit = ({ bags: 'bag', litres: 'litre', kg: 'tonne' })[item?.unit] || item?.unit
  const price = toNum(form.price)
  const unitCost = isKg ? Number((price / 1000).toFixed(4)) : price
  const validPrice = Number.isFinite(unitCost) && unitCost > 0
  const priceProblem = apclItem && !site ? (sitesError?.message || 'Waiting for site details.')
    : apclItem && (priceRequired || form.price !== '') && !validPrice
      ? `Enter the price per ${priceUnit} for this delivery.` : null
  const problem = receiptFormProblem(form, item) || priceProblem
  const set = (k) => (e) => setForm(f => ({ ...f, [k]: e.target.value }))

  const submit = (e) => {
    e.preventDefault()
    if (problem || lateEntry.invalid || busy || confirmWeight) return
    if (bulkMaterial && form.unit === 'kg' && deliveredKg < 100) {
      setConfirmWeight(true)
      return
    }
    saveReceipt()
  }

  const saveReceipt = async () => {
    if (problem || lateEntry.invalid) return
    setConfirmWeight(false)
    setBusy(true); setErr(null); setOk('')
    let photoPath = null
    let photoWarn = ''
    try {
      if (form.photo) {
        try {
          const site = sites.find(s => s.id === siteId)
          const file = await compressImage(form.photo)
          photoPath = await siteContractsService.uploadPhoto({ siteCode: site?.code, kind: 'receipts', date: form.receivedOn, file })
        } catch (pe) {
          photoWarn = ` The photo did not upload (${pe.message}); the delivery was saved without it.`
        }
      }
      const savedCountDate = await siteContractsService.lastApprovedCountDate(siteId) || countDate
      const savedSupplyOnly = !!savedCountDate && form.receivedOn <= savedCountDate
      await siteContractsService.recordReceipt({
        ...lateEntry.payload,
        ...(chosenPayment ? { paymentRequestId: chosenPayment.id } : {}),
        ...(apclItem && validPrice ? { unitCost } : {}),
        ...(requisitionOptions.some(row => row.site_id === siteId && row.id === requisitionId) ? { requisitionId } : {}),
        itemId: form.itemId,
        receivedOn: form.receivedOn,
        qtyDelivered: Number(form.delivered) * factor,
        qtyAccepted: Number(accRaw) * factor,
        rejectionReason: rejected > 0 ? form.reason.trim() : null,
        supplier: form.supplier.trim(),
        ref: form.ref.trim(),
        photoPath,
        notes: form.notes.trim(),
      })
      setOk(savedSupplyOnly
        ? `Delivery recorded for supply only (before the ${fmtDate(savedCountDate)} stock count). Stock not changed.${photoWarn}`
        : `Delivery recorded. ${fmtDec(Number(accRaw) * factor)} ${item.unit} added to ${item.name} stock.${photoWarn}`)
      lateEntry.reset()
      refreshRequests()
      setForm(f => ({ ...emptyForm(), receivedOn: f.receivedOn }))
      if (!savedSupplyOnly) {
        const fresh = await siteContractsService.listSiteItems(siteId).catch(() => null)
        if (fresh) setItems(fresh)
      }
      onSaved?.()
    } catch (e2) {
      if (!lateEntry.handleError(e2)) setErr(e2)
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
    <form style={ui.panel} onSubmit={submit} aria-label="Record a delivery">
      <div style={ui.section}>Record a delivery</div>
      <ErrorBox error={err} />
      {ok && <div style={ui.ok}>{ok}</div>}
      <fieldset disabled={confirmWeight} style={{ border: 0, margin: 0, padding: 0, minWidth: 0 }}>
      <div style={ui.formGrid}>
        <div style={ui.field}>
          <label style={ui.label}>Site</label>
          <SitePicker value={siteId} onChange={setSiteId} style={ui.input} />
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-item">Item *</label>
          <select id="rcv-item" style={ui.input} value={form.itemId} onChange={e => {
            const nextItem = items.find(i => i.id === e.target.value)
            setForm(f => ({ ...f, ...itemFields(nextItem) }))
          }}>
            <option value="">— Select item —</option>
            {items.map(i => <option key={i.id} value={i.id}>{i.name} ({i.unit}){i.owner === 'client' ? ' · Client-owned' : ''}</option>)}
          </select>
          {itemsErr && <div style={ui.fieldError}>Could not load this site's items: {itemsErr.message}</div>}
          {!itemsErr && items.length === 0 && <div style={ui.hint}>No stock items at this site yet.</div>}
          {item?.owner === 'client' && <div style={{ marginTop: '6px' }}><Pill label="Client-owned" color={theme.blue} /> <span style={ui.hint}>Not APCL stock or cost.</span></div>}
        </div>
        {apclItem && <div style={{ ...ui.field, minWidth: 0 }}>
          <label style={ui.label} htmlFor="rcv-payment">Paid by payment request</label>
          <select id="rcv-payment" style={ui.input} value={chosenPayment?.id || ''} onChange={set('paymentRequestId')}
            disabled={!paymentOptions.length || busy}>
            <option value="">Not linked</option>
            {paymentOptions.map(request => <option key={request.id} value={request.id}>
              {request.reference} — {fmtNaira(request.amount)} — {request.purpose || request.payee_name || '—'} ({paymentStatuses[request.status]})
            </option>)}
          </select>
          <div style={ui.hint}>Optional. A paid request closes automatically when you save this delivery.</div>
          {requests.loading && <div role="status" style={ui.hint}>Loading payment requests…</div>}
          {!requests.loading && !requests.error && !paymentOptions.length &&
            <div style={ui.hint}>No approved or paid requests for this material at this site.</div>}
          <ErrorBox error={requests.error} onRetry={refreshRequests} />
          {chosenPayment?.status === 'disbursed' &&
            <div style={ui.hint}>Saving this will close {chosenPayment.reference}.</div>}
        </div>}
        {clientItem && <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-requisition">Against requisition</label>
          <select id="rcv-requisition" style={ui.input} value={requisitionId} onChange={e => setRequisitionChoice(e.target.value)}>
            <option value="">None</option>
            {requisitionOptions.filter(row => row.site_id === siteId).map(row => <option key={row.id} value={row.id}>{row.reference} — {number(row.qty_total)} blocks</option>)}
          </select>
          <ErrorBox error={requisitions.error} />
          {!requisitions.loading && !requisitions.error && requisitionOptions.length === 0 && <div style={ui.hint}>
            No sent requisition for this site yet — enter it in Material Requisitions and mark it sent, then pick it here.
            {onNavigate && <div><button type="button" style={ui.btn()} onClick={() => onNavigate('requisitions', siteId)}>Material Requisitions</button></div>}
          </div>}
        </div>}
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-date">Date received *</label>
          <input id="rcv-date" type="date" max={lagosToday()} style={ui.input} value={form.receivedOn} onChange={e => { lateEntry.reset(); set('receivedOn')(e) }} />
          {supplyOnly && <div style={{ ...ui.hint, color: theme.accent }}>Before the {fmtDate(countDate)} stock count — this will be recorded for supply only. Stock will not change (the count already holds it).</div>}
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-del">Delivered *</label>
          <div style={{ display: 'flex', gap: '8px' }}>
            <input id="rcv-del" type="number" inputMode="decimal" min="0" step="any" style={{ ...ui.input, flex: 1, minWidth: 0 }} value={form.delivered} onChange={set('delivered')} />
            {isKg ? (
              <select aria-label="Unit" style={{ ...ui.input, width: '104px' }} value={form.unit} onChange={set('unit')}>
                <option value="kg">kg</option>
                <option value="tonnes">tonnes</option>
              </select>
            ) : <span style={{ ...ui.input, width: '104px', display: 'flex', alignItems: 'center', color: theme.textMuted, background: 'transparent' }}>{item?.unit || '—'}</span>}
          </div>
          {isKg && form.unit === 'tonnes' && form.delivered !== '' && <div style={ui.hint}>= {fmtDec(Number(form.delivered) * 1000)} kg will be stored</div>}
          {bulkMaterial && form.unit === 'kg' && form.delivered !== '' && <div style={ui.hint}>= {deliveredKg / 1000} t</div>}
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-acc">Accepted *</label>
          <input id="rcv-acc" type="number" inputMode="decimal" min="0" step="any" style={ui.input} value={form.accepted} placeholder={form.delivered || 'same as delivered'} onChange={set('accepted')} />
          <div style={{ ...ui.hint, color: rejected > 0 ? theme.red : theme.textMuted, fontWeight: rejected > 0 ? 700 : 400 }} data-testid="rejected-live">
            Rejected: {fmtDec(Math.max(rejected, 0))} {isKg ? form.unit : (item?.unit || '')}
          </div>
        </div>
        {apclItem && <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-price">Price per {priceUnit} (₦)</label>
          <input id="rcv-price" style={ui.input} type="number" inputMode="decimal" min="0" step="any"
            value={form.price} onChange={set('price')} required={priceRequired} />
          {validPrice && Number.isFinite(toNum(accRaw)) && <div style={ui.hint}>
            Accepted quantity total: {fmtNaira(Number(accRaw) * factor * unitCost)}
          </div>}
        </div>}
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-reason">Rejection reason {rejected > 0 ? '*' : ''}</label>
          <input id="rcv-reason" style={{ ...ui.input, borderColor: rejected > 0 && !form.reason.trim() ? theme.red : theme.border }} value={form.reason} onChange={set('reason')} disabled={!(rejected > 0)} placeholder={rejected > 0 ? 'e.g. caked bags, wet dust' : 'Only when some is rejected'} />
          {rejected > 0 && !form.reason.trim() && <div style={ui.fieldError}>Required when anything is rejected.</div>}
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-sup">Supplier / source</label>
          <input id="rcv-sup" list="rcv-sources" style={ui.input} value={form.supplier} onChange={set('supplier')} />
          <datalist id="rcv-sources">{sources.map(source => <option key={source} value={source} />)}</datalist>
          {item?.owner === 'client' && <div style={ui.hint}>The company on the waybill — the quarry, depot or seller the client bought from. No paper? Write the client's name and who brought it.</div>}
          {apclItem && <div style={ui.hint}>The supplier APCL paid, as on the receipt or waybill.</div>}
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-ref">Truck / waybill ref</label>
          <input id="rcv-ref" style={ui.input} value={form.ref} onChange={set('ref')} />
          <div style={ui.hint}>Plate number and waybill/receipt number, e.g. YAB 421 DX, WB 0457.</div>
        </div>
        <div style={ui.field}>
          <label style={ui.label} htmlFor="rcv-photo">Photo</label>
          <input id="rcv-photo" type="file" accept="image/*" capture="environment" style={{ ...ui.input, paddingTop: '10px' }} onChange={e => setForm(f => ({ ...f, photo: e.target.files?.[0] || null }))} />
        </div>
      </div>
      <div style={ui.field}>
        <label style={ui.label} htmlFor="rcv-notes">Notes</label>
        <textarea id="rcv-notes" style={ui.textarea} value={form.notes} onChange={set('notes')} />
      </div>
      {problem && form.delivered !== '' && <div style={{ ...ui.hint, marginBottom: '8px' }}>{problem}</div>}
      <LateReasonField entry={lateEntry} />
      <button type="submit" style={{ ...ui.btn('primary', !!problem || lateEntry.invalid || busy), width: '100%', minHeight: '52px' }} disabled={!!problem || lateEntry.invalid || busy}>
        {busy ? 'Saving…' : 'Record delivery'}
      </button>
      </fieldset>
    </form>
    {confirmWeight && (
      <ConfirmDialog
        title="Confirm delivered weight"
        body={`You entered ${deliveredKg} kg (${deliveredKg / 1000} t). Dust and chippings usually arrive by the tonne. Is ${deliveredKg} kg correct?`}
        confirmLabel={`Yes, ${deliveredKg} kg`}
        cancelLabel="Change it"
        onCancel={() => setConfirmWeight(false)}
        onConfirm={saveReceipt}
      />
    )}
    </>
  )
}

function ReceiptDetails({ row, sites, onCancel, onSaved }) {
  const [form, setForm] = useState({ supplier: row.supplier_or_source || '', ref: row.truck_or_waybill_ref || '', notes: row.notes || '', requisitionId: row.requisition_id || '', photo: null })
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const statuses = [...RECEIPT_STATUSES, 'closed']
  const requisitions = useSiteRead(() => requisitionsService.list(row.site_id, statuses), [row.site_id])
  const options = (requisitions.data || []).filter(r => r.site_id === row.site_id && statuses.includes(r.status))
  const ownName = form.supplier.trim() && row.received_by_name?.trim() && form.supplier.trim().toLowerCase() === row.received_by_name.trim().toLowerCase()
  const set = key => e => setForm(f => ({ ...f, [key]: e.target.value }))
  return <ConfirmDialog title="Add details" confirmLabel="Save details" busy={busy} onCancel={onCancel} onConfirm={async () => {
    if (busy) return
    setBusy(true); setError(null)
    try {
      let photoPath = null
      if (form.photo) photoPath = await siteContractsService.uploadPhoto({
        siteCode: sites.find(s => s.id === row.site_id)?.code, kind: 'receipts', date: row.received_on,
        file: await compressImage(form.photo),
      })
      await siteContractsService.updateReceiptDetails(row.id, {
        supplier: form.supplier.trim(), ref: form.ref.trim(), notes: form.notes.trim(),
        photoPath, requisitionId: form.requisitionId || null,
      })
      await onSaved()
    } catch (e) { setError(e) }
    finally { setBusy(false) }
  }}>
    <div style={{ maxHeight: '60vh', overflowY: 'auto', minWidth: 0 }}>
    <div style={ui.field}><label style={ui.label} htmlFor="details-supplier">Supplier / vendor</label>
      <input id="details-supplier" style={ui.input} value={form.supplier} onChange={set('supplier')} />
      {ownName && <div style={{ ...ui.hint, color: theme.accent }}>Enter the vendor who supplied it, not your own name.</div>}
    </div>
    <div style={ui.field}><label style={ui.label} htmlFor="details-ref">Truck / waybill / delivery note no.</label>
      <input id="details-ref" style={ui.input} value={form.ref} onChange={set('ref')} />
    </div>
    <div style={ui.field}><label style={ui.label} htmlFor="details-requisition">Requisition</label>
      <select id="details-requisition" style={ui.input} value={form.requisitionId} onChange={set('requisitionId')}>
        <option value="">None</option>
        {form.requisitionId && !options.some(r => r.id === form.requisitionId) && <option value={form.requisitionId}>Current requisition</option>}
        {options.map(r => <option key={r.id} value={r.id}>{r.reference} — {number(r.qty_total)} blocks</option>)}
      </select>
      <ErrorBox error={requisitions.error} />
    </div>
    <div style={ui.field}><label style={ui.label} htmlFor="details-notes">Notes</label>
      <textarea id="details-notes" style={ui.textarea} value={form.notes} onChange={set('notes')} />
    </div>
    <div style={ui.field}><label style={ui.label} htmlFor="details-photo">Photo</label>
      <input id="details-photo" style={{ ...ui.input, paddingTop: 10 }} type="file" accept="image/*" capture="environment" onChange={e => setForm(f => ({ ...f, photo: e.target.files?.[0] || null }))} />
    </div>
    <p style={ui.hint}>Quantities and dates can't change here — to correct those, the MD or Store Officer voids the delivery and it is recorded again.</p>
    <ErrorBox error={error} />
    </div>
  </ConfirmDialog>
}

function MaterialReceiving({ userProfile, initialSiteId, onNavigate }) {
  const canWrite = hasRole(userProfile, ...RECEIVING_WRITE_ROLES)
  const canVoid = hasRole(userProfile, ...RECEIVING_VOID_ROLES)
  const { sites } = useSites()
  const [filter, setFilter] = useState({ siteId: '', from: '', to: '', itemId: '' })
  const [rows, setRows] = useState([])
  const [loading, setLoading] = useState(true)
  const [err, setErr] = useState(null)
  const [detailsTarget, setDetailsTarget] = useState(null)
  const [voidTarget, setVoidTarget] = useState(null)
  const [voidReason, setVoidReason] = useState('')
  const [voidBusy, setVoidBusy] = useState(false)
  const [voidErr, setVoidErr] = useState(null)

  const load = async () => {
    setLoading(true); setErr(null)
    try {
      setRows(await siteContractsService.listReceipts(filter))
    } catch (e) {
      setErr(e)
    } finally {
      setLoading(false)
    }
  }
  useEffect(() => { load() }, [filter.siteId, filter.from, filter.to, filter.itemId])

  // Item filter options come from what has been received, so the list only
  // offers items that can match.
  const itemOptions = useMemo(() => {
    const m = new Map()
    rows.forEach(r => { if (!m.has(r.item_id)) m.set(r.item_id, `${r.item?.name || 'Item'} · ${siteName(r.site_id, sites)}`) })
    return [...m.entries()]
  }, [rows, sites])

  const doVoid = async () => {
    setVoidBusy(true); setVoidErr(null)
    try {
      await siteContractsService.voidReceipt(voidTarget.id, voidReason.trim())
      setVoidTarget(null); setVoidReason('')
      await load()
    } catch (e) {
      setVoidErr(e)
    } finally {
      setVoidBusy(false)
    }
  }

  return (
    <div>
      <div style={ui.header}>
        <div>
          <div style={ui.title}>Material Receiving</div>
          <div style={ui.subtitle}>Every delivery checked on arrival. Only the accepted quantity goes into stock. To correct a record, void it and record it again.</div>
        </div>
      </div>

      {canWrite && <ReceivingForm onSaved={load} receipts={rows} initialSiteId={initialSiteId} onNavigate={onNavigate} />}

      <div style={ui.panel}>
        <div style={ui.section}>Deliveries</div>
        <div style={{ ...ui.formGrid, marginBottom: '8px' }}>
          <div style={ui.field}><label style={ui.label}>Site</label><SitePicker allowAll value={filter.siteId} onChange={v => setFilter(f => ({ ...f, siteId: v, itemId: '' }))} style={ui.input} /></div>
          <div style={ui.field}><label style={ui.label}>From</label><input data-board-allow type="date" style={ui.input} value={filter.from} onChange={e => setFilter(f => ({ ...f, from: e.target.value }))} /></div>
          <div style={ui.field}><label style={ui.label}>To</label><input data-board-allow type="date" style={ui.input} value={filter.to} onChange={e => setFilter(f => ({ ...f, to: e.target.value }))} /></div>
          <div style={ui.field}>
            <label style={ui.label}>Item</label>
            <select data-board-allow style={ui.input} value={filter.itemId} onChange={e => setFilter(f => ({ ...f, itemId: e.target.value }))}>
              <option value="">All items</option>
              {itemOptions.map(([id, label]) => <option key={id} value={id}>{label}</option>)}
            </select>
          </div>
        </div>
        <ErrorBox error={err && `Could not load deliveries: ${err.message}`} onRetry={load} />
        {loading ? <SkeletonRows /> : !err && rows.length === 0 ? (
          <div style={{ color: theme.textMuted, fontSize: '13px', padding: '12px 0' }}>No deliveries recorded for this filter.{canWrite ? ' Use the form above to record one.' : ''}</div>
        ) : !err && (
          <div>
            <StackTable headers={['Date', 'Site', 'Item', 'Delivered', 'Accepted', 'Rejected', 'Reason', 'Supplier / ref', 'Photo', '']} rightCols={[3, 4, 5]}>
                {rows.map(r => {
                  const unit = r.item?.unit || ''
                  const rej = Number(r.qty_rejected || 0)
                  const site = siteName(r.site_id, sites)
                  return (
                    <tr key={r.id} style={r.voided ? { opacity: 0.6 } : undefined}>
                      <td style={ui.td}>{fmtDate(r.received_on)}<div style={ui.hint}>{r.received_by_name || ''}</div></td>
                      <td style={ui.td}>{site}</td>
                      <td style={ui.td}>
                        {r.item?.name || '—'}
                        {r.supply_only && <div style={{ marginTop: 4 }}><Pill label="Supply only" color={theme.accent} /><div style={ui.hint}>Before a stock count — stock not changed</div></div>}
                        {r.payment_request_id && <div style={{ marginTop: '4px' }}>
                          <Pill label={r.payment_request?.reference ? `Paid by ${r.payment_request.reference}` : 'Linked to payment request'} color={theme.blue} />
                        </div>}
                        {r.item?.owner === 'client' && <div style={{ marginTop: '4px' }}><Pill label="Client-owned" color={theme.blue} /></div>}
                        {r.voided && <div style={{ marginTop: '4px' }}><Pill status="voided" label="Voided" /><div style={ui.hint}>{r.void_reason}</div></div>}
                      </td>
                      <td style={{ ...ui.td, ...ui.right }}>{fmtDec(r.qty_delivered)} {unit}</td>
                      <td style={{ ...ui.td, ...ui.right }}>{fmtDec(r.qty_accepted)} {unit}</td>
                      <td style={{ ...ui.td, ...ui.right, color: rej > 0 ? theme.red : theme.text, fontWeight: rej > 0 ? 700 : 400 }}>{fmtDec(rej)} {unit}</td>
                      <td style={ui.td}>{r.rejection_reason || '—'}</td>
                      <td style={ui.td}>{r.supplier_or_source || '—'}<div style={ui.hint}>{r.truck_or_waybill_ref || ''}</div></td>
                      <td style={ui.td}><PhotoLink path={r.photo_path} /></td>
                      <td style={{ ...ui.td, whiteSpace: 'nowrap' }}>
                        <div style={{ display: 'flex', flexDirection: 'column', gap: '6px', alignItems: 'flex-start' }}>
                          {rej > 0 && r.item?.owner === 'client' && !r.voided && (
                            <CopyButton label="Copy rejection notice" text={buildRejectionNoticeText({
                              siteName: site, receivedOn: r.received_on, qtyRejected: rej, unit, itemName: r.item?.name,
                              ref: r.truck_or_waybill_ref, reason: r.rejection_reason, hasPhoto: !!r.photo_path,
                            })} />
                          )}
                          {canWrite && !r.voided && <button type="button" style={ui.btn()} onClick={() => setDetailsTarget(r)}>Add details</button>}
                          {canVoid && !r.voided && (
                            <button type="button" style={ui.small(theme.red)} onClick={() => { setVoidTarget(r); setVoidReason(''); setVoidErr(null) }}>Void</button>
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

      {detailsTarget && <ReceiptDetails key={detailsTarget.id} row={detailsTarget} sites={sites} onCancel={() => setDetailsTarget(null)} onSaved={async () => { setDetailsTarget(null); await load() }} />}
      {voidTarget && (
        <ConfirmDialog
          title={`Void delivery of ${voidTarget.item?.name || 'item'} on ${fmtDate(voidTarget.received_on)}?`}
          body={voidTarget.supply_only ? 'This supply-only delivery will be marked void. Stock will not change.' : `This removes ${fmtDec(voidTarget.qty_accepted)} ${voidTarget.item?.unit || ''} from stock with an offsetting entry. The record stays, marked void. Record the delivery again if it needs correcting.`}
          confirmLabel="Void delivery" danger busy={voidBusy} confirmDisabled={!voidReason.trim()}
          onCancel={() => setVoidTarget(null)} onConfirm={doVoid}
        >
          <label style={ui.label} htmlFor="void-reason">Reason *</label>
          <input id="void-reason" style={ui.input} value={voidReason} onChange={e => setVoidReason(e.target.value)} autoFocus />
          <div style={{ marginTop: '8px' }}><ErrorBox error={voidErr} /></div>
        </ConfirmDialog>
      )}
    </div>
  )
}

export default withPhase7Touch(MaterialReceiving)
