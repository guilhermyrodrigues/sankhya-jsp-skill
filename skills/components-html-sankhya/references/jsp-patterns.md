# Padrões JSP/JSTL e tags Sankhya (padrão Gadget/Dashboard)

Trechos prontos para o padrão Gadget. O arquivo completo, montado e coerente com estas regras, é
`assets/jsp-base-template.jsp` — comece por ele.

---

## 1. Diretivas

```jsp
<%@ page language="java" contentType="text/html; charset=ISO-8859-1" pageEncoding="UTF-8" isELIgnored="false" %>
<%@ taglib uri="http://java.sun.com/jstl/core_rt" prefix="c" %>
<%@ taglib prefix="fn" uri="http://java.sun.com/jsp/jstl/functions" %>
<%@ taglib prefix="fmt" uri="http://java.sun.com/jsp/jstl/fmt" %>
<%@ taglib prefix="snk" uri="/WEB-INF/tld/sankhyaUtil.tld" %>
```

- `contentType` em ISO-8859-1 (é como o Sankhya entrega a página) e `<meta charset="ISO-8859-1">`
  no `<head>`, coerentes entre si.
- `pageEncoding` descreve o arquivo salvo em disco (UTF-8). O conteúdo do fonte fica restrito ao
  Latin-1 (`pitfalls-and-architecture.md` A7).
- `fmt` só se usar `<fmt:formatDate>`/`<fmt:formatNumber>`.

---

## 2. Usuário logado

Sempre da sessão, por reflection, com fallback `-1`. Código completo e regras em `security.md` §1.
Nada de usuário vindo da URL, de `:CODUSU` ou de `STP_GET_CODUSULOGADO`.

```jsp
<c:if test="${codUsuLogado == '-1'}">
    <div class="alert alert-warning">Usu&aacute;rio n&atilde;o identificado. Reabra o componente pelo Workspace.</div>
</c:if>
```

---

## 3. Parâmetros validados no scriptlet

`<snk:query>` interpola texto. Leia o parâmetro com `request.getParameter`, valide e publique em
`pageContext`. Nunca use `${param.X}` direto no SQL.

```jsp
<%!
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

    /* "1,2,30" -> "1,2,30"; qualquer item inválido descarta a lista toda */
    private static String listaNumerosOuVazio(String valor) {
        if (valor == null || valor.trim().length() == 0) return "";
        return valor.matches("^[0-9]{1,15}(,[0-9]{1,15}){0,199}$") ? valor : "";
    }
%>
<%
    java.text.SimpleDateFormat fmtIso = new java.text.SimpleDateFormat("yyyy-MM-dd");
    java.util.Calendar cal = java.util.Calendar.getInstance();
    String hoje = fmtIso.format(cal.getTime());
    cal.set(java.util.Calendar.DAY_OF_MONTH, 1);
    String inicioMes = fmtIso.format(cal.getTime());

    /* Período (DTINI/DTFIM) - padrão: mês atual até hoje */
    String dtIni = dataOuPadrao(request.getParameter("DTINI"), inicioMes);
    String dtFim = dataOuPadrao(request.getParameter("DTFIM"), hoje);
    if (dtIni.compareTo(dtFim) > 0) { dtIni = inicioMes; dtFim = hoje; }
    pageContext.setAttribute("dtIni", dtIni);
    pageContext.setAttribute("dtFim", dtFim);

    /* Mês de referência (MES_REF = AAAA-MM) - padrão: mês atual */
    String mesRef = request.getParameter("MES_REF");
    if (mesRef == null || !mesRef.matches("^[12][0-9]{3}-(0[1-9]|1[0-2])$")) mesRef = inicioMes.substring(0, 7);
    pageContext.setAttribute("mesRef", mesRef);
    pageContext.setAttribute("dataRef", mesRef + "-01");

    /* Lista de códigos (ex.: empresas pré-selecionadas) */
    pageContext.setAttribute("empresasSel", listaNumerosOuVazio(request.getParameter("EMPRESAS")));
%>
```

Uso no SQL:

```sql
WHERE DTNEG >= TO_DATE('${dtIni}', 'YYYY-MM-DD')
  AND DTNEG <  TO_DATE('${dtFim}', 'YYYY-MM-DD') + 1
```

`< fim + 1` pega o dia final inteiro sem depender de `23:59:59` e funciona com índice em `DTNEG`.

### Parâmetros do XML do componente

Valores de `<parameter>` do XML chegam ao JSP como variáveis EL (`${NOME}`, `${PERIODO.INI}`). Eles
também são texto vindo de fora: se forem interpolados no `<snk:query>`, valide do mesmo jeito. Neste
padrão, prefira filtros na própria página (`pitfalls-and-architecture.md` §4).

---

## 4. Helper `js` (strings para o JavaScript)

Definido no scriptlet do template (`escapeJs` + `AbstractMap` em `pageContext`). Uso:

```jsp
nome: '${js[row.NOMEPARC]}'
```

Detalhes e motivo em `security.md` §4.1. Números continuam sem aspas, com proteção de nulo:
`${empty row.VALOR ? 0 : row.VALOR}`.

---

## 5. Tag `<snk:query>`

```jsp
<snk:query var="qResumo">
    SELECT CAB.CODEMP, COUNT(*) AS QTD, NVL(SUM(CAB.VLRNOTA), 0) AS VALOR
      FROM TGFCAB CAB
     WHERE CAB.TIPMOV = 'V'
       AND CAB.DTNEG >= TO_DATE('${dtIni}', 'YYYY-MM-DD')
       AND CAB.DTNEG <  TO_DATE('${dtFim}', 'YYYY-MM-DD') + 1
       AND CAB.CODEMP IN (SELECT P.CODEMP FROM <SUA_TABELA_PERMISSAO> P WHERE P.CODUSU = ${codUsuLogado})
     GROUP BY CAB.CODEMP
</snk:query>
```

- Sem comentários dentro do SQL (A8).
- Toda query de dado restrito leva a regra de permissão com o usuário da sessão (`security.md` §2).
- Só valores validados no scriptlet entram por `${...}`.

**Array JavaScript (sem vírgula sobrando):**

```jsp
var RESUMO = [
    <c:forEach var="row" items="${qResumo.rows}" varStatus="st">
    { codemp: ${empty row.CODEMP ? 0 : row.CODEMP}, qtd: ${empty row.QTD ? 0 : row.QTD}, valor: ${empty row.VALOR ? 0 : row.VALOR} }<c:if test="${!st.last}">,</c:if>
    </c:forEach>
];
```

**HTML gerado no servidor:**

```jsp
<c:forEach var="row" items="${qResumo.rows}">
    <li><c:out value="${row.CODEMP}"/></li>
</c:forEach>
```

**Linha única:** `<c:set var="total" value="${qResumo.rows[0].QTD}"/>`

---

## 6. Datas entre SQL e JS

- Para o JS: `TO_CHAR(DATA, 'YYYY-MM-DD')` (ordenável, fácil de converter) e formate na tela.
- Com hora: `TO_CHAR(DATA, 'YYYY-MM-DD HH24:MI:SS')`.
- Para o Excel: converta para `Date` no JS antes de gerar a planilha (`ui-standards.md`).

---

## 7. Recarga por período/mês

Recarrega a própria página preservando a URL do Workspace. **Não** repasse usuário na URL: a
sessão continua válida na recarga.

```javascript
function recarregarCom(params) {
    var url = new URL(window.location.href);
    Object.keys(params).forEach(function (k) { url.searchParams.set(k, params[k]); });
    carregando(true);
    window.location.href = url.toString();
}

/* período */
recarregarCom({ DTINI: document.getElementById('dtIni').value, DTFIM: document.getElementById('dtFim').value });
/* mês */
recarregarCom({ MES_REF: document.getElementById('mesRef').value });
```

O servidor valida de novo (seção 3); a validação no navegador é só conveniência.

---

## 8. Ações sem recarregar a página (dentro do Gadget)

Um Gadget também pode responder a `?action=` (mesmo padrão do Standalone) para drill-down, gravação
ou dados pesados. Siga `standalone-app-architecture.md` §3–§5: roteador em `<%! %>`, JSON por
`jsonStr`, bind em tudo, `URL_BASE = window.location.href.split('#')[0]`.
