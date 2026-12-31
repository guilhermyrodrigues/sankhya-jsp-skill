<%@ page language="java" contentType="text/html; charset=ISO-8859-1" pageEncoding="UTF-8" isELIgnored="false" %>
<%@ page import="br.com.sankhya.jape.wrapper.JapeFactory" %>
<%@ page import="br.com.sankhya.jape.dao.JdbcWrapper" %>
<%@ page import="java.sql.PreparedStatement" %>
<%@ page import="java.sql.ResultSet" %>
<%@ page import="java.sql.SQLException" %>
<%@ page import="java.math.BigDecimal" %>
<%@ page import="java.util.ArrayList" %>
<%@ page import="java.util.List" %>
<%@ taglib prefix="snk" uri="/WEB-INF/tld/sankhyaUtil.tld" %>
<%--
  ============================================================================
  TEMPLATE BASE - Aplicacao Standalone de pagina unica (Action Router)

  Sem XML de gadget: a tela e aberta direto (menu/URL do Workspace).
  O proprio JSP e o backend: ?action=xxx devolve JSON; sem action, devolve
  a casca HTML da SPA.

  Leia antes: references/standalone-app-architecture.md e references/security.md

  Regras que este arquivo ja cumpre (mantenha):
    - usuario SEMPRE da sessao (null = nao identificado; 0 = SUP, valido)
    - roteador e cada acao em metodos static dentro do bloco de declaracao
      (limite de 64 KB de bytecode por metodo Java)
    - todo valor do request entra por bind (?); so constantes sao concatenadas
    - statements registrados e fechados no finally (prepararStmt/fecharSessao)
    - escrita em um unico bloco PL/SQL, com permissao conferida no servidor,
      transicao condicionada no UPDATE e usuario do banco definido/restaurado
    - JSON sempre por jsonStr/escapeJson (saida ASCII pura)
    - mensagens de erro limpas (limparMensagemErro), sem stack para o usuario
    - fonte somente com caracteres Latin-1
  ============================================================================
--%>
<%!
    /* ======================= JSON / HTML ======================= */

    /* Aspas, barra e controles escapados; nao-ASCII (inclui U+2028/U+2029) e
       os sinais menor, maior e e-comercial viram escape unicode. Saida ASCII pura. */
    public static String escapeJson(String s) {
        if (s == null) return "";
        StringBuilder sb = new StringBuilder(s.length() + 16);
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            switch (c) {
                case '"':  sb.append('\\').append('"'); break;
                case '\\': sb.append('\\').append('\\'); break;
                case '\n': sb.append('\\').append('n'); break;
                case '\r': sb.append('\\').append('r'); break;
                case '\t': sb.append('\\').append('t'); break;
                default:
                    if (c < 0x20 || c > 0x7E || c == '<' || c == '>' || c == '&') {
                        String h = Integer.toHexString(c);
                        sb.append('\\').append('u');
                        for (int k = h.length(); k < 4; k++) sb.append('0');
                        sb.append(h);
                    } else {
                        sb.append(c);
                    }
            }
        }
        return sb.toString();
    }

    public static String jsonStr(String v) { return v == null ? "null" : "\"" + escapeJson(v) + "\""; }
    public static String jsonNum(BigDecimal v) { return v == null ? "null" : v.toPlainString(); }

    public static String escapeHtml(String s) {
        if (s == null) return "";
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
                .replace("\"", "&quot;").replace("'", "&#39;");
    }

    public static String jsonErro(String mensagem) { return "{\"ok\":false,\"erro\":" + jsonStr(mensagem) + "}"; }

    /* ======================= PARAMETROS ======================= */

    /* Codigo numerico (BigDecimal, nunca int: codigos podem passar de 2^31). null se invalido. */
    public static BigDecimal paramNumero(String v) {
        if (v == null) return null;
        String t = v.trim();
        return t.matches("^[0-9]{1,15}$") ? new BigDecimal(t) : null;
    }

    public static int paramInt(String v, int padrao, int minimo, int maximo) {
        if (v == null || !v.trim().matches("^[0-9]{1,9}$")) return padrao;
        int n = Integer.parseInt(v.trim());
        return (n < minimo || n > maximo) ? padrao : n;
    }

    /* Texto livre: null se vazio; corta no limite de caracteres (o limite em
       bytes da coluna e garantido no SQL com SUBSTRB). */
    public static String paramTexto(String v, int maxCaracteres) {
        if (v == null) return null;
        String t = v.trim();
        if (t.length() == 0) return null;
        return t.length() > maxCaracteres ? t.substring(0, maxCaracteres) : t;
    }

    /* Data AAAA-MM-DD valida no calendario; senao devolve o padrao. */
    public static java.sql.Date paramData(String v, java.sql.Date padrao) {
        if (v == null || !v.matches("^[12][0-9]{3}-[01][0-9]-[0-3][0-9]$")) return padrao;
        try {
            java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd");
            f.setLenient(false);
            return new java.sql.Date(f.parse(v).getTime());
        } catch (java.text.ParseException e) {
            return padrao;
        }
    }

    /* ======================= JDBC ======================= */

    /* Registra o statement para ser fechado no finally (fechar o statement fecha o ResultSet). */
    public static PreparedStatement prepararStmt(List<java.sql.Statement> stmts, JdbcWrapper jdbc, String sql) throws Exception {
        PreparedStatement ps = jdbc.getPreparedStatement(sql);
        stmts.add(ps);
        return ps;
    }

    /* Fecha os statements e devolve a conexao ao pool. */
    public static void fecharSessao(List<java.sql.Statement> stmts, JdbcWrapper jdbc) {
        for (int i = 0; i < stmts.size(); i++) {
            try {
                stmts.get(i).close();
            } catch (Exception e) {
                System.err.println("[app] Falha ao fechar statement: " + e.getMessage());
            }
        }
        stmts.clear();
        if (jdbc != null) JdbcWrapper.closeSession(jdbc);
    }

    /* Aplica os binds na ordem; devolve o proximo indice livre. */
    public static int bindTodos(PreparedStatement ps, List<Object> binds, int inicio) throws SQLException {
        int i = inicio;
        for (int k = 0; k < binds.size(); k++) {
            Object v = binds.get(k);
            if (v instanceof BigDecimal) ps.setBigDecimal(i++, (BigDecimal) v);
            else if (v instanceof java.sql.Date) ps.setDate(i++, (java.sql.Date) v);
            else ps.setString(i++, v == null ? null : v.toString());
        }
        return i;
    }

    /* Mensagem para o usuario: so o texto de RAISE_APPLICATION_ERROR (ORA-20xxx),
       sem HTML, sem codigos ORA e sem pilha. Outros erros viram a mensagem padrao
       e o detalhe vai para o log do servidor. */
    public static String limparMensagemErro(Throwable e, String padrao) {
        String msg = e == null ? null : e.getMessage();
        if (msg == null || msg.indexOf("ORA-20") < 0) {
            System.err.println("[app] " + (e == null ? "erro nulo" : e.getClass().getName() + ": " + msg));
            return padrao;
        }
        msg = msg.substring(msg.indexOf("ORA-20"))
                 .replaceAll("(?s)ORA-06512.*$", "")
                 .replaceAll("<[^>]*>", " ")
                 .replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&")
                 .replaceAll("ORA-[0-9]{5}:", " ")
                 .replaceAll("\\s+", " ")
                 .trim();
        if (msg.length() > 300) msg = msg.substring(0, 300) + "...";
        return msg.length() == 0 ? padrao : msg;
    }

    /* ======================= USUARIO PARA OS GATILHOS =======================
       Os gatilhos leem o usuario por STP_GET_CODUSULOGADO (variavel de pacote
       TSIUSU_LOG_PKG.V_CODUSULOG, por sessao do banco). Na conexao do JSP ela
       costuma valer 0. Antes de gravar, defina o usuario da sessao e, no finally,
       restaure o valor anterior: a conexao volta para um pool compartilhado. */
    private static final String SQL_SET_USUARIO_BANCO = "BEGIN TSIUSU_LOG_PKG.V_CODUSULOG := ?; END;";

    public static BigDecimal definirUsuarioBanco(List<java.sql.Statement> stmts, JdbcWrapper jdbc, BigDecimal codUsu) throws Exception {
        BigDecimal anterior = null;
        PreparedStatement psAtual = prepararStmt(stmts, jdbc, "SELECT STP_GET_CODUSULOGADO AS U FROM DUAL");
        ResultSet rs = psAtual.executeQuery();
        if (rs.next()) anterior = rs.getBigDecimal("U");
        rs.close();
        PreparedStatement ps = prepararStmt(stmts, jdbc, SQL_SET_USUARIO_BANCO);
        ps.setBigDecimal(1, codUsu);
        ps.executeUpdate();
        return anterior;
    }

    public static void restaurarUsuarioBanco(List<java.sql.Statement> stmts, JdbcWrapper jdbc, BigDecimal anterior) {
        try {
            PreparedStatement ps = prepararStmt(stmts, jdbc, SQL_SET_USUARIO_BANCO);
            ps.setBigDecimal(1, anterior == null ? BigDecimal.ZERO : anterior);
            ps.executeUpdate();
        } catch (Exception e) {
            System.err.println("[app] Falha ao restaurar o usuario do banco: " + e.getMessage());
        }
    }

    /* ======================= ROTEADOR ======================= */

    public static void rotearAcao(String acao, javax.servlet.http.HttpServletRequest request,
            javax.servlet.jsp.JspWriter out, BigDecimal codUsu) throws Exception {
        if ("listarNotas".equals(acao)) {
            acaoListarNotas(request, out, codUsu);
        } else if ("resumoPainel".equals(acao)) {
            acaoResumoPainel(request, out, codUsu);
        } else if ("aprovarRegistro".equals(acao)) {
            acaoAprovarRegistro(request, out, codUsu);
        } else {
            out.print(jsonErro("Ação desconhecida."));
        }
    }

    /* ----------------------- Base das leituras de notas -----------------------
       FROM e WHERE (periodo + permissao) ficam num lugar so e sao usados por
       todas as actions de leitura: a regra de permissao nunca fica duplicada.
       PERMISSAO: troque SUA_TABELA_PERMISSAO pela regra da sua empresa
       (references/security.md). O template nao roda enquanto isso nao for feito. */
    private static final String FROM_NOTAS = " FROM TGFCAB CAB JOIN TSIEMP EMP ON EMP.CODEMP = CAB.CODEMP"
            + " LEFT JOIN TGFPAR PAR ON PAR.CODPARC = CAB.CODPARC";

    public static StringBuilder whereNotas(javax.servlet.http.HttpServletRequest request,
            BigDecimal codUsu, List<Object> binds) {
        java.util.Calendar cal = java.util.Calendar.getInstance();
        java.sql.Date hoje = new java.sql.Date(cal.getTimeInMillis());
        cal.set(java.util.Calendar.DAY_OF_MONTH, 1);
        java.sql.Date inicioMes = new java.sql.Date(cal.getTimeInMillis());

        binds.add(paramData(request.getParameter("dtini"), inicioMes));
        binds.add(paramData(request.getParameter("dtfim"), hoje));
        binds.add(codUsu);
        return new StringBuilder()
            .append(" WHERE CAB.TIPMOV = 'V' AND CAB.STATUSNOTA = 'L'")
            .append(" AND CAB.DTNEG >= ? AND CAB.DTNEG < ? + 1")
            .append(" AND CAB.CODEMP IN (SELECT P.CODEMP FROM <SUA_TABELA_PERMISSAO> P WHERE P.CODUSU = ?)");
    }

    /* ----------------------- Leitura: listagem paginada ----------------------- */
    public static void acaoListarNotas(javax.servlet.http.HttpServletRequest request,
            javax.servlet.jsp.JspWriter out, BigDecimal codUsu) throws Exception {
        BigDecimal codEmp = paramNumero(request.getParameter("codemp"));
        String busca = paramTexto(request.getParameter("busca"), 60);
        int offset = paramInt(request.getParameter("offset"), 0, 0, 10000000);
        int limite = paramInt(request.getParameter("limite"), 25, 1, 200);

        /* WHERE compartilhado por contar e listar. Filtro opcional so entra
           quando usado (trecho fixo com ?), sem (? IS NULL OR X = ?). */
        List<Object> binds = new ArrayList<Object>();
        StringBuilder where = whereNotas(request, codUsu, binds);
        if (codEmp != null) {
            where.append(" AND CAB.CODEMP = ?");
            binds.add(codEmp);
        }
        if (busca != null) {
            where.append(" AND UPPER(PAR.NOMEPARC) LIKE ?");
            binds.add("%" + busca.toUpperCase() + "%");
        }
        String from = FROM_NOTAS;

        List<java.sql.Statement> stmts = new ArrayList<java.sql.Statement>();
        JdbcWrapper jdbc = null;
        try {
            jdbc = JapeFactory.getEntityFacade().getJdbcWrapper();
            jdbc.openSession();

            PreparedStatement psTotal = prepararStmt(stmts, jdbc, "SELECT COUNT(*) AS QTD" + from + where);
            bindTodos(psTotal, binds, 1);
            ResultSet rsTotal = psTotal.executeQuery();
            long total = rsTotal.next() ? rsTotal.getLong("QTD") : 0L;
            rsTotal.close();

            PreparedStatement ps = prepararStmt(stmts, jdbc,
                "SELECT CAB.NUNOTA, CAB.NUMNOTA, CAB.CODEMP, EMP.RAZAOABREV, CAB.CODPARC, PAR.NOMEPARC,"
                + " TO_CHAR(CAB.DTNEG, 'YYYY-MM-DD') AS DTNEG_ISO, CAB.VLRNOTA"
                + from + where
                + " ORDER BY CAB.DTNEG DESC, CAB.NUNOTA DESC OFFSET ? ROWS FETCH NEXT ? ROWS ONLY");
            int i = bindTodos(ps, binds, 1);
            ps.setInt(i++, offset);
            ps.setInt(i, limite);
            ResultSet rs = ps.executeQuery();

            StringBuilder sb = new StringBuilder("{\"ok\":true,\"total\":").append(total).append(",\"rows\":[");
            boolean primeiro = true;
            while (rs.next()) {
                if (!primeiro) sb.append(',');
                primeiro = false;
                sb.append("{\"nunota\":").append(jsonNum(rs.getBigDecimal("NUNOTA")))
                  .append(",\"numnota\":").append(jsonNum(rs.getBigDecimal("NUMNOTA")))
                  .append(",\"codemp\":").append(jsonNum(rs.getBigDecimal("CODEMP")))
                  .append(",\"empresa\":").append(jsonStr(rs.getString("RAZAOABREV")))
                  .append(",\"codparc\":").append(jsonNum(rs.getBigDecimal("CODPARC")))
                  .append(",\"parceiro\":").append(jsonStr(rs.getString("NOMEPARC")))
                  .append(",\"dtneg\":").append(jsonStr(rs.getString("DTNEG_ISO")))
                  .append(",\"valor\":").append(jsonNum(rs.getBigDecimal("VLRNOTA")))
                  .append('}');
            }
            rs.close();
            sb.append("]}");
            out.print(sb.toString());
        } finally {
            fecharSessao(stmts, jdbc);
        }
    }

    /* ----------------------- Leitura: resumo do painel -----------------------
       Agregacao no banco (nunca trazer as linhas para somar no navegador).
       Os totais gerais saem de funcao analitica, calculada ANTES do FETCH FIRST:
       os KPIs ficam certos mesmo quando o grafico mostra so as 50 maiores. */
    public static void acaoResumoPainel(javax.servlet.http.HttpServletRequest request,
            javax.servlet.jsp.JspWriter out, BigDecimal codUsu) throws Exception {
        List<Object> binds = new ArrayList<Object>();
        StringBuilder where = whereNotas(request, codUsu, binds);

        List<java.sql.Statement> stmts = new ArrayList<java.sql.Statement>();
        JdbcWrapper jdbc = null;
        try {
            jdbc = JapeFactory.getEntityFacade().getJdbcWrapper();
            jdbc.openSession();

            PreparedStatement ps = prepararStmt(stmts, jdbc,
                "SELECT CAB.CODEMP, MAX(EMP.RAZAOABREV) AS RAZAOABREV,"
                + " COUNT(*) AS QTD, SUM(NVL(CAB.VLRNOTA, 0)) AS VALOR,"
                + " SUM(COUNT(*)) OVER () AS QTD_TOTAL, SUM(SUM(NVL(CAB.VLRNOTA, 0))) OVER () AS VALOR_TOTAL"
                + FROM_NOTAS + where
                + " GROUP BY CAB.CODEMP ORDER BY VALOR DESC FETCH FIRST 50 ROWS ONLY");
            bindTodos(ps, binds, 1);
            ResultSet rs = ps.executeQuery();

            BigDecimal qtdTotal = BigDecimal.ZERO;
            BigDecimal valorTotal = BigDecimal.ZERO;
            StringBuilder linhas = new StringBuilder();
            while (rs.next()) {
                if (linhas.length() > 0) linhas.append(',');
                else {
                    qtdTotal = rs.getBigDecimal("QTD_TOTAL");
                    valorTotal = rs.getBigDecimal("VALOR_TOTAL");
                }
                linhas.append("{\"codemp\":").append(jsonNum(rs.getBigDecimal("CODEMP")))
                      .append(",\"empresa\":").append(jsonStr(rs.getString("RAZAOABREV")))
                      .append(",\"qtd\":").append(jsonNum(rs.getBigDecimal("QTD")))
                      .append(",\"valor\":").append(jsonNum(rs.getBigDecimal("VALOR")))
                      .append('}');
            }
            rs.close();
            out.print("{\"ok\":true,\"qtdTotal\":" + jsonNum(qtdTotal)
                    + ",\"valorTotal\":" + jsonNum(valorTotal)
                    + ",\"rows\":[" + linhas + "]}");
        } finally {
            fecharSessao(stmts, jdbc);
        }
    }

    /* ----------------------- Escrita: aprovacao -----------------------
       Exemplo com tabelas ficticias (SUA_TABELA, SUA_TABELA_HIST): adapte.
       1) so POST; 2) id validado; 3) permissao conferida no servidor (o id veio
       do cliente); 4) usuario do banco definido/restaurado; 5) todas as etapas
       num unico bloco PL/SQL; 6) transicao condicionada (DHAPROV IS NULL):
       duplo clique ou aprovacao concorrente nao gravam duas vezes. */
    public static void acaoAprovarRegistro(javax.servlet.http.HttpServletRequest request,
            javax.servlet.jsp.JspWriter out, BigDecimal codUsu) throws Exception {
        if (!"POST".equalsIgnoreCase(request.getMethod())) {
            out.print(jsonErro("Operação inválida."));
            return;
        }
        BigDecimal id = paramNumero(request.getParameter("id"));
        String obs = paramTexto(request.getParameter("obs"), 255);
        if (id == null) {
            out.print(jsonErro("Registro inválido."));
            return;
        }

        List<java.sql.Statement> stmts = new ArrayList<java.sql.Statement>();
        JdbcWrapper jdbc = null;
        BigDecimal usuarioAnterior = null;
        boolean usuarioDefinido = false;
        try {
            jdbc = JapeFactory.getEntityFacade().getJdbcWrapper();
            jdbc.openSession();

            PreparedStatement psPerm = prepararStmt(stmts, jdbc,
                "SELECT COUNT(*) AS QTD FROM <SUA_TABELA> T WHERE T.ID = ? AND T.CODUSURESP = ?");
            psPerm.setBigDecimal(1, id);
            psPerm.setBigDecimal(2, codUsu);
            ResultSet rsPerm = psPerm.executeQuery();
            boolean permitido = rsPerm.next() && rsPerm.getInt("QTD") == 1;
            rsPerm.close();
            if (!permitido) {
                out.print(jsonErro("Registro não encontrado ou sem permissão."));
                return;
            }

            usuarioAnterior = definirUsuarioBanco(stmts, jdbc, codUsu);
            usuarioDefinido = true;

            PreparedStatement ps = prepararStmt(stmts, jdbc,
                "BEGIN "
                + "UPDATE <SUA_TABELA> SET DHAPROV = SYSDATE, CODUSUAPROV = ? "
                + "WHERE ID = ? AND CODUSURESP = ? AND DHAPROV IS NULL; "
                + "IF SQL%ROWCOUNT <> 1 THEN "
                + "RAISE_APPLICATION_ERROR(-20001, 'Registro ja aprovado ou alterado por outro usuario.'); "
                + "END IF; "
                + "INSERT INTO <SUA_TABELA_HIST> (ID, DHACAO, CODUSU, ACAO, OBS) "
                + "VALUES (?, SYSDATE, ?, 'APROVOU', SUBSTRB(?, 1, 255)); "
                + "END;");
            ps.setBigDecimal(1, codUsu);
            ps.setBigDecimal(2, id);
            ps.setBigDecimal(3, codUsu);
            ps.setBigDecimal(4, id);
            ps.setBigDecimal(5, codUsu);
            if (obs == null) ps.setNull(6, java.sql.Types.VARCHAR); else ps.setString(6, obs);
            ps.executeUpdate();

            out.print("{\"ok\":true}");
        } finally {
            if (usuarioDefinido) restaurarUsuarioBanco(stmts, jdbc, usuarioAnterior);
            fecharSessao(stmts, jdbc);
        }
    }
%>
<%
    /* Antes de qualquer getParameter: POST do jQuery chega em UTF-8. */
    request.setCharacterEncoding("UTF-8");

    /* ---------------- IDENTIDADE ----------------
       Somente da sessao autenticada; nunca de parametro da requisicao.
       null = nao identificado (sem acesso). 0 = SUP, usuario valido. */
    BigDecimal codUsuLogado = null;
    Object usuarioLogadoObj = session.getAttribute("usuarioLogado");
    if (usuarioLogadoObj != null) {
        try {
            java.lang.reflect.Method metodoId = usuarioLogadoObj.getClass().getMethod("getUserID");
            metodoId.setAccessible(true);
            Object id = metodoId.invoke(usuarioLogadoObj);
            String texto = id == null ? "" : id.toString().trim();
            if (texto.matches("^[0-9]{1,10}$")) codUsuLogado = new BigDecimal(texto);
        } catch (Exception e) {
            codUsuLogado = null;
        }
    }
    boolean temAcesso = codUsuLogado != null;

    /* ---------------- ACOES (JSON) ---------------- */
    String acao = request.getParameter("action");
    if (acao != null && acao.trim().length() > 0) {
        out.clearBuffer();
        response.setContentType("application/json; charset=UTF-8");
        if (!temAcesso) {
            out.print(jsonErro("Sessão inválida. Atualize a página do Workspace e tente novamente."));
            return;
        }
        try {
            rotearAcao(acao.trim(), request, out, codUsuLogado);
        } catch (Exception e) {
            out.clearBuffer();
            out.print(jsonErro(limparMensagemErro(e, "Não foi possível concluir a operação.")));
        }
        return;
    }
    /* Sem ?action=: segue para a casca HTML. */
%>
<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="ISO-8859-1">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>[PLACEHOLDER: Título da aplicação]</title>

<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&amp;display=swap" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
<link href="https://cdn.jsdelivr.net/npm/bootstrap-icons@1.11.3/font/bootstrap-icons.min.css" rel="stylesheet">

<script src="https://code.jquery.com/jquery-3.7.1.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/echarts@5.5.1/dist/echarts.min.js"></script>
<script src="https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js"></script>

<snk:load/>

<style>
    :root { --cor-primaria: #1F6FEB; --cor-fundo: #f6f8fa; --cor-texto: #24292f; }
    body { font-family: 'Inter', sans-serif; background: var(--cor-fundo); color: var(--cor-texto); }
    .app-view { display: none; }
    .app-view.active { display: block; }
    #loadingOverlay { display: none; position: fixed; inset: 0; background: rgba(255,255,255,0.75); z-index: 9999; align-items: center; justify-content: center; }
    #loadingOverlay.ativo { display: flex; }
</style>
</head>
<body class="p-3">

<div id="loadingOverlay" role="status" aria-live="polite"><div class="spinner-border text-primary"></div></div>

<% if (!temAcesso) { %>
<div class="alert alert-warning">
    <i class="bi bi-exclamation-triangle me-1"></i>
    Usuário não identificado. Feche a tela e abra novamente pelo Sankhya Workspace.
</div>
<% } %>

<div class="d-flex flex-wrap gap-3 align-items-end mb-3">
    <nav>
        <a href="#/listagem" class="btn btn-sm btn-outline-primary" data-rota="listagem">Listagem</a>
        <a href="#/painel" class="btn btn-sm btn-outline-primary" data-rota="painel">Painel</a>
    </nav>
    <div>
        <label class="form-label small fw-bold text-muted mb-1" for="fDtIni">Período</label>
        <div class="input-group input-group-sm">
            <input type="date" id="fDtIni" class="form-control">
            <span class="input-group-text">a</span>
            <input type="date" id="fDtFim" class="form-control">
        </div>
    </div>
</div>

<section id="view-listagem" class="app-view">
    <div class="row g-2 align-items-end mb-3">
        <div class="col-md-4">
            <label class="form-label small fw-bold text-muted" for="fBusca">Parceiro</label>
            <input type="text" id="fBusca" class="form-control form-control-sm" placeholder="Digite para buscar...">
        </div>
    </div>
    <div id="msgListagem"></div>
    <table class="table table-sm table-striped table-hover">
        <thead><tr><th>Empresa</th><th>Nota</th><th>Data</th><th>Parceiro</th><th class="text-end">Valor</th></tr></thead>
        <tbody id="corpoListagem"></tbody>
    </table>
    <div class="d-flex justify-content-between align-items-center">
        <span class="small text-muted" id="infoPagina"></span>
        <div>
            <button type="button" class="btn btn-sm btn-outline-secondary" id="btnAnterior">Anterior</button>
            <button type="button" class="btn btn-sm btn-outline-secondary" id="btnProxima">Próxima</button>
        </div>
    </div>
</section>

<section id="view-painel" class="app-view">
    <%-- Botoes de escrita seguem o padrao (sem onclick com texto):
         <button type="button" data-acao="aprovar" data-id="123">Aprovar</button> --%>
    <div id="msgPainel"></div>
    <div class="row g-3 mb-3">
        <div class="col-md-4"><div class="card shadow-sm border-0 border-start border-primary border-4 p-3">
            <span class="small fw-bold text-muted text-uppercase">Notas</span>
            <div class="fs-4 fw-bold text-primary" id="kpiQtd">0</div>
        </div></div>
        <div class="col-md-4"><div class="card shadow-sm border-0 border-start border-success border-4 p-3">
            <span class="small fw-bold text-muted text-uppercase">Valor total</span>
            <div class="fs-4 fw-bold text-success" id="kpiValor">0</div>
        </div></div>
        <div class="col-md-4"><div class="card shadow-sm border-0 border-start border-secondary border-4 p-3">
            <span class="small fw-bold text-muted text-uppercase">Ticket médio</span>
            <div class="fs-4 fw-bold text-secondary" id="kpiTicket">0</div>
        </div></div>
    </div>
    <div class="card shadow-sm border-0 p-3">
        <div class="fw-bold text-secondary mb-2">Valor por empresa (50 maiores)</div>
        <div id="chartPainel" style="height: 360px;"></div>
    </div>
</section>

<script>
var USUARIO_IDENTIFICADO = <%= temAcesso ? "true" : "false" %>;

var App = (function () {
    /* href (sem o hash), nunca pathname: o Workspace roteia pela query string */
    var URL_BASE = window.location.href.split('#')[0];
    var estado = { offset: 0, limite: 25, total: 0 };
    var seqListagem = 0;
    var seqPainel = 0;
    var viewAtual = null;

    function escapeHtml(v) {
        return String(v == null ? '' : v)
            .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
            .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    }
    function formatarMoeda(v) { return new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(v || 0); }
    function formatarDataBR(iso) { if (!iso) return ''; var p = iso.split('-'); return p[2] + '/' + p[1] + '/' + p[0]; }
    function debounce(fn, ms) {
        var t = null;
        return function () { var ctx = this, a = arguments; clearTimeout(t); t = setTimeout(function () { fn.apply(ctx, a); }, ms); };
    }
    function carregando(sim) { document.getElementById('loadingOverlay').classList.toggle('ativo', !!sim); }
    function alerta(containerId, tipo, texto) {
        document.getElementById(containerId).innerHTML =
            '<div class="alert alert-' + tipo + ' py-2">' + escapeHtml(texto) + '</div>';
    }

    function chamar(action, params) {
        var dados = $.extend({}, params || {}, { action: action });
        return $.ajax({ url: URL_BASE, method: 'POST', data: dados, dataType: 'json' });
    }
    function periodo() { return { dtini: $('#fDtIni').val(), dtfim: $('#fDtFim').val() }; }

    /* ---------- Listagem: token de sequencia descarta respostas antigas ---------- */
    function carregarListagem() {
        var meu = ++seqListagem;
        carregando(true);
        chamar('listarNotas', $.extend(periodo(), {
            busca: $('#fBusca').val(), offset: estado.offset, limite: estado.limite
        })).done(function (r) {
            if (meu !== seqListagem) return;
            if (!r || !r.ok) { alerta('msgListagem', 'danger', (r && r.erro) || 'Erro ao carregar.'); return; }
            $('#msgListagem').empty();
            estado.total = r.total;
            renderizarListagem(r.rows);
        }).fail(function () {
            if (meu !== seqListagem) return;
            alerta('msgListagem', 'danger', 'Falha de comunicação com o servidor.');
        }).always(function () {
            if (meu === seqListagem) carregando(false);
        });
    }

    function renderizarListagem(rows) {
        var html = rows.map(function (r) {
            return '<tr>'
                + '<td>' + escapeHtml(r.codemp + ' - ' + (r.empresa || '')) + '</td>'
                + '<td>' + escapeHtml(r.numnota) + '</td>'
                + '<td>' + escapeHtml(formatarDataBR(r.dtneg)) + '</td>'
                + '<td><button type="button" class="btn btn-link btn-sm p-0" data-acao="abrir-parceiro" data-codparc="'
                + escapeHtml(r.codparc) + '">' + escapeHtml(r.parceiro) + '</button></td>'
                + '<td class="text-end">' + escapeHtml(formatarMoeda(r.valor)) + '</td>'
                + '</tr>';
        }).join('');
        $('#corpoListagem').html(html || '<tr><td colspan="5" class="text-center text-muted">Nenhum registro.</td></tr>');
        var ate = Math.min(estado.offset + estado.limite, estado.total);
        $('#infoPagina').text(estado.total ? (estado.offset + 1) + '-' + ate + ' de ' + estado.total : '');
        $('#btnAnterior').prop('disabled', estado.offset === 0);
        $('#btnProxima').prop('disabled', ate >= estado.total);
    }

    /* ---------- Painel: KPIs + grafico ---------- */
    var graficos = {};
    function corCss(nomeVar, padrao) {
        /* canvas do ECharts nao entende var(--x): resolve o valor antes */
        var v = getComputedStyle(document.documentElement).getPropertyValue(nomeVar).trim();
        return v || padrao;
    }
    /* Uma instancia por elemento + ResizeObserver: um grafico criado com a
       view escondida nasce com largura minima e nunca se ajusta sozinho. */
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

    function carregarPainel() {
        var meu = ++seqPainel;
        carregando(true);
        chamar('resumoPainel', periodo()).done(function (r) {
            if (meu !== seqPainel) return;
            if (!r || !r.ok) { alerta('msgPainel', 'danger', (r && r.erro) || 'Erro ao carregar.'); return; }
            $('#msgPainel').empty();
            renderizarPainel(r);
        }).fail(function () {
            if (meu !== seqPainel) return;
            alerta('msgPainel', 'danger', 'Falha de comunicação com o servidor.');
        }).always(function () {
            if (meu === seqPainel) carregando(false);
        });
    }

    function renderizarPainel(r) {
        var qtd = r.qtdTotal || 0, total = r.valorTotal || 0;
        $('#kpiQtd').text(qtd.toLocaleString('pt-BR'));
        $('#kpiValor').text(formatarMoeda(total));
        $('#kpiTicket').text(formatarMoeda(qtd ? total / qtd : 0));

        var nomes = r.rows.map(function (x) { return x.codemp + ' - ' + (x.empresa || ''); });
        var valores = r.rows.map(function (x) { return x.valor || 0; });
        var muitas = nomes.length > 15;
        obterGrafico('chartPainel').setOption({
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

    function recarregarViewAtual() {
        if (viewAtual === 'painel') carregarPainel();
        else { estado.offset = 0; carregarListagem(); }
    }

    /* ---------- Escrita: botao desabilitado durante a chamada ---------- */
    function aprovar(botao) {
        var id = botao.getAttribute('data-id');
        if (!confirm('Confirma a aprovação?')) return;
        botao.disabled = true;
        chamar('aprovarRegistro', { id: id }).done(function (r) {
            if (r && r.ok) { alert('Aprovado.'); }
            else { alert((r && r.erro) || 'Não foi possível aprovar.'); }
        }).fail(function () {
            alert('Falha de comunicação com o servidor.');
        }).always(function () {
            botao.disabled = false;
        });
    }

    function abrirTela(resourceId, params) {
        if (typeof openApp !== 'function') { console.warn('openApp indisponivel fora do Workspace.'); return; }
        try { openApp(resourceId, params); } catch (e) { console.warn('Falha ao abrir tela.', e); }
    }

    /* ---------- Roteamento por hash ---------- */
    function aoTrocarHash() {
        var rota = window.location.hash.replace(/^#\/?/, '') || 'listagem';
        var viewId = rota.split('/')[0];
        if (!document.getElementById('view-' + viewId)) viewId = 'listagem';
        viewAtual = viewId;
        $('.app-view').removeClass('active');
        $('#view-' + viewId).addClass('active');
        $('[data-rota]').removeClass('active');
        $('[data-rota="' + viewId + '"]').addClass('active');
        if (viewId === 'listagem') carregarListagem();
        else if (viewId === 'painel') carregarPainel();
    }

    function init() {
        var hoje = new Date();
        var iso = function (d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); };
        $('#fDtIni').val(iso(new Date(hoje.getFullYear(), hoje.getMonth(), 1)));
        $('#fDtFim').val(iso(hoje));

        $('#fDtIni, #fDtFim').on('change', recarregarViewAtual);
        $('#fBusca').on('input', debounce(function () { estado.offset = 0; carregarListagem(); }, 300));
        $('#btnAnterior').on('click', function () { estado.offset = Math.max(0, estado.offset - estado.limite); carregarListagem(); });
        $('#btnProxima').on('click', function () { estado.offset += estado.limite; carregarListagem(); });

        $(document).on('click', '[data-acao="abrir-parceiro"]', function () {
            abrirTela('br.com.sankhya.core.cad.parceiros', { CODPARC: Number(this.getAttribute('data-codparc')) });
        });
        $(document).on('click', '[data-acao="aprovar"]', function () { aprovar(this); });

        $(window).on('hashchange', aoTrocarHash);
        if (!window.location.hash) window.location.hash = '#/listagem'; else aoTrocarHash();
    }

    return { init: init, chamar: chamar };
})();

$(function () { if (USUARIO_IDENTIFICADO) App.init(); });
</script>
</body>
</html>
