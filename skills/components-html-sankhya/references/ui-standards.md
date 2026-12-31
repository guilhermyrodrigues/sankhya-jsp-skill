# Padrão visual, CDNs e componentes de tela

Vale para os dois padrões (Gadget e Standalone). Os templates em `assets/` já usam tudo isto.

---

## 1. Paleta

Neutra e fácil de trocar: defina as cores da identidade da sua empresa nas variáveis.

```css
:root {
    --cor-primaria: #1F6FEB;
    --cor-primaria-escura: #174EA6;
    --cor-primaria-clara: #E8F0FE;
    --cor-fundo: #f6f8fa;
    --cor-card: #ffffff;
    --cor-texto: #24292f;
}
```

Use as classes do Bootstrap (`text-primary`, `btn-primary`, `border-success`...) para estados e
reserve as variáveis para cabeçalhos, tabelas e gráficos. Para gráficos, resolva a variável antes
(seção 7).

---

## 2. CDNs

Ordem no `<head>`: CSS → JS → `<snk:load/>` → `<style>` → `<snk:query>` (A5).

```html
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@300;400;600;700&amp;display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.min.css" rel="stylesheet">
<link href="https://cdn.datatables.net/1.13.8/css/dataTables.bootstrap5.min.css" rel="stylesheet">

<script src="https://code.jquery.com/jquery-3.7.1.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
<script src="https://cdn.datatables.net/1.13.8/js/jquery.dataTables.min.js"></script>
<script src="https://cdn.datatables.net/1.13.8/js/dataTables.bootstrap5.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/echarts@5.5.1/dist/echarts.min.js"></script>
<script src="https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js"></script>
```

- **SheetJS (xlsx):** use o CDN oficial `cdn.sheetjs.com`. O pacote `xlsx` do npm (0.18.5) está sem
  manutenção e tem vulnerabilidades conhecidas — não use `cdn.jsdelivr.net/npm/xlsx@...`.
- Ícones: Bootstrap Icons. Font Awesome é opcional; não carregue os dois sem necessidade.
- Inclua só as bibliotecas usadas pela tela.
- Fixe versões (nada de `@latest`).

---

## 3. CSS base

```css
body { font-family: 'Inter', sans-serif; background-color: var(--cor-fundo); color: var(--cor-texto); }
.dashboard-card { background: var(--cor-card); border-radius: 12px; border: none;
    box-shadow: 0 4px 15px rgba(0,0,0,0.05); height: 100%; }
.card-header-custom { padding: 12px 16px; font-weight: 700; color: var(--cor-primaria-escura);
    font-size: 1.1rem; border-bottom: 2px solid var(--cor-primaria-clara);
    display: flex; justify-content: space-between; align-items: center; }
table.dataTable thead th { background-color: var(--cor-primaria) !important; color: #fff !important;
    border-bottom: none; font-size: 0.85rem; }
```

CSS do dropdown de filtros e do overlay: `assets/filter-panel-template.jsp` e
`pitfalls-and-architecture.md` §3.

---

## 4. Painel de filtros

Template completo (HTML + CSS + JS): `assets/filter-panel-template.jsp`. Adapte labels, IDs,
quantidade de campos e larguras; mantenha classes e estrutura.

| Dado | Tipo de campo | Largura sugerida |
|---|---|---|
| Mês de referência (`MES_REF`) | TIPO 1 — `input type="month"` + botão aplicar | `col-md-3` |
| Período (`DTINI`/`DTFIM`) | TIPO 2 — duas datas + botão aplicar | `col-md-4` |
| Empresa (filtro principal) | TIPO 3 — dropdown com checkboxes + Todas/Limpar | `col-md-4` a `col-md-5` |
| CR, vendedor, tipo... | TIPO 4 — dropdown com checkboxes | `col-md-3` a `col-md-4` |
| Busca livre | TIPO 5 — texto com `debounce` | `col-md-3` a `col-md-4` |

- A soma das colunas por linha fecha em 12; filtros demais quebram em linhas no mesmo `.row`.
- Opções dos dropdowns vêm de query já filtrada por permissão (ou derivadas dos próprios dados).
- Itens criados com `createElement`/`textContent` (nunca `innerHTML` com o rótulo).
- Eventos por listener (`change` no container, `data-selecionar` nos links), sem `onclick` com texto.
- `<form>` só sem submit real (`onsubmit="return false"`) — A11.

---

## 5. Fonte única de dados filtrada

Todos os elementos da tela leem **a mesma** lista filtrada:

```javascript
var dadosFiltrados = [];
function renderizarTudo() {
    dadosFiltrados = filtrar();          /* lê todos os filtros da página */
    renderizarKpis(dadosFiltrados);
    renderizarGraficos(dadosFiltrados);
    renderizarTabela(dadosFiltrados);    /* o Excel também usa dadosFiltrados */
}
```

Não filtre só a tabela com `table.search()` isolado: KPIs, gráficos e Excel ficam mostrando outro
conjunto de dados e o usuário perde a confiança na tela.

---

## 6. DataTables

Alimente com os dados (não com HTML gerado no servidor) e escape texto. Com `language.url` a
inicialização é assíncrona: passe a primeira carga em `data` e use `clear().rows.add()` só nas
próximas.

```javascript
tabela = $('#tabela').DataTable({
    language: { url: 'https://cdn.datatables.net/plug-ins/1.13.8/i18n/pt-BR.json' },
    data: dadosFiltrados,
    searching: false,                    /* a busca é a do painel, na fonte única */
    pageLength: 10,
    lengthMenu: [10, 25, 50, 100],
    order: [[2, 'desc']],
    columns: [
        { data: 'nomeEmp', render: $.fn.dataTable.render.text() },
        { data: 'dtneg', render: function (v, tipo) { return tipo === 'display' ? formatarDataBR(v) : v; } },
        { data: 'valor', className: 'text-end',
          render: function (v, tipo) { return tipo === 'display' ? formatarMoeda(v) : v; } }
    ]
});

/* nas próximas atualizações */
tabela.clear().rows.add(dadosFiltrados).draw();
```

- Ordenação/filtro pelo valor bruto (ISO, número) e exibição formatada (`tipo === 'display'`).
- Colunas com HTML (botões, badges): monte com `escapeHtml` e `data-*`.
- Tabela criada em aba/collapse oculto: `columns.adjust()` ao exibir
  (`standalone-app-architecture.md` §7).

---

## 7. ECharts

```javascript
var graficos = {};
function obterGrafico(id) {
    if (graficos[id] && !graficos[id].isDisposed()) return graficos[id];
    var el = document.getElementById(id);
    var chart = echarts.init(el);
    if (window.ResizeObserver) {
        new ResizeObserver(function () { if (el.clientWidth && !chart.isDisposed()) chart.resize(); }).observe(el);
    }
    graficos[id] = chart;
    return chart;
}

function corCss(nomeVar, padrao) {
    var v = getComputedStyle(document.documentElement).getPropertyValue(nomeVar).trim();
    return v || padrao;
}

obterGrafico('chartEmpresas').setOption({
    color: [corCss('--cor-primaria', '#1F6FEB')],
    tooltip: { trigger: 'axis',
        formatter: function (p) { return escapeHtml(p[0].name) + '<br>' + escapeHtml(formatarMoeda(p[0].value)); } },
    grid: { left: '3%', right: '4%', bottom: muitas ? 60 : '3%', containLabel: true },
    xAxis: { type: 'category', data: nomes },
    yAxis: { type: 'value' },
    dataZoom: muitas ? [{ type: 'slider', startValue: 0, endValue: 14 }, { type: 'inside' }] : [],
    series: [{ type: 'bar', data: valores }]
}, true);
```

- **Uma instância por elemento**, reaproveitada (`echarts.init` repetido no mesmo div vaza memória
  e duplica eventos). Se reconfigurar eventos, `chart.off('click')` antes de `chart.on`.
- **`ResizeObserver`** no elemento: gráfico criado oculto (aba, collapse) nasce com ~100px de
  largura e não se corrige sozinho só com `window.resize`.
- **Cores resolvidas antes:** o canvas não entende `var(--x)`; use `getComputedStyle`.
- **`setOption(opcao, true)`** ao redesenhar com outro filtro: sem o `true`, séries/categorias antigas
  se misturam com as novas.
- **Muitas categorias:** `dataZoom` (slider + inside) ou top N + "Outros".
- **Tooltip/label com `formatter` em função:** o retorno é HTML — escape nomes com `escapeHtml`.

---

## 8. Exportação para Excel

Gere a planilha **a partir dos dados** (a fonte filtrada), não do HTML da tabela: números saem como
números (somáveis no Excel), datas como datas e não há risco de levar HTML para a célula.

```javascript
function exportarExcel() {
    var linhas = [['Empresa', 'Nota', 'Data', 'Parceiro', 'Valor']];
    dadosFiltrados.forEach(function (d) {
        linhas.push([d.nomeEmp, d.numnota, d.dtneg ? new Date(d.dtneg + 'T00:00:00') : '', d.nomeParc, d.valor]);
    });
    var ws = XLSX.utils.aoa_to_sheet(linhas, { cellDates: true });
    ws['!cols'] = [{ wch: 30 }, { wch: 12 }, { wch: 12 }, { wch: 40 }, { wch: 16 }];
    var wb = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(wb, ws, 'Dados');
    XLSX.writeFile(wb, 'Relatorio_' + new Date().toISOString().slice(0, 10) + '.xlsx');
}
```

---

## 9. KPIs

```html
<div class="row g-4 mb-4">
    <div class="col-md-3">
        <div class="dashboard-card p-3 border-start border-primary border-5">
            <span class="text-muted fw-bold small text-uppercase"><i class="bi bi-receipt me-1"></i> Notas</span>
            <div class="fs-4 fw-bold text-primary mt-1" id="kpiQtd">0</div>
        </div>
    </div>
</div>
```

Atualize com `textContent`, sempre a partir de `dadosFiltrados`.

---

## 10. Utilitários JS

```javascript
function escapeHtml(v) {
    return String(v == null ? '' : v)
        .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}
function formatarNumero(v) {
    return new Intl.NumberFormat('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(v || 0);
}
function formatarMoeda(v) {
    return new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(v || 0);
}
function formatarDataBR(iso) {
    if (!iso) return '';
    var p = iso.split('-');
    return p[2] + '/' + p[1] + '/' + p[0];
}
function debounce(fn, ms) {
    var t = null;
    return function () { var ctx = this, a = arguments; clearTimeout(t); t = setTimeout(function () { fn.apply(ctx, a); }, ms); };
}
```

Em JSP, prefira concatenação a template literals (A6).
