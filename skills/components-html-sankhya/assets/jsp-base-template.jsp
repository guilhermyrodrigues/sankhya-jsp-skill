<%@ page language="java" contentType="text/html; charset=ISO-8859-1" pageEncoding="UTF-8" isELIgnored="false" %>
<%@ taglib uri="http://java.sun.com/jstl/core_rt" prefix="c" %>
<%@ taglib prefix="fn" uri="http://java.sun.com/jsp/jstl/functions" %>
<%@ taglib prefix="snk" uri="/WEB-INF/tld/sankhyaUtil.tld" %>
<%--
  ============================================================================
  TEMPLATE BASE - Componente HTML5 (Gadget/Dashboard) para o Sankhya Workspace

  Referencia de "filtros 100% na pagina": periodo, empresas e busca ficam no
  painel HTML; nenhum filtro depende da aba de parametros nativa do Sankhya.

  Exemplo: notas de venda confirmadas (TGFCAB) no periodo, por empresa.
  Troque o SQL, as colunas e os rotulos pelo caso real.

  Antes de personalizar, leia:
    references/security.md        (identidade, permissao, escape)
    references/jsp-patterns.md    (parametros, snk:query, recarga)
    references/ui-standards.md    (CDNs, filtros, ECharts, DataTables, Excel)

  Regras que este arquivo ja cumpre (mantenha):
    - usuario SEMPRE da sessao; -1 = nao identificado; 0 = SUP (usuario valido)
    - todo parametro que entra no SQL do snk:query e validado no scriptlet
    - strings para o JavaScript passam pelo helper js: '${js[row.CAMPO]}'
    - nada de comentario dentro do SQL (o Sankhya remove comentarios)
    - nada de template literal JS (o EL do JSP avalia o cifrao-chave no servidor)
    - uma unica fonte filtrada alimenta KPIs, grafico, tabela e Excel
    - fonte deste arquivo somente com caracteres Latin-1
  ============================================================================
--%>
<%!
    /* Data no formato AAAA-MM-DD e valida no calendario; senao devolve o padrao. */
    private static String dataOuPadrao(String valor, String padrao) {
        if (valor == null || !valor.matches("^[12][0-9]{3}-[01][0-9]-[0-3][0-9]$")) return padrao;
        try {
            java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd");
            f.setLenient(false);
            f.parse(valor);
            return valor;
        } catch (java.text.ParseException e) {
            return padrao;
        }
    }

    /* Escape para texto dentro de string JavaScript (aspas simples ou duplas).
       Barra invertida vira barra dupla; aspas, controles, nao-ASCII (inclui
       U+2028/U+2029) e os sinais menor, maior e e-comercial viram escape
       unicode do JavaScript (barra + u + 4 hexadecimais). A saida e ASCII puro:
       nao quebra o script, nao fecha a tag script e nao sofre com o ISO-8859-1
       da pagina. */
    public static String escapeJs(Object valor) {
        if (valor == null) return "";
        String s = valor.toString();
        StringBuilder sb = new StringBuilder(s.length() + 16);
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == '\\') {
                sb.append('\\').append('\\');
            } else if (c < 0x20 || c > 0x7E || c == '\'' || c == '"' || c == '<' || c == '>' || c == '&') {
                String h = Integer.toHexString(c);
                sb.append('\\').append('u');
                for (int k = h.length(); k < 4; k++) sb.append('0');
                sb.append(h);
            } else {
                sb.append(c);
            }
        }
        return sb.toString();
    }
%>
<%
    /* ---------------- IDENTIDADE ----------------
       Somente da sessao autenticada. Nunca de parametro da URL/POST: qualquer
       um trocaria o numero e veria dados de outro usuario.
       -1 = nao identificado (nao enxerga nada). Nunca usar 0 como fallback:
       0 e o SUP, que enxerga tudo. */
    String codUsuLogado = "-1";
    Object usuarioLogadoObj = session.getAttribute("usuarioLogado");
    if (usuarioLogadoObj != null) {
        try {
            java.lang.reflect.Method metodoId = usuarioLogadoObj.getClass().getMethod("getUserID");
            metodoId.setAccessible(true);
            Object id = metodoId.invoke(usuarioLogadoObj);
            String texto = id == null ? "" : id.toString().trim();
            if (texto.matches("^[0-9]{1,10}$")) codUsuLogado = texto;
        } catch (Exception e) {
            codUsuLogado = "-1";
        }
    }
    pageContext.setAttribute("codUsuLogado", codUsuLogado);
    pageContext.setAttribute("usuarioIdentificado", Boolean.valueOf(!"-1".equals(codUsuLogado)));

    /* ---------------- PARAMETROS ----------------
       O snk:query interpola texto: tudo que entra no SQL e validado aqui.
       Valor invalido cai no padrao (calculado, nunca uma data fixa). */
    java.text.SimpleDateFormat fmtIso = new java.text.SimpleDateFormat("yyyy-MM-dd");
    java.util.Calendar cal = java.util.Calendar.getInstance();
    String dtFimPadrao = fmtIso.format(cal.getTime());
    cal.set(java.util.Calendar.DAY_OF_MONTH, 1);
    String dtIniPadrao = fmtIso.format(cal.getTime());

    String dtIni = dataOuPadrao(request.getParameter("DTINI"), dtIniPadrao);
    String dtFim = dataOuPadrao(request.getParameter("DTFIM"), dtFimPadrao);
    if (dtIni.compareTo(dtFim) > 0) { dtIni = dtIniPadrao; dtFim = dtFimPadrao; }
    pageContext.setAttribute("dtIni", dtIni);
    pageContext.setAttribute("dtFim", dtFim);

    /* Helper de EL para strings JavaScript. Uso: '${js[row.CAMPO]}' */
    pageContext.setAttribute("js", new java.util.AbstractMap<Object, Object>() {
        public Object get(Object valor) { return escapeJs(valor); }
        public java.util.Set<java.util.Map.Entry<Object, Object>> entrySet() {
            return java.util.Collections.emptySet();
        }
    });
%>
<!DOCTYPE html>
<html lang="pt-BR">
<head>
    <meta charset="ISO-8859-1">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>[PLACEHOLDER: Titulo do Componente]</title>

    <%-- 1. CDNs de CSS --%>
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@300;400;600;700&amp;display=swap" rel="stylesheet">
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
    <link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.min.css" rel="stylesheet">
    <link href="https://cdn.datatables.net/1.13.8/css/dataTables.bootstrap5.min.css" rel="stylesheet">

    <%-- 2. CDNs de JS --%>
    <script src="https://code.jquery.com/jquery-3.7.1.min.js"></script>
    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
    <script src="https://cdn.datatables.net/1.13.8/js/jquery.dataTables.min.js"></script>
    <script src="https://cdn.datatables.net/1.13.8/js/dataTables.bootstrap5.min.js"></script>
    <script src="https://cdn.jsdelivr.net/npm/echarts@5.5.1/dist/echarts.min.js"></script>
    <script src="https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js"></script>

    <%-- 3. Integracao com o Workspace: depois dos CDNs, antes do style e das queries --%>
    <snk:load/>

    <%-- 4. CSS customizado --%>
    <style>
        :root {
            --cor-primaria: #1F6FEB;
            --cor-primaria-escura: #174EA6;
            --cor-primaria-clara: #E8F0FE;
            --cor-fundo: #f6f8fa;
            --cor-card: #ffffff;
            --cor-texto: #24292f;
        }
        body { font-family: 'Inter', sans-serif; background-color: var(--cor-fundo); color: var(--cor-texto); }
        .dashboard-card { background: var(--cor-card); border-radius: 12px; border: none; box-shadow: 0 4px 15px rgba(0,0,0,0.05); height: 100%; }
        .card-header-custom { padding: 12px 16px; font-weight: 700; color: var(--cor-primaria-escura); font-size: 1.1rem; border-bottom: 2px solid var(--cor-primaria-clara); display: flex; justify-content: space-between; align-items: center; }
        .dropdown-menu-custom { max-height: 250px; overflow-y: auto; width: 100%; padding: 0.5rem; }
        .dropdown-item-text { display: flex; align-items: center; gap: 8px; padding: 4px 8px; cursor: pointer; font-size: 0.8rem; }
        .dropdown-item-text:hover { background-color: #f6f8fa; border-radius: 4px; }
        table.dataTable thead th { background-color: var(--cor-primaria) !important; color: #fff !important; border-bottom: none; font-size: 0.85rem; }
        #loadingOverlay { display: none; position: fixed; inset: 0; background: rgba(255,255,255,0.8); z-index: 9999; align-items: center; justify-content: center; flex-direction: column; gap: 12px; }
        #loadingOverlay.ativo { display: flex; }
    </style>

    <%-- 5. Queries. Sem comentarios dentro do SQL: o Sankhya os remove (hints
         nao funcionam) e um comentario mal fechado quebra a query.
         PERMISSAO: substitua a linha com SUA_TABELA_PERMISSAO pela regra da sua
         empresa (ver references/security.md). De proposito, o template nao roda
         enquanto isso nao for feito. A regra usa o usuario da SESSAO. --%>
    <snk:query var="qNotas">
        SELECT CAB.NUNOTA,
               NVL(CAB.NUMNOTA, 0) AS NUMNOTA,
               CAB.CODEMP,
               NVL(EMP.RAZAOABREV, ' ') AS NOMEEMP,
               NVL(CAB.CODPARC, 0) AS CODPARC,
               NVL(PAR.NOMEPARC, ' ') AS NOMEPARC,
               TO_CHAR(CAB.DTNEG, 'YYYY-MM-DD') AS DTNEG_ISO,
               NVL(CAB.VLRNOTA, 0) AS VLRNOTA
          FROM TGFCAB CAB
          JOIN TSIEMP EMP ON EMP.CODEMP = CAB.CODEMP
          LEFT JOIN TGFPAR PAR ON PAR.CODPARC = CAB.CODPARC
         WHERE CAB.TIPMOV = 'V'
           AND CAB.STATUSNOTA = 'L'
           AND CAB.DTNEG >= TO_DATE('${dtIni}', 'YYYY-MM-DD')
           AND CAB.DTNEG < TO_DATE('${dtFim}', 'YYYY-MM-DD') + 1
           AND CAB.CODEMP IN (SELECT P.CODEMP FROM <SUA_TABELA_PERMISSAO> P WHERE P.CODUSU = ${codUsuLogado})
         ORDER BY CAB.DTNEG DESC, CAB.NUNOTA DESC
    </snk:query>
</head>
<body class="p-3">

    <div id="loadingOverlay" role="status" aria-live="polite">
        <div class="spinner-border text-primary" style="width:3rem;height:3rem;"></div>
        <span class="fw-bold text-secondary">Carregando dados...</span>
    </div>

    <c:if test="${!usuarioIdentificado}">
        <div class="alert alert-warning">
            <i class="bi bi-exclamation-triangle me-1"></i>
            Usu&aacute;rio n&atilde;o identificado. Feche e abra o componente novamente no Workspace.
        </div>
    </c:if>

    <%-- ================= PAINEL DE FILTROS (padrao de assets/filter-panel-template.jsp) ================= --%>
    <div class="dashboard-card p-3 mb-4">
        <div class="d-flex justify-content-between align-items-center mb-2">
            <h6 class="text-secondary fw-bold mb-0"><i class="bi bi-funnel"></i> Filtros de Pesquisa</h6>
            <button class="btn btn-sm btn-outline-secondary" type="button"
                    data-bs-toggle="collapse" data-bs-target="#areaFiltros" aria-expanded="true">
                <i class="bi bi-arrows-collapse"></i> Ocultar / Mostrar
            </button>
        </div>
        <div class="collapse show" id="areaFiltros">
            <div class="row g-3 align-items-end border-top pt-3 mt-1">

                <div class="col-md-4">
                    <label class="form-label text-muted fw-bold small text-uppercase" for="dtIni">Per&iacute;odo</label>
                    <div class="input-group">
                        <input type="date" id="dtIni" class="form-control form-control-sm" value="${fn:escapeXml(dtIni)}">
                        <span class="input-group-text py-0">a</span>
                        <input type="date" id="dtFim" class="form-control form-control-sm" value="${fn:escapeXml(dtFim)}">
                        <button class="btn btn-primary btn-sm shadow-sm" type="button" id="btnAplicarPeriodo" title="Aplicar per&iacute;odo">
                            <i class="bi bi-arrow-repeat"></i>
                        </button>
                    </div>
                </div>

                <div class="col-md-4">
                    <div class="d-flex justify-content-between align-items-end mb-1">
                        <label class="form-label text-muted fw-bold small text-uppercase mb-0">Empresas</label>
                        <div>
                            <a href="#" class="text-decoration-none small fw-bold me-2" data-selecionar="ulEmpresas" data-marcar="1">Todas</a>
                            <a href="#" class="text-decoration-none small text-secondary fw-bold" data-selecionar="ulEmpresas" data-marcar="0">Limpar</a>
                        </div>
                    </div>
                    <div class="dropdown" id="listEmp">
                        <button type="button" class="btn btn-outline-secondary btn-sm dropdown-toggle w-100 text-start bg-light anchor"
                                data-bs-toggle="dropdown" data-bs-auto-close="outside">Selecionar...</button>
                        <div class="dropdown-menu dropdown-menu-custom shadow" id="ulEmpresas"></div>
                    </div>
                </div>

                <div class="col-md-4">
                    <label class="form-label text-muted fw-bold small text-uppercase" for="buscaRapida">Pesquisa</label>
                    <div class="input-group">
                        <span class="input-group-text bg-light py-0"><i class="bi bi-search"></i></span>
                        <input type="text" id="buscaRapida" class="form-control form-control-sm" placeholder="Parceiro, n&uacute;mero da nota...">
                    </div>
                </div>

            </div>
        </div>
    </div>

    <%-- ================= KPIs ================= --%>
    <div class="row g-4 mb-4">
        <div class="col-md-4">
            <div class="dashboard-card p-3 border-start border-primary border-5">
                <span class="text-muted fw-bold small text-uppercase"><i class="bi bi-receipt me-1"></i> Notas</span>
                <div class="fs-4 fw-bold text-primary mt-1" id="kpiQtd">0</div>
            </div>
        </div>
        <div class="col-md-4">
            <div class="dashboard-card p-3 border-start border-success border-5">
                <span class="text-muted fw-bold small text-uppercase"><i class="bi bi-cash-coin me-1"></i> Valor total</span>
                <div class="fs-4 fw-bold text-success mt-1" id="kpiValor">0</div>
            </div>
        </div>
        <div class="col-md-4">
            <div class="dashboard-card p-3 border-start border-secondary border-5">
                <span class="text-muted fw-bold small text-uppercase"><i class="bi bi-calculator me-1"></i> Ticket m&eacute;dio</span>
                <div class="fs-4 fw-bold text-secondary mt-1" id="kpiTicket">0</div>
            </div>
        </div>
    </div>

    <%-- ================= GRAFICO ================= --%>
    <div class="row g-4 mb-4">
        <div class="col-12">
            <div class="dashboard-card p-3">
                <div class="card-header-custom"><span>Valor por empresa</span></div>
                <div id="chartEmpresas" style="height: 360px;"></div>
            </div>
        </div>
    </div>

    <%-- ================= TABELA ================= --%>
    <div class="dashboard-card p-3">
        <div class="card-header-custom mb-3 border-0">
            <span>Detalhamento</span>
            <button type="button" class="btn btn-success btn-sm" id="btnExcel" title="Exportar para Excel">
                <i class="bi bi-file-earmark-excel"></i>
            </button>
        </div>
        <table id="tabelaNotas" class="table table-sm table-striped table-hover w-100">
            <thead>
                <tr>
                    <th>Empresa</th>
                    <th>N&ordm; nota</th>
                    <th>Data</th>
                    <th>Parceiro</th>
                    <th class="text-end">Valor</th>
                </tr>
            </thead>
            <tbody></tbody>
        </table>
    </div>

<script>
    /* ---------- Dados do servidor (volume pequeno/medio; ver Armadilha 1) ---------- */
    var DADOS = [
        <c:forEach var="row" items="${qNotas.rows}" varStatus="st">
        { nunota: ${empty row.NUNOTA ? 0 : row.NUNOTA}, numnota: ${empty row.NUMNOTA ? 0 : row.NUMNOTA},
          codemp: ${empty row.CODEMP ? 0 : row.CODEMP}, nomeEmp: '${js[row.NOMEEMP]}',
          codparc: ${empty row.CODPARC ? 0 : row.CODPARC}, nomeParc: '${js[row.NOMEPARC]}',
          dtneg: '${js[row.DTNEG_ISO]}', valor: ${empty row.VLRNOTA ? 0 : row.VLRNOTA} }<c:if test="${!st.last}">,</c:if>
        </c:forEach>
    ];
    var PERIODO = { ini: '${js[dtIni]}', fim: '${js[dtFim]}' };

    /* ---------- Utilitarios ---------- */
    function escapeHtml(v) {
        return String(v == null ? '' : v)
            .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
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
        return function () {
            var ctx = this, args = arguments;
            clearTimeout(t);
            t = setTimeout(function () { fn.apply(ctx, args); }, ms);
        };
    }
    function corCss(nomeVar, padrao) {
        /* canvas do ECharts nao entende var(--x): resolve o valor antes */
        var v = getComputedStyle(document.documentElement).getPropertyValue(nomeVar).trim();
        return v || padrao;
    }
    function mostrarCarregando() { document.getElementById('loadingOverlay').classList.add('ativo'); }
    function abrirTela(resourceId, params) {
        if (typeof openApp !== 'function') {
            console.warn('openApp indisponivel fora do Sankhya Workspace.');
            return;
        }
        try { openApp(resourceId, params); } catch (e) { console.warn('Falha ao abrir tela.', e); }
    }

    /* ---------- Filtro de empresas (dropdown com checkboxes) ---------- */
    var EMPRESAS = (function () {
        var mapa = {};
        DADOS.forEach(function (d) { mapa[d.codemp] = d.nomeEmp; });
        return Object.keys(mapa).map(function (k) { return { id: Number(k), label: k + ' - ' + mapa[k] }; })
            .sort(function (a, b) { return a.id - b.id; });
    })();

    function montarDropdown(containerId, itens) {
        var container = document.getElementById(containerId);
        container.innerHTML = '';
        itens.forEach(function (item) {
            var label = document.createElement('label');
            label.className = 'dropdown-item-text';
            var cb = document.createElement('input');
            cb.type = 'checkbox';
            cb.className = 'form-check-input mt-0 me-2';
            cb.value = String(item.id);
            cb.checked = true;
            label.appendChild(cb);
            label.appendChild(document.createTextNode(' ' + item.label));
            container.appendChild(label);
        });
    }
    function getChecked(containerId, comoNumero) {
        var arr = [];
        document.querySelectorAll('#' + containerId + ' input:checked').forEach(function (cb) {
            arr.push(comoNumero ? Number(cb.value) : cb.value);
        });
        return arr;
    }
    function updateLabel(divId, sel, total) {
        var anchor = document.querySelector('#' + divId + ' .anchor');
        if (!anchor) return;
        if (sel === total && total > 0) anchor.textContent = 'Todas (' + total + ')';
        else if (sel === 0) anchor.textContent = 'Nenhuma';
        else anchor.textContent = sel + ' selecionada(s)';
    }

    /* ---------- Fonte unica filtrada: alimenta KPIs, grafico, tabela e Excel ---------- */
    var dadosFiltrados = [];

    function filtrar() {
        var empresas = getChecked('ulEmpresas', true);
        var termo = document.getElementById('buscaRapida').value.trim().toLowerCase();
        updateLabel('listEmp', empresas.length, EMPRESAS.length);
        return DADOS.filter(function (d) {
            if (empresas.indexOf(d.codemp) < 0) return false;
            if (!termo) return true;
            return d.nomeParc.toLowerCase().indexOf(termo) >= 0 || String(d.numnota).indexOf(termo) >= 0;
        });
    }

    function renderizarTudo() {
        dadosFiltrados = filtrar();
        renderizarKpis(dadosFiltrados);
        renderizarGrafico(dadosFiltrados);
        renderizarTabela(dadosFiltrados);
    }

    function renderizarKpis(dados) {
        var total = dados.reduce(function (acc, d) { return acc + d.valor; }, 0);
        document.getElementById('kpiQtd').textContent = dados.length.toLocaleString('pt-BR');
        document.getElementById('kpiValor').textContent = formatarMoeda(total);
        document.getElementById('kpiTicket').textContent = formatarMoeda(dados.length ? total / dados.length : 0);
    }

    /* ---------- Grafico: uma instancia por elemento + ResizeObserver ---------- */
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

    function renderizarGrafico(dados) {
        var porEmpresa = {};
        dados.forEach(function (d) {
            var chave = d.codemp + ' - ' + d.nomeEmp;
            porEmpresa[chave] = (porEmpresa[chave] || 0) + d.valor;
        });
        var nomes = Object.keys(porEmpresa).sort(function (a, b) { return porEmpresa[b] - porEmpresa[a]; });
        var valores = nomes.map(function (n) { return Math.round(porEmpresa[n] * 100) / 100; });
        var muitas = nomes.length > 15;

        obterGrafico('chartEmpresas').setOption({
            color: [corCss('--cor-primaria', '#1F6FEB')],
            tooltip: {
                trigger: 'axis',
                formatter: function (p) { return escapeHtml(p[0].name) + '<br>' + escapeHtml(formatarMoeda(p[0].value)); }
            },
            grid: { left: '3%', right: '4%', bottom: muitas ? 60 : '3%', containLabel: true },
            xAxis: { type: 'category', data: nomes, axisLabel: { interval: 0, rotate: nomes.length > 6 ? 30 : 0 } },
            yAxis: { type: 'value' },
            dataZoom: muitas ? [{ type: 'slider', startValue: 0, endValue: 14 }, { type: 'inside' }] : [],
            series: [{ type: 'bar', data: valores, itemStyle: { borderRadius: [6, 6, 0, 0] } }]
        }, true);
    }

    /* ---------- Tabela: DataTables recebe dados, texto sempre escapado ---------- */
    var tabela = null;
    function renderizarTabela(dados) {
        if (tabela) {
            tabela.clear().rows.add(dados).draw();
            return;
        }
        /* Primeira carga entra no proprio init: com language.url o init e assincrono. */
        tabela = $('#tabelaNotas').DataTable({
            language: { url: 'https://cdn.datatables.net/plug-ins/1.13.8/i18n/pt-BR.json' },
            data: dados,
            searching: false,
            pageLength: 10,
            lengthMenu: [10, 25, 50, 100],
            order: [[2, 'desc']],
            columns: [
                { data: 'nomeEmp', render: $.fn.dataTable.render.text() },
                { data: 'numnota' },
                { data: 'dtneg', render: function (v, tipo) { return tipo === 'display' ? formatarDataBR(v) : v; } },
                { data: null, render: function (v, tipo, row) {
                    if (tipo !== 'display') return row.nomeParc;
                    return '<button type="button" class="btn btn-link btn-sm p-0 text-start" data-acao="abrir-parceiro" data-codparc="'
                        + Number(row.codparc) + '">' + escapeHtml(row.nomeParc) + '</button>';
                } },
                { data: 'valor', className: 'text-end', render: function (v, tipo) { return tipo === 'display' ? formatarMoeda(v) : v; } }
            ]
        });
    }

    /* ---------- Excel gerado dos dados (numeros como numeros) ---------- */
    function exportarExcel() {
        var linhas = [['Empresa', 'Nota', 'Data', 'Parceiro', 'Valor']];
        dadosFiltrados.forEach(function (d) {
            linhas.push([d.codemp + ' - ' + d.nomeEmp, d.numnota, d.dtneg ? new Date(d.dtneg + 'T00:00:00') : '', d.nomeParc, d.valor]);
        });
        var ws = XLSX.utils.aoa_to_sheet(linhas, { cellDates: true });
        ws['!cols'] = [{ wch: 30 }, { wch: 12 }, { wch: 12 }, { wch: 40 }, { wch: 16 }];
        var wb = XLSX.utils.book_new();
        XLSX.utils.book_append_sheet(wb, ws, 'Dados');
        XLSX.writeFile(wb, 'Notas_' + PERIODO.ini + '_a_' + PERIODO.fim + '.xlsx');
    }

    /* ---------- Recarga por periodo: preserva a URL do Workspace (href) ---------- */
    function carregarPorData() {
        var d1 = document.getElementById('dtIni').value;
        var d2 = document.getElementById('dtFim').value;
        if (!d1 || !d2) return;
        if (d1 > d2) { alert('A data inicial deve ser menor ou igual a final.'); return; }
        var url = new URL(window.location.href);
        url.searchParams.set('DTINI', d1);
        url.searchParams.set('DTFIM', d2);
        mostrarCarregando();
        window.location.href = url.toString();
    }

    /* ---------- Eventos (listeners delegados, nada de onclick com texto) ---------- */
    document.addEventListener('DOMContentLoaded', function () {
        montarDropdown('ulEmpresas', EMPRESAS);

        document.getElementById('ulEmpresas').addEventListener('change', renderizarTudo);
        document.getElementById('buscaRapida').addEventListener('input', debounce(renderizarTudo, 250));
        document.getElementById('btnAplicarPeriodo').addEventListener('click', carregarPorData);
        document.getElementById('btnExcel').addEventListener('click', exportarExcel);

        document.addEventListener('click', function (ev) {
            var sel = ev.target.closest('[data-selecionar]');
            if (sel) {
                ev.preventDefault();
                var marcar = sel.getAttribute('data-marcar') === '1';
                document.querySelectorAll('#' + sel.getAttribute('data-selecionar') + ' input').forEach(function (cb) { cb.checked = marcar; });
                renderizarTudo();
                return;
            }
            var btn = ev.target.closest('[data-acao="abrir-parceiro"]');
            if (btn) abrirTela('br.com.sankhya.core.cad.parceiros', { CODPARC: Number(btn.getAttribute('data-codparc')) });
        });

        renderizarTudo();
    });
</script>
</body>
</html>
