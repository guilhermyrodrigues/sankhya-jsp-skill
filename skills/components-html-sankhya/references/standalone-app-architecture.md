# Aplicação Standalone de página única (Action Router)

Segundo padrão da skill, para quando não existe XML de gadget: a tela é aberta direto (menu/URL do
Workspace) e o próprio JSP é o backend. Esqueleto pronto: `assets/standalone-app-base-template.jsp`.
Regras de segurança (identidade, permissão, escape, escrita): `security.md`.

---

## 1. Quando usar cada padrão

| Critério | Gadget/Dashboard | Standalone |
|---|---|---|
| Como abre | Componente HTML5 num dashboard, configurado por XML | Tela própria, sem XML de gadget |
| Dados | `<snk:query>` (servidor) + `executeQuery` (dados não restritos) | Actions JSON com `JdbcWrapper`/`PreparedStatement` |
| Usuário | Sessão (reflection) | Sessão (reflection) — igual |
| Navegação | `openLevel()` entre níveis | Hash (`#/rota`) ou abas, várias telas no mesmo arquivo |
| Escopo típico | Indicador, painel, tela de aprovação | Módulo inteiro: listagem, detalhe, cadastro, painel |
| Escrita | Action no próprio JSP (mesmo padrão deste arquivo) | Actions com bloco PL/SQL |

**Regra prática:** recebeu XML de componente → Gadget. Pedido de "converter um app inteiro",
"portal", várias telas/módulos num só arquivo ou nada de XML → Standalone.

---

## 2. Identidade

Igual ao Gadget (`security.md` §1), mas como `BigDecimal`: `null` = não identificado, `0` = SUP
(válido). Com `null`, toda action devolve erro JSON e a casca mostra "Usuário não identificado".

---

## 3. Backend com `JdbcWrapper`

```java
List<java.sql.Statement> stmts = new ArrayList<java.sql.Statement>();
JdbcWrapper jdbc = null;
try {
    jdbc = JapeFactory.getEntityFacade().getJdbcWrapper();
    jdbc.openSession();
    PreparedStatement ps = prepararStmt(stmts, jdbc, "SELECT ... WHERE CODUSU = ?");
    ps.setBigDecimal(1, codUsu);
    ResultSet rs = ps.executeQuery();
    /* monta JSON com jsonStr/jsonNum */
} finally {
    fecharSessao(stmts, jdbc);   /* fecha statements e devolve a conexão */
}
```

- Todo valor do request por bind `?`; só constantes concatenadas.
- `prepararStmt`/`fecharSessao` evitam vazamento de cursores (A20).
- Códigos como `BigDecimal` (A17).
- `<snk:query>` pequeno na casca é aceitável para listas estáticas (ex.: opções de um select), mas
  **nunca duplique** o SQL de uma action: se a action já existe, a tela chama a action.

---

## 4. O roteador `?action=`

Sem `action`, o JSP devolve a casca HTML; com `action`, devolve JSON e encerra.

```jsp
<%!
    public static void rotearAcao(String acao, javax.servlet.http.HttpServletRequest request,
            javax.servlet.jsp.JspWriter out, BigDecimal codUsu) throws Exception {
        if ("listarNotas".equals(acao)) acaoListarNotas(request, out, codUsu);
        else if ("aprovarRegistro".equals(acao)) acaoAprovarRegistro(request, out, codUsu);
        else out.print(jsonErro("Ação desconhecida."));
    }
%>
<%
    String acao = request.getParameter("action");
    if (acao != null && acao.trim().length() > 0) {
        out.clearBuffer();
        response.setContentType("application/json; charset=UTF-8");
        if (codUsuLogado == null) { out.print(jsonErro("Sessão inválida.")); return; }
        try {
            rotearAcao(acao.trim(), request, out, codUsuLogado);
        } catch (Exception e) {
            out.clearBuffer();
            out.print(jsonErro(limparMensagemErro(e, "Não foi possível concluir a operação.")));
        }
        return;
    }
%>
```

Regras:

- **Roteador e cada action em métodos `static` dentro de `<%! %>`**, não no corpo do scriptlet:
  o `_jspService` tem limite de 64 KB de bytecode (A13). Uma action por método.
- Toda action escreve o JSON e retorna; nunca segue para a casca.
- Monte o JSON num `StringBuilder` e imprima no fim (erro no meio não deixa JSON pela metade).
- Actions de escrita aceitam só `POST` e seguem `security.md` §5–§6.
- Tudo no mesmo arquivo — não crie JSPs auxiliares como endpoint.

---

## 5. URL do AJAX: `window.location.href`

```javascript
var URL_BASE = window.location.href.split('#')[0];   /* nunca window.location.pathname */

function chamar(action, params) {
    var dados = $.extend({}, params || {}, { action: action });
    return $.ajax({ url: URL_BASE, method: 'POST', data: dados, dataType: 'json' });
}
```

Com `.pathname`, toda chamada volta 500 do `html5component.mge` (A10).

---

## 6. Chamadas AJAX robustas

- **Token de sequência:** em buscas e filtros, respostas podem chegar fora de ordem. Descarte as
  antigas:

  ```javascript
  var seqListagem = 0;
  function carregarListagem() {
      var meu = ++seqListagem;
      carregando(true);
      chamar('listarNotas', filtros()).done(function (r) {
          if (meu !== seqListagem) return;
          if (!r.ok) { mostrarErro(r.erro); return; }
          renderizar(r.rows);
      }).fail(function () {
          if (meu === seqListagem) mostrarErro('Falha de comunicação com o servidor.');
      }).always(function () {
          if (meu === seqListagem) carregando(false);
      });
  }
  ```

- **Sempre `.fail`** (e `.always` para o overlay): sem isso, erro de rede deixa a tela travada.
- **`debounce`** (250–300 ms) em campos de busca.
- Botão de escrita desabilitado durante a chamada (a proteção real é a transição condicionada no
  servidor).
- Toda resposta renderizada com `escapeHtml` / `textContent` (`security.md` §4.3).

---

## 7. Navegação entre telas

### Hash routing

```javascript
function aoTrocarHash() {
    var rota = window.location.hash.replace(/^#\/?/, '') || 'listagem';
    var partes = rota.split('/');
    var viewId = document.getElementById('view-' + partes[0]) ? partes[0] : 'listagem';
    $('.app-view').removeClass('active');
    $('#view-' + viewId).addClass('active');
    if (viewId === 'detalhe' && partes[1]) carregarDetalhe(decodeURIComponent(partes[1]));
    else if (viewId === 'listagem') carregarListagem();
}
$(window).on('hashchange', aoTrocarHash);
```

Cada `<section id="view-xxx" class="app-view">` fica oculta (`.app-view { display:none }`) até
receber `active`.

### Abas com carga sob demanda (alternativa válida)

Para poucas telas, abas do Bootstrap funcionam bem. Carregue o conteúdo na primeira exibição e
ajuste DataTables/ECharts criados em aba oculta:

```javascript
var abasCarregadas = {};
document.querySelectorAll('button[data-bs-toggle="tab"]').forEach(function (aba) {
    aba.addEventListener('shown.bs.tab', function (ev) {
        var alvo = ev.target.getAttribute('data-bs-target');
        if (!abasCarregadas[alvo]) { abasCarregadas[alvo] = true; carregarAba(alvo); }
        $.fn.dataTable.tables({ visible: true, api: true }).columns.adjust();
    });
});
```

---

## 8. Paginação sem divergência entre "contar" e "listar"

Use **um único** `WHERE` (e a mesma lista de binds) para `COUNT(*)` e para a página:

```java
StringBuilder where = new StringBuilder(" WHERE CAB.DTNEG >= ? AND CAB.DTNEG < ? + 1");
List<Object> binds = new ArrayList<Object>();
binds.add(dtIni);
binds.add(dtFim);
if (codEmp != null) { where.append(" AND CAB.CODEMP = ?"); binds.add(codEmp); }
if (busca != null)  { where.append(" AND UPPER(PAR.NOMEPARC) LIKE ?"); binds.add("%" + busca.toUpperCase() + "%"); }

/* contar */  "SELECT COUNT(*) AS QTD" + from + where
/* listar */  "SELECT ..." + from + where + " ORDER BY ... OFFSET ? ROWS FETCH NEXT ? ROWS ONLY"
```

- O filtro opcional entra como **trecho fixo com `?` só quando usado**. Evite
  `(? = 'TODOS' OR X = ?)` em query pesada: atrapalha o plano de execução (A18).
- `ORDER BY` determinístico (inclua a chave) para a paginação não repetir/pular linhas.
- No cliente, mantenha `offset` no estado e **mostre os botões Anterior/Próxima** — é comum fazer a
  paginação no backend e esquecer o controle na tela.

---

## 9. Chave calculada (`MAX+1`) com retry em ORA-00001

Prefira a numeração nativa ou uma `SEQUENCE`. Quando a numeração reinicia por contexto (ex.: por
dia) e não há sequence, trate a colisão com retry:

```java
BigDecimal numero = null;
for (int tentativa = 1; numero == null && tentativa <= 5; tentativa++) {
    PreparedStatement psMax = prepararStmt(stmts, jdbc,
        "SELECT NVL(MAX(NUMERO), 0) + 1 AS PROX FROM <SUA_TABELA> WHERE DTREF = TRUNC(SYSDATE)");
    ResultSet rs = psMax.executeQuery();
    BigDecimal proximo = rs.next() ? rs.getBigDecimal("PROX") : BigDecimal.ONE;
    rs.close();
    try {
        PreparedStatement psIns = prepararStmt(stmts, jdbc,
            "INSERT INTO <SUA_TABELA> (DTREF, NUMERO, CODUSU) VALUES (TRUNC(SYSDATE), ?, ?)");
        psIns.setBigDecimal(1, proximo);
        psIns.setBigDecimal(2, codUsu);
        psIns.executeUpdate();
        numero = proximo;
    } catch (SQLException dup) {
        if (dup.getErrorCode() != 1) throw dup;   /* só ORA-00001 tenta de novo */
    }
}
if (numero == null) throw new Exception("Não foi possível gerar o número. Tente novamente.");
```

---

## 10. Migrando um app existente (React/Node, backend externo) para JSP

1. Liste cada função do backend e a funcionalidade da UI que a usa; confirme com o usuário a tabela
   **função → tela → nome da action** antes de gerar código.
2. Cada função vira uma action no roteador.

| No app original | No JSP Standalone |
|---|---|
| Login/usuário do backend | Sessão do Workspace (reflection) |
| `SELECT` montado com string/"sanitização" manual | `PreparedStatement` com bind |
| Endpoint de gravação | Action `POST` com bloco PL/SQL (`security.md` §5) |
| Parâmetro de entrada da função | `request.getParameter(...)` validado |
| Retorno `{ ok, erro }` | Mesmo formato, via `jsonStr`/`jsonErro` |
| Roteador do SPA | Hash routing ou abas (§7) |

---

## 11. Dashboards com filtro cruzado (agregação no cliente)

Quando clicar numa fatia/barra deve filtrar **todos** os outros gráficos sem ida ao servidor:

1. Uma action devolve os fatos crus, paginados em blocos (ex.: 5000 linhas), concatenados no cliente.
2. Outra action devolve as dimensões (nomes de grupo/categoria) uma vez.
3. Agrupamentos e filtros em funções puras sobre o array — **uma única fonte filtrada** alimenta
   KPIs, gráficos, tabela e Excel (`ui-standards.md`).

Trade-off: só compensa quando o volume do período cabe no navegador (dezenas de milhares de linhas,
não milhões). Acima disso, agregue no SQL por filtro.

---

## 12. Checklist do padrão Standalone

Além do checklist do `SKILL.md`:

- [ ] Usuário da sessão por reflection (`setAccessible(true)`), `null` = não identificado, `0` aceito como SUP
- [ ] Nenhum usuário lido de parâmetro do request
- [ ] Roteador e cada action em métodos `static` dentro de `<%! %>`
- [ ] Toda action escreve JSON (`jsonStr`/`jsonNum`/`jsonErro`) e retorna; erro limpo por `limparMensagemErro`
- [ ] Todo valor do request por bind `?`; filtros opcionais como trecho fixo com `?`
- [ ] Toda query de dado restrito filtra por permissão com o usuário da sessão
- [ ] Statements registrados e fechados no `finally` (`prepararStmt`/`fecharSessao`)
- [ ] Escrita: só `POST`, permissão conferida no servidor, bloco PL/SQL único, transição condicionada com 1 linha afetada, usuário do banco definido e restaurado
- [ ] `URL_BASE = window.location.href.split('#')[0]`
- [ ] AJAX com `.fail`, overlay no `.always`, token de sequência em buscas, `debounce` na digitação
- [ ] Paginação: mesmo `WHERE` para contar e listar, `ORDER BY` determinístico, botões Anterior/Próxima
- [ ] Chave `MAX+1` (se houver) com retry em ORA-00001
- [ ] Navegação por hash ou abas, sem recarregar a página
