import { useState } from 'react'
import { withAssignedSite } from '../AssignedSite'
import { FixedSite, useSites } from '../SitePicker'
import { siteContractsService } from '../../services/siteContracts'
import { lagosToday } from '../../utils/lateEntry'
import { deliveryMonthStart, deliveryPeriodRange } from './DeliveryCost'
import { useSiteRead } from './useSiteRead'
import { ErrorBox, fmtDec, fmtQty, fmtNaira, Pill, StackTable, theme, ui, withPhase7Touch } from './siteUi'

const control = { 'data-board-allow': true, 'data-ico-allow': true }
const panel = { ...ui.panel, minWidth: 0, overflowWrap: 'anywhere' }
const costColor = value => Number(value) > 0 ? theme.red : theme.green
const signedMoney = value => value == null ? '' : (Number(value) > 0 ? '+' : Number(value) < 0 ? '−' : '') + fmtNaira(Math.abs(Number(value)))
const quantity = (value, unit) => value == null ? '—' : fmtDec(value) + (unit ? ' ' + unit : '')

function CostTable({ section }) {
  return <StackTable headers={['Item', 'Budget', 'Actual', 'Over / under', 'Spend']}>
    {(section.lines || []).map(line => <tr key={line.key}>
      <td style={ui.td}>{line.label}
        {!line.complete && <div><Pill label="Incomplete" color={theme.accent} /></div>}
        {line.note && <div style={ui.hint}>{line.note}</div>}
      </td>
      <td style={ui.td}>{quantity(line.budget_qty, line.unit)}{line.budget_amount != null && <div>{fmtNaira(line.budget_amount)}</div>}</td>
      <td style={ui.td}>{quantity(line.actual_qty, line.unit)}{line.actual_amount != null && <div>{fmtNaira(line.actual_amount)}</div>}</td>
      <td style={{ ...ui.td, color: costColor(line.variance) }}>{signedMoney(line.variance)}</td>
      <td style={ui.td}>{fmtNaira(line.spend)}</td>
    </tr>)}
    <tr><td style={ui.td}><strong>Total</strong></td><td style={ui.td}>{fmtNaira(section.budget_total)}</td>
      <td style={ui.td}>{fmtNaira(section.actual_total)}<div style={ui.hint}>{fmtNaira(section.actual_per_block)} a block (budget {fmtNaira(section.budget_per_block)})</div></td>
      <td style={{ ...ui.td, color: costColor(section.variance) }}>{signedMoney(section.variance)}</td><td style={ui.td} />
    </tr>
  </StackTable>
}

function SiteCosts({ assignedSiteId }) {
  const { sites, error } = useSites()
  const clientSites = sites.filter(s => s.site_type === 'client_site').sort((a, b) => a.name.localeCompare(b.name))
  const [chosen, setChosen] = useState('')
  const siteId = assignedSiteId || chosen || clientSites[0]?.id || ''
  const today = lagosToday()
  const [period, setPeriod] = useState('month')
  const [custom, setCustom] = useState({ from: deliveryMonthStart(today), to: today })
  const { from, to } = deliveryPeriodRange(period, today, custom)
  const valid = !!from && !!to && to >= from
  const result = useSiteRead(async () => siteId && valid
    ? { siteId, from, to, summary: await siteContractsService.costSummary(siteId, from, to) } : null,
  [siteId, from, to])
  const data = result.data?.siteId === siteId && result.data.from === from && result.data.to === to ? result.data.summary : null
  if (result.error?.code === '42501') return null
  const overall = data?.overall || {}
  return <div style={{ minWidth: 0, overflowWrap: 'anywhere' }}>
    <h1 style={ui.title}>Cost against budget</h1>
    {data?.basis && <p style={ui.hint}>{data.basis}</p>}
    <ErrorBox error={error || result.error} />
    <section style={panel}>
      <label style={ui.label} htmlFor="site-costs-site">Site</label>
      {assignedSiteId ? <FixedSite id="site-costs-site" siteId={assignedSiteId} sites={sites} style={ui.input} /> :
        <select {...control} id="site-costs-site" style={ui.input} value={siteId} onChange={e => setChosen(e.target.value)}>
          {!siteId && <option value="">Choose a client site</option>}
          {clientSites.map(site => <option key={site.id} value={site.id}>{site.name}</option>)}
        </select>}
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 12 }}>
        {[['week','This week'],['month','This month'],['last_month','Last month'],['custom','Custom']].map(([value, label]) =>
          <button {...control} key={value} type="button" style={ui.btn(period === value ? 'primary' : 'secondary')} aria-pressed={period === value} onClick={() => setPeriod(value)}>{label}</button>)}
      </div>
      {period === 'custom' && <div style={ui.formGrid}>
        <label>From<input {...control} style={ui.input} type="date" value={custom.from} onChange={e => setCustom(p => ({ ...p, from: e.target.value }))} /></label>
        <label>To<input {...control} style={ui.input} type="date" min={custom.from} value={custom.to} onChange={e => setCustom(p => ({ ...p, to: e.target.value }))} /></label>
      </div>}
      {!valid && <p style={ui.hint}>Choose a valid period.</p>}
    </section>
    {result.loading && <p role="status">Loading costs…</p>}
    {data && <>
      <section aria-label="Overall cost" style={panel}>
        <strong style={{ display: 'block', fontSize: 28, color: overall.over ? theme.red : overall.complete ? theme.green : theme.accent }}>{overall.over ? 'Over budget' : overall.complete ? 'Within budget' : 'Within budget so far — figures incomplete'}</strong>
        <div style={{ fontSize: 22, color: costColor(overall.variance) }}>{signedMoney(overall.variance)}</div>
        <p>Budget {fmtNaira(overall.budget_total)} · Actual {fmtNaira(overall.actual_total)}</p>
        {!overall.complete && <p style={{ color: theme.accent }}>Some figures are missing — see the lines marked Incomplete. The result may change.</p>}
        {overall.not_in_bill_total > 0 && <p>Plus {fmtNaira(overall.not_in_bill_total)} not in the bill (repairs)</p>}
      </section>
      <section aria-label="Production costs" style={panel}><h2 style={ui.section}>Production</h2>
        <p>{fmtQty(data.production?.blocks_made || 0)} blocks made · {fmtQty(data.production?.production_days || 0)} days</p>
        <CostTable section={data.production || {}} />
      </section>
      <section aria-label="Delivery costs" style={panel}><h2 style={ui.section}>Delivery</h2>
        <p>{fmtQty(data.delivery?.loads || 0)} loads · {fmtQty(data.delivery?.blocks || 0)} blocks</p>
        {data.delivery?.lines?.length ? <CostTable section={data.delivery} /> : <p>No deliveries in this period.</p>}
      </section>
      <section style={panel}><h2 style={ui.section}>Not in the bill / quantities</h2>
        {(data.other || []).map(line => <div key={line.key} style={{ padding: '8px 0' }}>
          <strong>{line.label}</strong>
          {!line.complete && <Pill label="Incomplete" color={theme.accent} />}
          {line.key === 'breakage' ? <div style={{ color: Number(line.actual_qty) > Number(line.budget_qty) ? theme.red : theme.textMuted }}>
            Allowed {fmtQty(line.budget_qty)} · actual {fmtQty(line.actual_qty)} blocks
          </div> : (line.budget_qty != null || line.actual_qty != null) && <div>{quantity(line.budget_qty, line.unit)} → {quantity(line.actual_qty, line.unit)}</div>}
          {(line.actual_amount != null || line.spend != null) && <div>{fmtNaira(line.actual_amount ?? line.spend)}</div>}
          {line.note && <div style={ui.hint}>{line.note}</div>}
        </div>)}
      </section>
      <details style={panel}><summary {...control} style={{ minHeight: 44, cursor: 'pointer' }}>How this is worked out</summary>
        <p>{data.basis}</p>
        <div>Cement: {fmtNaira(data.prices?.cement_per_bag)}/bag</div>
        <div>Dust: {fmtNaira(data.prices?.dust_per_t)}/t + haulage {fmtNaira(data.prices?.dust_haulage_per_t)}/t</div>
        <div>Diesel: {fmtNaira(data.prices?.diesel_per_l)}/L</div>
        <div>Site running: {fmtNaira(data.prices?.site_running_per_day)}/day</div>
        <div>Driver: {fmtNaira(data.prices?.driver_per_trip)}/trip</div>
      </details>
    </>}
  </div>
}
export default withPhase7Touch(withAssignedSite(SiteCosts))
