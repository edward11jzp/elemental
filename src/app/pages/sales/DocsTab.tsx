import { useMemo, useState } from 'react';
import { toast } from 'sonner';
import { Btn, Card, Chip, Input, Select, Table } from '../../components/admin/ui';
import { discardQuote, docLabel, fmt, payState, PAY_STATES, saleDateLabel, setSalePay, todayVe, veDay, voidSale, type PayState, type Sale } from '../../lib/sales';
import type { SalesCtx } from '../AdminSales';
import { SelfReviewBadge } from '../../lib/selfReview';

// Pendiente = presupuesto aún sin facturar, o venta sin cobrar del todo.
const esPendiente = (x: Sale) =>
  x.pay !== 'cancelado' && ((x.doc === 'cotizacion' && !x.convertedTo) || (x.doc !== 'cotizacion' && (x.pay === 'pendiente' || x.pay === 'parcial')));

export default function DocsTab({ ctx }: { ctx: SalesCtx }) {
  const [q, setQ] = useState('');
  const [pf, setPf] = useState('');
  // Estado del documento: presupuestos/ventas por confirmar o cobrar, o ya completadas.
  const [ef, setEf] = useState<'' | 'pendientes' | 'completadas'>('');
  const { isAdmin } = ctx;

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    return ctx.sales.filter((x) => (!pf || x.pay === pf) && (!ef || (ef === 'pendientes') === esPendiente(x))
      && (!s || x.id.toLowerCase().includes(s) || x.customer.toLowerCase().includes(s)));
  }, [ctx.sales, q, pf, ef]);
  const nPend = useMemo(() => ctx.sales.filter(esPendiente).length, [ctx.sales]);

  const descartar = async (s: Sale) => {
    if (!confirm(`¿Descartar el presupuesto ${s.id} de ${s.customer || 'Consumidor final'} (${fmt(s.total)})?`)) return;
    try {
      await discardQuote(s.id);
      await ctx.reloadSales();
      toast.success(`${s.id} descartado`);
    } catch (e: any) {
      toast.error(e.message);
    }
  };

  const changePay = async (s: Sale, pay: PayState) => {
    try {
      await setSalePay(s.id, pay);
      await ctx.reloadSales();
      toast.success(`${s.id}: ${payState(pay).label}`);
    } catch (e: any) {
      toast.error(e.message);
    }
  };

  const anular = async (s: Sale) => {
    const detalle = s.items.map((i) => i.qty + '× ' + i.name).join(', ');
    const reason = prompt(`Anular ${s.id} (${fmt(s.total)})\n${detalle}\n\nLos productos vuelven al inventario.\n\n¿Motivo de la anulación? (obligatorio)`);
    if (reason === null) return;
    if (reason.trim().length < 4) return toast.error('Escribe el motivo de la anulación');
    try {
      await voidSale(s.id, reason.trim());
      await ctx.reloadSales();
      toast.success(`${s.id} anulada · stock devuelto`);
    } catch (e: any) {
      toast.error('No se pudo anular: ' + e.message);
    }
  };

  return (
    <div className="space-y-4">
      <Card className="p-3 flex flex-wrap gap-2">
        <Input placeholder="Buscar factura o cliente…" value={q} onChange={(e) => setQ(e.target.value)} className="flex-1 min-w-[180px]" />
        <div className="inline-flex rounded-lg border border-[#e6e6e9] bg-[#f1f1f3] p-0.5 text-[12px]">
          {([['', 'Todos'], ['pendientes', `⏳ Pendientes${nPend ? ` (${nPend})` : ''}`], ['completadas', '✓ Completadas']] as const).map(([k, label]) => (
            <button key={k} type="button" onClick={() => setEf(k)} className={`rounded-md px-2.5 py-1.5 whitespace-nowrap ${ef === k ? 'bg-[#fff] font-semibold text-[#111] shadow-sm' : 'text-[#6b7280]'}`}>{label}</button>
          ))}
        </div>
        <Select value={pf} onChange={(e) => setPf(e.target.value)} className="!w-auto">
          <option value="">Todos los pagos</option>
          {PAY_STATES.map((p) => (
            <option key={p.key} value={p.key}>{p.label}</option>
          ))}
        </Select>
      </Card>
      {!isAdmin && <p className="text-[12px] text-[#6b7280]">Ves los documentos de hoy y ayer.</p>}
      <Card>
        <Table
          head={['N° Documento', 'Tipo', 'Fecha', 'Cliente', 'Total ($)', 'Tasa', 'Total Bs', '$ Real', 'Pago', '']}
          empty={list.length ? false : 'Sin documentos.'}
        >
          {list.map((s) => {
            const st = payState(s.pay);
            const canEdit = isAdmin || veDay(s.date) === todayVe();
            return (
              <tr key={s.id} className="cursor-pointer hover:bg-[#fafafa]" onClick={() => ctx.openInvoice(s.id)}>
                <td className="font-semibold whitespace-nowrap">{s.id} <SelfReviewBadge refId={s.id} /></td>
                <td>
                  <span className="rounded-md border border-[#e6e6e9] bg-[#f4f4f5] px-2 py-0.5 text-[11px] whitespace-nowrap">{docLabel(s.doc)}</span>
                  {s.doc === 'cotizacion' && s.pay !== 'cancelado' && (s.convertedTo
                    ? <span className="ml-1 rounded-md bg-[#dcfce7] px-2 py-0.5 text-[10px] font-semibold text-[#15803d] whitespace-nowrap">FACTURADO · {s.convertedTo}</span>
                    : <span className="ml-1 rounded-md bg-[#fef3c7] px-2 py-0.5 text-[10px] font-semibold text-[#b45309] whitespace-nowrap">PRESUPUESTO · por confirmar</span>)}
                </td>
                <td className="text-[12px] text-[#6b7280] whitespace-nowrap">{saleDateLabel(s.date)}</td>
                <td>{s.isShipping && <span title="Envío">🚚 </span>}{s.customer || 'Consumidor final'}</td>
                <td className="font-semibold">{fmt(s.total)}</td>
                <td className="text-[12px] text-[#b45309] whitespace-nowrap">{s.exchangeRate ? 'Bs ' + s.exchangeRate.toLocaleString('es-VE') : '—'}</td>
                <td className="font-semibold text-[#b45309] whitespace-nowrap">{s.exchangeRate ? 'Bs ' + Math.round(s.totalBs || s.total * s.exchangeRate).toLocaleString('es-VE') : '—'}</td>
                <td className="font-semibold text-[#15803d]">{s.realFactor ? fmt(s.totalReal || Math.round(s.total * s.realFactor * 100) / 100) : '—'}</td>
                <td><Chip color={st.color}>{st.label}</Chip></td>
                <td onClick={(e) => e.stopPropagation()}>
                  {s.pay === 'cancelado' ? (
                    <div className="text-[11px] text-[#dc2626] max-w-[220px]">
                      Anulada{s.voidInfo ? ` por ${s.voidInfo.user}` : ''}
                      {s.voidInfo && <div className="text-[#6b7280] whitespace-normal">Motivo: {s.voidInfo.reason}</div>}
                    </div>
                  ) : (
                    <div className="flex items-center gap-1">
                      {s.doc === 'cotizacion' && !s.convertedTo && (
                        <>
                          <Btn variant="ghost" className="!py-1 !px-2 !text-[11px] whitespace-nowrap" onClick={() => ctx.loadQuote(s)} title="Abrirlo en Nueva venta para cambiarlo o cobrarlo">✏️ Editar</Btn>
                          <Btn variant="ghost" className="!py-1 !px-2 !text-[11px]" onClick={() => descartar(s)} title="Descartar presupuesto">🗑</Btn>
                        </>
                      )}
                      {s.payMethod === 'credito' && <span className="text-[11px] text-[#2563eb] whitespace-nowrap">💳 crédito · Personal</span>}
                      {canEdit && s.payMethod !== 'credito' && (
                        <Select value={s.pay} onChange={(e) => changePay(s, e.target.value as PayState)} className="!w-auto !py-1 !px-2 !text-[12px]">
                          {PAY_STATES.filter((p) => p.key !== 'cancelado' && (isAdmin || p.key !== 'reembolsado' || s.pay === 'reembolsado')).map((p) => (
                            <option key={p.key} value={p.key}>{p.label}</option>
                          ))}
                        </Select>
                      )}
                      {isAdmin && s.doc !== 'cotizacion' && (
                        <Btn variant="danger" className="!py-1 !px-2 !text-[11px] whitespace-nowrap" onClick={() => anular(s)} title="Anular venta">🚫 Anular</Btn>
                      )}
                    </div>
                  )}
                </td>
              </tr>
            );
          })}
        </Table>
      </Card>
    </div>
  );
}
