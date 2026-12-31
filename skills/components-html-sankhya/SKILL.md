---
name: components-html-sankhya
description: >
  Gera arquivos JSP completos e seguros para o Sankhya Workspace, tanto a partir de um XML de
  componente/gadget nativo (dashboard) quanto como aplicação standalone de página única (sem XML,
  com roteador de ações próprio). Use esta skill SEMPRE que o usuário enviar um XML de
  gadget/componente Sankhya ou pedir para criar, converter, revisar ou gerar um componente,
  dashboard, indicador, portal ou aplicação HTML/JSP para o Sankhya. Também deve ser usada quando
  o usuário mencionar: "componente sankhya", "gadget sankhya", "JSP sankhya", "dashboard sankhya",
  "html5component", "snk:query", "snk:load", "sankhyaUtil.tld", "executeQuery", "openApp",
  "portal sankhya", "converter app React para JSP", "action router" ou "aplicação standalone sankhya".
---

# Skill: components-html-sankhya

Gera JSPs para o **Sankhya Workspace** que abrem rápido, não quebram com dados reais e não vazam
dados entre usuários.

---

## 1. Escolha a arquitetura

| Sinal no pedido | Arquitetura |
|---|---|
| Veio um XML de componente/gadget | **Gadget/Dashboard** |
| Indicador ou painel para um dashboard existente | **Gadget/Dashboard** |
| Converter um app inteiro (React/Node...) num JSP, "portal", várias telas/módulos, ou não há XML | **Standalone (Action Router)** |
| Pedido fala em "action router" ou "aplicação standalone" | **Standalone (Action Router)** |

Na dúvida, pergunte antes de gerar código.

---

## 2. O que ler, e quando

Leia sob demanda — não é preciso abrir tudo em todo pedido.

| Arquivo | Quando ler |
|---|---|
| `references/security.md` | **Sempre** antes de gerar código: identidade, permissão, validação de parâmetros, escape, escrita, usuário para gatilhos, arquivos |
| `assets/jsp-base-template.jsp` | Gadget/Dashboard: ponto de partida completo (filtros 100% na página, fonte única, KPIs, gráfico, tabela, Excel) |
| `references/jsp-patterns.md` | Gadget: diretivas, parâmetros validados, `<snk:query>`, helper `js`, recarga por período/mês |
| `assets/standalone-app-base-template.jsp` | Standalone: helpers, roteador em métodos, leitura paginada, escrita segura, casca SPA |
| `references/standalone-app-architecture.md` | Standalone: roteador, AJAX, hash/abas, paginação, chaves, migração de app, checklist próprio |
| `references/pitfalls-and-architecture.md` | Ao montar SQL/JS/encoding, ao escolher entre `<snk:query>`/`executeQuery`/action, ou ao diagnosticar tela em branco/erro 500 |
| `references/ui-standards.md` | Ao montar a interface: CDNs, paleta, filtros, DataTables, ECharts, Excel |
| `assets/filter-panel-template.jsp` | Ao incluir ou mudar filtros (5 tipos de campo prontos) |
| `references/sankhya-native-api.md` | Ao usar `executeQuery`, `openApp`, `openLevel`, `refreshDetails`, `openPage` ou parâmetros do XML |

---

## 3. Regras que não se negociam

Detalhes e código em `references/security.md` e `references/pitfalls-and-architecture.md`.

**Identidade**
- Usuário **sempre da sessão** (`session.getAttribute("usuarioLogado")` + reflection
  `getUserID`, `setAccessible(true)`), validado como numérico.
- **Nunca** de parâmetro da URL/POST. Fallback de falha = `-1` (Gadget) ou `null` (Standalone),
  **nunca `0`** (0 é o SUP, que enxerga tudo). `0` vindo da sessão é válido.
- Usuário não identificado → aviso "Usuário não identificado" na tela; actions recusadas.
- `STP_GET_CODUSULOGADO` não identifica o usuário no JSP (a conexão do pool costuma trazer 0).

**Permissão**
- Toda query de dado restrito filtra por permissão **no servidor**, com o usuário da sessão.
- A regra depende da empresa: use o placeholder `<SUA_TABELA_PERMISSAO>` dos templates e adapte
  (exemplos em `security.md` §2).
- `executeQuery()` monta o SQL no navegador: só para dados não restritos.

**Entrada**
- Parâmetro que entra em `<snk:query>` (que interpola texto) é validado no scriptlet: datas com
  regex `^[12][0-9]{3}-[01][0-9]-[0-3][0-9]$` + `setLenient(false)`, números com `[0-9]+`; inválido
  cai no padrão (calculado, nunca data fixa).
- Em `JdbcWrapper`, todo valor do request por bind `?`; só constantes concatenadas.

**Saída**
- String para JS no Gadget: `'${js[row.CAMPO]}'` (helper `js` do template).
- JSON no Standalone: `jsonStr`/`escapeJson` (escapa `\`, `"`, controles, U+2028/2029, `<`).
- `innerHTML`/tooltip: `escapeHtml`. HTML do servidor: `<c:out>`/`fn:escapeXml`.
- Nada de `onclick="f('texto')"`: `data-*` + listener delegado.

**Escrita**
- Só `POST`; permissão sobre o registro conferida no servidor; várias etapas num único bloco
  `BEGIN ... END;`; transição condicionada no `UPDATE` com 1 linha afetada; usuário do banco
  definido antes e restaurado no `finally`; nada de `catch {}` vazio; erro limpo para o usuário.

**Plataforma**
- `<snk:load/>` no `<head>`, depois dos CDNs e antes do `<style>` e das `<snk:query>`.
- `${...}` em JS é EL do servidor: nada de template literal (use concatenação ou `\${`).
- Fonte só com Latin-1; `contentType` ISO-8859-1 e `<meta charset="ISO-8859-1">`.
- Nada de comentário dentro do SQL do `<snk:query>` (o Sankhya remove; hints não funcionam).
- Recarga e AJAX com `window.location.href` (nunca `.pathname`).
- Standalone: roteador e actions em métodos `static` dentro de `<%! %>` (limite de 64 KB).
- `<script>` dentro do `<body>`; nenhum `<form>` com submit real.

---

## 4. Processo de geração

### 4.1 Entenda o pedido

Com XML de componente, extraia:
- `<html5component entryPoint="...">` — nome exato do arquivo a gerar;
- `<parameter>` — tipo de cada parâmetro (`Date`, `Period`, `multiList:Text`, `singleList:Text`,
  texto, entidade). Período, empresa, CR etc. viram **filtros na página**;
- `<level>` — níveis e navegação;
- nome/descrição — domínio de negócio e tabelas prováveis.

Sem XML, identifique telas, ações de leitura/escrita e quem pode ver o quê.

Se o usuário tiver acesso a um banco Sankhya (ex.: ferramentas MCP), confirme nomes de tabelas e
colunas no dicionário (`TDDTAB`, `TDDCAM`, `TDDOPC`) antes de escrever SQL. Não invente campos.

### 4.2 Decida antes de codificar

- **Permissão:** qual a regra de acesso da empresa? Se não souber, mantenha o placeholder e avise.
- **Volume:** pequeno/médio → `<snk:query>` + array JS; grande → agregar no SQL ou action JSON
  paginada (com overlay).
- **Filtros:** período/mês → recarga da página com parâmetros validados; empresa/CR/tipo/busca →
  filtragem no cliente sobre a fonte única.
- **Escrita:** existe? Então action `POST` com bloco PL/SQL e usuário para os gatilhos.

### 4.3 Gere a partir do template

Copie o template da arquitetura escolhida e adapte SQL, colunas, filtros, KPIs e gráficos.
Mantenha os helpers e os blocos de identidade/validação como estão.

Estrutura do Gadget:

```
[diretivas + taglibs]
<%! helpers: dataOuPadrao, escapeJs %>
<% usuário da sessão, parâmetros validados, helper js %>
<html><head>
    CDNs CSS -> CDNs JS -> <snk:load/> -> <style> -> <snk:query> (com permissão)
</head><body>
    overlay | aviso de usuário | painel de filtros | KPIs | gráficos | tabela + Excel
    <script> array JS (fonte única), filtrar(), renderizarTudo(), listeners </script>
</body></html>
```

### 4.4 Entregue

- Nome do arquivo: exatamente o `entryPoint` do XML; sem XML, um nome descritivo em minúsculas
  com `_` (ex.: `painel_vendas.jsp`).
- Salve no diretório de trabalho do usuário (ou onde ele indicar).
- Diga ao usuário o que ele precisa adaptar: regra de permissão (`<SUA_TABELA_PERMISSAO>`),
  tabelas fictícias (`<SUA_TABELA>`), resourceIDs de `openApp`, cores.

---

## 5. Checklist final (Gadget/Dashboard)

Para Standalone, use também o checklist de `references/standalone-app-architecture.md` §12.

- [ ] Usuário da sessão via reflection com `setAccessible(true)`; fallback `-1`; aviso de "usuário não identificado"
- [ ] Nenhum usuário lido de parâmetro da URL/POST e nenhum repasse de usuário na recarga
- [ ] Toda query de dado restrito tem a regra de permissão com o usuário da sessão (placeholder trocado ou sinalizado)
- [ ] Todo parâmetro que entra no `<snk:query>` validado no scriptlet; datas padrão calculadas
- [ ] Strings para JS com `${js[...]}`; números com `NVL` + `empty`
- [ ] `escapeHtml` em todo `innerHTML`/render/tooltip; `fn:escapeXml`/`<c:out>` no HTML do servidor
- [ ] Nenhum `onclick` com texto; eventos por `data-*` + listener
- [ ] Nenhuma tag JSP/JSTL em comentário ou string JS; nenhum template literal com `${`
- [ ] Nenhum comentário dentro do SQL do `<snk:query>`
- [ ] `<snk:load/>` no `<head>`, após os CDNs e antes de `<style>`/`<snk:query>`
- [ ] `contentType` ISO-8859-1 + `<meta charset="ISO-8859-1">`; fonte só com Latin-1
- [ ] Todos os filtros na página; KPIs, gráficos, tabela e Excel da mesma fonte filtrada
- [ ] Excel gerado dos dados (números como números), SheetJS do `cdn.sheetjs.com`
- [ ] ECharts: instância por elemento + `ResizeObserver`, cores resolvidas, `setOption(opt, true)`
- [ ] Carga assíncrona com overlay (classe `ativo`) e tratamento de erro
- [ ] Recarga com `new URL(window.location.href)`; `openApp` com `typeof openApp === 'function'`
- [ ] `<script>` dentro do `<body>`; nenhum `<form>` com submit real
- [ ] Escrita (se houver): `POST`, permissão no servidor, bloco PL/SQL, transição condicionada, usuário do banco definido/restaurado
