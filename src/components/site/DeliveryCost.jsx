import { useState } from 'react'
import { hasRole } from '../../lib/roles'
import { lagosToday } from '../../utils/lateEntry'
import { shiftScorecardDate } from '../../utils/siteScorecard'
import { siteContractsService } from '../../services/siteContracts'
import { useSiteRead } from './useSiteRead'
import { ErrorBox, fmtDate, fmtQty, fmtDec, fmtNaira, StackTable, theme, ui } from './siteUi'

export const DELIVERY_COST_ROLES = ['md', 'ico', 'accountant', 'board_member', 'logistics_manager', 'production_manager', 'assistant_production_manager', 'store_officer']
export const deliveryMonthStart = date => date.slice(0, 7) + '-01'
export function deliveryPeriodRange(period, today, custom) {
  if (period === 'custom') return custom
  if (period === 'last_month') {
    const to = shiftScorecardDate(deliveryMonthStart(today), -1)
    return { from: deliveryMonthStart(to), to }
  }
  return { from: period === 'week' ? shiftScorecardDate(today, -((new Date(today + 'T00:00:00Z').getUTCDay() + 6) % 7)) : deliveryMonthStart(today), to: today }
}
const readControl = { 'data-board-allow': true, 'data-ico-allow': true }
const costColor = value => Number(value) > 0 ? theme.red : theme.green
const signedMoney = value => value == null ? '—' : (Number(value) > 0 ? '+' : Number(value) < 0 ? '−' : '') + fmtNaira(Math.abs(Number(value)))
const row = { display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }

export default function DeliveryCost({ siteId, userProfile, revision = 0 }) {
  const today = lagosToday()
  const [period, setPeriod] = useState('month')
  const [custom, setCustom] = useState({ from: deliveryMonthStart(today), to: today })
  const { from, to } = deliveryPeriodRange(period, today, custom)
  const allowed = hasRole(userProfile, ...DELIVERY_COST_ROLES) && !!siteId
  const valid = !!from && !!to && to >= from
  const result = useSiteRead(async () => allowed && valid
    ? { siteId, from, to, cost: await siteContractsService.deliveryCost(siteId, from, to) } : null,
  [allowed, siteId, from, to, revision])
  const data = result.data?.siteId === siteId && result.data.from === from && result.data.to === to ? result.data.cost : null
  if (!allowed || result.error?.code === '42501') return null
  const t = data?.totals || {}
  const budgetPerLoad = t.budget_diesel_l_per_load
  const measuredColor = value => Number(value) > Number(budgetPerLoad) ? theme.red : theme.green
  return <section aria-label="Delivery cost" style={{ ...ui.panel, minWidth: 0, overflowWrap: 'anywhere' }}>
    <h3 style={ui.section}>Delivery cost{data?.site_name ? ' — ' + data.site_name : ''}</h3>
    <div style={row}>{[['week', 'This week'], ['month', 'This month'], ['custom', 'Custom']].map(([key, label]) =>
      <button {...readControl} type="button" key={key} aria-pressed={period === key} style={ui.btn(period === key ? 'primary' : 'secondary')} onClick={() => setPeriod(key)}>{label}</button>)}</div>
    {period === 'custom' && <div style={{ ...ui.formGrid, marginTop: 12 }}>
      <label>From<input {...readControl} style={ui.input} type="date" value={custom.from} onChange={e => setCustom(v => ({ ...v, from: e.target.value }))} /></label>
      <label>To<input {...readControl} style={ui.input} type="date" min={custom.from} value={custom.to} onChange={e => setCustom(v => ({ ...v, to: e.target.value }))} /></label>
    </div>}
    {!valid && <p style={ui.hint}>Choose a valid period.</p>}
    <ErrorBox error={result.error} />
    {result.loading && <p role="status">Loading delivery cost…</p>}
    {data && <>
      <p><strong>{fmtQty(t.loads || 0)} loads · {fmtQty(t.blocks || 0)} blocks</strong></p>
      <StackTable headers={['', 'Budget', 'Recorded', 'Over / under']}>
        <tr><td style={ui.td}>Diesel bought</td>
          <td style={ui.td}>{fmtDec(t.budget_diesel_l)} L · {fmtNaira(t.budget_diesel)}</td>
          <td style={ui.td}>{fmtDec(t.actual_diesel_l)} L · {fmtNaira(t.actual_diesel)}</td>
          <td style={{ ...ui.td, color: t.diesel_variance == null ? theme.textMuted : costColor(t.diesel_variance) }}>{t.diesel_variance == null ? 'Tanks still open' : signedMoney(t.diesel_variance)}</td>
        </tr>
        <tr><td style={ui.td}>Loaders</td><td style={ui.td}>{fmtNaira(t.budget_loading)}</td>
          <td style={ui.td}>{fmtNaira(t.actual_loading)}{t.loads_without_loading_paid > 0 && <> · {fmtQty(t.loads_without_loading_paid)} loads not recorded</>}</td>
          <td style={{ ...ui.td, color: costColor(t.loading_variance) }}>{t.loads_without_loading_paid > 0 || t.loading_variance == null ? '' : signedMoney(t.loading_variance)}</td>
        </tr>
        <tr><td style={ui.td}>Driver<div style={ui.hint}>Monthly pay spread over the month's trips</div></td><td style={ui.td}>{fmtNaira(t.budget_driver)}</td>
          <td style={ui.td}>{fmtNaira(t.actual_driver)}{t.loads_without_driver > 0 && <> · {fmtQty(t.loads_without_driver)} loads without a driver</>}</td>
          <td style={{ ...ui.td, color: costColor(Number(t.actual_driver) - Number(t.budget_driver)) }}>{t.loads_without_driver === 0 && t.actual_driver != null ? signedMoney(Number(t.actual_driver) - Number(t.budget_driver)) : ''}</td>
        </tr>
        <tr><td style={ui.td}>Total</td><td style={ui.td}>{fmtNaira(t.budget_total)}</td><td style={ui.td}>Recorded so far<div>{fmtNaira(t.actual_recorded_total)}</div></td><td style={ui.td} /></tr>
      </StackTable>
      {t.measured_l_per_load != null
        ? <p style={{ color: measuredColor(t.measured_l_per_load) }}>Measured: {fmtDec(t.measured_l_per_load)} L a load (budget {fmtDec(budgetPerLoad)} L)</p>
        : <p style={ui.hint}>Not measured yet — litres per load is measured from one refill to the next (budget {fmtDec(budgetPerLoad)} L)</p>}
      <h4>Trucks</h4>
      {(data.fills || []).map((fill, i) => <div key={fill.fuel_id || i} style={{ marginBottom: 12 }}>
        <div>{fill.vehicle} {fill.vehicle_number} · {fmtDate(fill.date)} · {fmtDec(fill.litres)} L · {fmtNaira(fill.amount)} · {fmtQty(fill.loads)} loads{fill.litres_per_load != null && <> · {fmtDec(fill.litres_per_load)} L a load{fill.tank_open ? ' so far' : ''}</>}</div>
        {fill.tank_open && <div style={ui.hint}>Tank open</div>}
        {fill.first_fill && <div style={ui.hint}>First fill — includes the drive to site, not a true measure</div>}
        {fill.positioning && !fill.first_fill && <div style={ui.hint}>Includes the drive to site — not a true measure</div>}
        {fill.counts_in_measure && <div style={{ ...ui.hint, color: measuredColor(fill.litres_per_load) }}>Measured</div>}
      </div>)}
      {t.fuel_entries === 0 && t.loads > 0 && <p style={ui.hint}>No truck diesel recorded for this site in this period. Record it under Vehicles → Fuel Log with the site chosen.</p>}
      <details><summary {...readControl} style={{ minHeight: 44, cursor: 'pointer' }}>By day</summary>
        {(data.days || []).map(day => <div key={day.date} style={{ ...ui.panel, marginTop: 8 }}>
          {fmtDate(day.date)} · {fmtQty(day.loads)} loads
          <div>Diesel L budget/bought: {fmtDec(day.budget_diesel_l)} / {fmtDec(day.actual_diesel_l)}</div>
          <div>Loaders budget/recorded: {fmtNaira(day.budget_loading)} / {fmtNaira(day.actual_loading)}</div>
        </div>)}
      </details>
    </>}
  </section>
}
