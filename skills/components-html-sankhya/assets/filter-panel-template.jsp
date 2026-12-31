<%--
=======================================================================
  TEMPLATE DO PAINEL DE FILTROS - padrao visual dos componentes

  Trechos para copiar para dentro do componente (nao e uma pagina completa).
  O exemplo completo, ja montado, esta em assets/jsp-base-template.jsp.

  REGRAS
  - Todos os filtros ficam na pagina (nada na aba de parametros nativa).
  - Adapte labels, IDs, quantidade de campos e larguras col-md-*.
  - Mantenha as classes e o CSS do dropdown.
  - Sem onclick="f('texto')": use data-* e listener delegado.
  - Sem template literal JS: o EL do JSP avalia o cifrao-chave no servidor.
  - Valores vindos do servidor em atributos HTML: fn:escapeXml (exige a
    taglib fn: http://java.sun.com/jsp/jstl/functions).
  - mesRef, dtIni e dtFim ja chegam validados do scriptlet
    (ver references/jsp-patterns.md).
=======================================================================
--%>


<%-- ===================================================================
     CSS - cole dentro do <style> do componente
     =================================================================== --%>
<style>
    .dropdown-menu-custom { max-height: 250px; overflow-y: auto; width: 100%; padding: 0.5rem; }
    .dropdown-item-text { display: flex; align-items: center; gap: 8px; padding: 4px 8px; cursor: pointer; font-size: 0.8rem; }
    .dropdown-item-text:hover { background-color: #f6f8fa; border-radius: 4px; }
</style>


<%-- ===================================================================
     HTML - cole no <body>, antes dos KPIs/graficos/tabelas
     =================================================================== --%>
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

            <%-- TIPO 1: mes/ano (recarrega a pagina com MES_REF) --%>
            <div class="col-md-3">
                <label class="form-label text-muted fw-bold small text-uppercase" for="mesRef">M&ecirc;s de refer&ecirc;ncia</label>
                <div class="input-group">
                    <input type="month" id="mesRef" class="form-control form-control-sm" value="${fn:escapeXml(mesRef)}">
                    <button class="btn btn-primary btn-sm shadow-sm" type="button" id="btnAplicarMes" title="Aplicar">
                        <i class="bi bi-arrow-repeat"></i>
                    </button>
                </div>
            </div>

            <%-- TIPO 2: intervalo de datas (recarrega a pagina com DTINI/DTFIM) --%>
            <div class="col-md-4">
                <label class="form-label text-muted fw-bold small text-uppercase" for="dtIni">Per&iacute;odo</label>
                <div class="input-group">
                    <input type="date" id="dtIni" class="form-control form-control-sm" value="${fn:escapeXml(dtIni)}">
                    <span class="input-group-text py-0">a</span>
                    <input type="date" id="dtFim" class="form-control form-control-sm" value="${fn:escapeXml(dtFim)}">
                    <button class="btn btn-primary btn-sm shadow-sm" type="button" id="btnAplicarPeriodo" title="Aplicar">
                        <i class="bi bi-arrow-repeat"></i>
                    </button>
                </div>
            </div>

            <%-- TIPO 3: dropdown com checkboxes + links Todas/Limpar (filtro principal, client-side) --%>
            <div class="col-md-5">
                <div class="d-flex justify-content-between align-items-end mb-1">
                    <label class="form-label text-muted fw-bold small text-uppercase mb-0">Empresas</label>
                    <div>
                        <a href="#" class="text-decoration-none small fw-bold me-2" data-selecionar="ulEmpresas" data-marcar="1">Todas</a>
                        <a href="#" class="text-decoration-none small text-secondary fw-bold" data-selecionar="ulEmpresas" data-marcar="0">Limpar</a>
                    </div>
                </div>
                <div class="dropdown" id="listEmp">
                    <button type="button"
                            class="btn btn-outline-secondary btn-sm dropdown-toggle w-100 text-start bg-light anchor"
                            data-bs-toggle="dropdown" data-bs-auto-close="outside">
                        Selecionar empresas
                    </button>
                    <div class="dropdown-menu dropdown-menu-custom shadow" id="ulEmpresas"></div>
                </div>
            </div>

            <%-- TIPO 4: dropdown sem links (filtros secundarios: CR, vendedor, tipo...) --%>
            <div class="col-md-4">
                <label class="form-label text-muted fw-bold small text-uppercase">Centro de resultado</label>
                <div class="dropdown" id="listCR">
                    <button type="button"
                            class="btn btn-outline-secondary btn-sm dropdown-toggle w-100 text-start bg-light anchor"
                            data-bs-toggle="dropdown" data-bs-auto-close="outside">
                        Selecionar...
                    </button>
                    <div class="dropdown-menu dropdown-menu-custom shadow" id="ulCR"></div>
                </div>
            </div>

            <%-- TIPO 5: busca textual (filtra a fonte unica, com debounce) --%>
            <div class="col-md-4">
                <label class="form-label text-muted fw-bold small text-uppercase" for="buscaRapida">Pesquisa</label>
                <div class="input-group">
                    <span class="input-group-text bg-light py-0"><i class="bi bi-search"></i></span>
                    <input type="text" id="buscaRapida" class="form-control form-control-sm" placeholder="Digite para buscar...">
                </div>
            </div>

        </div>
    </div>
</div>


<%-- ===================================================================
     JS - cole dentro do <script> do componente (no fim do <body>).
     Espera que o componente tenha renderizarTudo(), que le os filtros,
     filtra a fonte unica e redesenha KPIs, graficos e tabela.
     =================================================================== --%>
<script>
/* montarDropdown(containerId, itens)
   itens: [{ id, label }]. Usa createElement/textNode: o label nunca e
   interpretado como HTML. Todos comecam marcados. */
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
    updateLabel(container.parentNode.id, itens.length, itens.length);
}

/* getChecked(containerId, comoNumero): valores marcados.
   comoNumero=true para codigos numericos (CODEMP, CODCENCUS...). */
function getChecked(containerId, comoNumero) {
    var arr = [];
    document.querySelectorAll('#' + containerId + ' input:checked').forEach(function (cb) {
        arr.push(comoNumero ? Number(cb.value) : cb.value);
    });
    return arr;
}

/* updateLabel(divId, sel, total): texto do botao do dropdown. divId = id do div.dropdown */
function updateLabel(divId, sel, total) {
    var anchor = document.querySelector('#' + divId + ' .anchor');
    if (!anchor) return;
    if (sel === total && total > 0) anchor.textContent = 'Todas (' + total + ')';
    else if (sel === 0) anchor.textContent = 'Nenhuma';
    else anchor.textContent = sel + ' selecionada(s)';
}

function debounce(fn, ms) {
    var t = null;
    return function () {
        var ctx = this, args = arguments;
        clearTimeout(t);
        t = setTimeout(function () { fn.apply(ctx, args); }, ms);
    };
}

/* Recarga da pagina: sempre a partir de window.location.href (preserva os
   parametros que o Workspace coloca na URL). Nunca repassar usuario na URL. */
function recarregarCom(params) {
    var url = new URL(window.location.href);
    Object.keys(params).forEach(function (k) { url.searchParams.set(k, params[k]); });
    window.location.href = url.toString();
}

document.addEventListener('DOMContentLoaded', function () {
    document.getElementById('btnAplicarMes').addEventListener('click', function () {
        var mes = document.getElementById('mesRef').value;
        if (mes) recarregarCom({ MES_REF: mes });
    });
    document.getElementById('btnAplicarPeriodo').addEventListener('click', function () {
        var d1 = document.getElementById('dtIni').value;
        var d2 = document.getElementById('dtFim').value;
        if (d1 && d2 && d1 <= d2) recarregarCom({ DTINI: d1, DTFIM: d2 });
    });

    /* checkboxes: um listener por container (delegacao) */
    ['ulEmpresas', 'ulCR'].forEach(function (id) {
        document.getElementById(id).addEventListener('change', renderizarTudo);
    });

    /* links Todas/Limpar: data-selecionar = id do container, data-marcar = 1/0 */
    document.addEventListener('click', function (ev) {
        var link = ev.target.closest('[data-selecionar]');
        if (!link) return;
        ev.preventDefault();
        var marcar = link.getAttribute('data-marcar') === '1';
        document.querySelectorAll('#' + link.getAttribute('data-selecionar') + ' input').forEach(function (cb) { cb.checked = marcar; });
        renderizarTudo();
    });

    document.getElementById('buscaRapida').addEventListener('input', debounce(renderizarTudo, 250));
});
</script>
