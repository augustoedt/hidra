# Sessão nos sockets (Channels autenticados) — etapas 1, 2, 3 e 5 na v0.1.1; etapa 4 pendente

## Resumo

- **Status:** etapas 1, 2, 3 e 5 concluídas e revisadas na branch `fix/sessao-socket` (v0.1.1,
  [changelog](../CHANGELOG.md)). **Etapa 4 pendente** para a próxima versão: o front gerado
  voltar ao login com `session_expired`, distinguir `session_unavailable` e o ponta a ponta com o
  front. Fluxo usado: cada etapa num commit, revisão, correções em commits novos.
- **Problema:** o `UserSocket` gerado (`hidra.typescript.install`) valida o token só no `connect`.
  O `RpcChannel` executa com o `ash_actor` guardado na conexão: depois de logout, vencimento do
  token, suspensão ou troca de papel, um socket já aberto continua agindo com o ator antigo. O
  LiveView não tem o problema (relê a conta a cada evento, `Hidra.Access.Session.reload_active`).
  A spec 03 promete que o logout vale "no HTTP e no socket", e o teste gerado só cobria o token
  revogado antes de conectar.
- **Princípio:** o Hidra dá o mecanismo de sessão (validade, revogação, conta e papel atuais,
  derrubar a conexão); o produto decide o que fazer quando a sessão cai.
- **Fora desta etapa:** contratos de RPC mais rígidos, cobertura do OpenAPI para rotas próprias e
  derrubar na hora todas as sessões de uma conta (suspensão, troca de papel; hoje valem no comando
  seguinte), que pede plano próprio.

Detalhes abaixo só para quem vai executar.

## Etapas

1. **Revalidação a cada mensagem.** `Hidra.Account.SocketSession` (`hidra_accounts`):
   `connect` valida o token como o HTTP (`Hidra.Account.Token.user`) e guarda no socket só a
   identificação da sessão (`jti`, `sub`, vencimento), nunca o JWT; `revalidate` confere o
   vencimento, o token ainda guardado e não revogado (token resource do AshAuthentication, pelo
   `jti`) e relê a conta pelo `get_by_subject` (com o rbac, papel recarregado e suspensa
   recusada), atualizando `ash_actor` e `ash_tenant`. O `UserSocket` e o `RpcChannel` gerados
   usam os dois; sessão inválida encerra o canal com erro de sessão. Testes no projeto gerado:
   revogado, vencido e suspenso depois de conectar são recusados no comando seguinte; papel
   trocado vale no comando seguinte; o socket não guarda o token.
2. **Desconexão imediata no logout.** `id/1` do socket por sessão (`"socket_session:<jti>"`) e o
   `DELETE /api/session` derruba essa conexão na hora. Teste: logout fecha o socket aberto.
3. **Channels próprios.** Regra de uso (e cópia na skill): todo `handle_in` começa com
   `SocketSession.revalidate/1`. Avaliar uma regra do Credo para `handle_in` que usa o ator sem
   revalidar (heurística; pode ficar para depois).
4. **Ponta a ponta.** Cenário com Docker e front: socket aberto, sessão revogada, comando
   recusado e o front tratando a sessão encerrada (volta ao login).
   Da revisão da etapa 1: distinguir sessão comprovadamente inválida (`session_expired`) de não
   ter conseguido verificar (banco fora, `session_unavailable`), para o front não apagar a sessão
   numa falha de infraestrutura.
5. **Documentação e versão.** Spec 03, ADR 0024 e checkpoint dizem o comportamento real;
   changelog com o trecho exato para projetos já gerados (o gerador não sobrescreve
   `UserSocket`/`RpcChannel` existentes); versão `v0.1.1`.
