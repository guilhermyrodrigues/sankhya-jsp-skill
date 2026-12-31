# components-html-sankhya — skill do Claude Code para JSPs no Sankhya Workspace

Skill para o [Claude Code](https://docs.claude.com/en/docs/claude-code) que gera arquivos JSP
completos para o **Sankhya Workspace**: dashboards, indicadores, telas de aprovação e aplicações
inteiras de página única — já com as armadilhas da plataforma resolvidas e com segurança tratada
desde a primeira linha.

> **Aviso:** este projeto é independente e **não é um produto oficial da Sankhya**. "Sankhya" é
> marca registrada de seus respectivos donos. Teste tudo em ambiente de homologação antes de
> publicar em produção.

## O que a skill gera

| Arquitetura | Quando | Como funciona |
|---|---|---|
| **Gadget/Dashboard** | Você tem o XML de um componente HTML5 ou quer um indicador num dashboard | `<snk:query>` no servidor, filtros 100% na página, KPIs, gráficos ECharts, tabela DataTables e exportação para Excel a partir de uma única fonte de dados filtrada |
| **Standalone (Action Router)** | Um módulo/portal com várias telas, ou a conversão de um app (React/Node...) para um único JSP | O próprio JSP é o backend: `?action=` devolve JSON (JDBC com bind), a casca é uma SPA com rotas por hash ou abas |

A skill também conhece a API JavaScript nativa do Workspace (`executeQuery`, `openApp`,
`openLevel`, `refreshDetails`, `openPage`) e os tipos de parâmetro do XML de componente.

## Destaques de segurança

- **Usuário sempre da sessão** autenticada (nunca de parâmetro da URL); falha de identificação cai
  em `-1`/`null`, nunca no SUP (`0`).
- **Permissão sempre no servidor**, com o usuário da sessão — com placeholder explícito para você
  plugar o modelo de permissão da sua empresa.
- **Parâmetros validados** antes de entrar no SQL do `<snk:query>`; bind `?` em todo JDBC.
- **Escape por contexto:** helper `js` para strings JavaScript, `escapeJson` para JSON,
  `escapeHtml`/`fn:escapeXml` para HTML, eventos por `data-*` (sem `onclick` com texto).
- **Escrita segura:** só `POST`, permissão conferida no servidor, bloco PL/SQL atômico, transição
  condicionada (sem gravação dupla) e usuário do banco correto para os gatilhos.
- **Bibliotecas atualizadas:** SheetJS pelo CDN oficial (não o pacote `xlsx` do npm, sem manutenção).

E as armadilhas clássicas: posição do `<snk:load/>`, `${}` de template literal avaliado pelo EL,
página entregue em ISO-8859-1, comentários removidos do SQL, `window.location.href` × `.pathname`,
limite de 64 KB por método Java, `ROWNUM` com `ORDER BY`, CLOB na tela, entre outras.

## Instalação

### Opção A — como plugin (marketplace)

Dentro do Claude Code:

```
/plugin marketplace add guilhermyrodrigues/sankhya-jsp-skill
/plugin install components-html-sankhya@sankhya-jsp-skill
```

Ou pelo terminal:

```bash
claude plugin marketplace add guilhermyrodrigues/sankhya-jsp-skill
claude plugin install components-html-sankhya@sankhya-jsp-skill
```

### Opção B — manual

Copie a pasta `skills/components-html-sankhya` para `~/.claude/skills/` (no Windows,
`%USERPROFILE%\.claude\skills\`):

```bash
git clone https://github.com/guilhermyrodrigues/sankhya-jsp-skill.git
cp -r sankhya-jsp-skill/skills/components-html-sankhya ~/.claude/skills/
```

Para usar só num projeto, copie para `.claude/skills/` dentro do projeto.

## Exemplos de pedido

- "Segue o XML do meu componente. Gere o JSP do dashboard de vendas por empresa e vendedor."
- "Crie um indicador de títulos a receber vencidos (TGFFIN) com filtro de período, empresa e
  parceiro, gráfico por faixa de atraso e exportação para Excel."
- "Converta este app React + Node de controle de visitas num único JSP standalone para o Sankhya."
- "Revise este JSP: ele está lendo o usuário da URL e quebra quando a observação tem aspas."

A skill escolhe a arquitetura (ou pergunta, se não estiver claro), parte do template certo e
entrega o arquivo no diretório de trabalho. Ela vai pedir — ou deixar sinalizado — o que só você
sabe: **a regra de permissão da sua empresa** (`<SUA_TABELA_PERMISSAO>` nos templates).

## Estrutura

```
skills/components-html-sankhya/
├── SKILL.md                         regras centrais, processo e checklist
├── references/
│   ├── security.md                  identidade, permissão, escape, escrita, arquivos
│   ├── pitfalls-and-architecture.md armadilhas da plataforma e arquitetura
│   ├── jsp-patterns.md              padrões do Gadget/Dashboard
│   ├── standalone-app-architecture.md  padrão Standalone (Action Router)
│   ├── sankhya-native-api.md        API JavaScript do Workspace
│   └── ui-standards.md              CDNs, filtros, DataTables, ECharts, Excel
└── assets/
    ├── jsp-base-template.jsp        template completo do Gadget/Dashboard
    ├── standalone-app-base-template.jsp  template completo do Standalone
    └── filter-panel-template.jsp    painel de filtros (5 tipos de campo)
```

## Contribuições

Issues e pull requests são bem-vindos — principalmente:

- comportamentos diferentes entre versões do Sankhya (com a versão em que você observou);
- novas armadilhas, com o sintoma e a correção;
- melhorias nos templates que mantenham o checklist da skill.

Não envie código, nomes de tabelas customizadas ou dados de empresas reais: use tabelas nativas
(`TGFCAB`, `TGFPAR`, `TGFFIN`...) ou placeholders.

## Licença

[MIT](LICENSE) © 2026 Guilhermy Rodrigues
