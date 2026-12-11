# Ligar o login (Google e e-mail) e o backup na AWS

São 5 passos, uns 30 minutos no total. Custo: o login é grátis até 10 mil pessoas por mês;
o backup no S3 custa centavos por mês. O endereço com HTTPS usa o serviço gratuito sslip.io
(dá para trocar por um domínio próprio depois).

## 1. Abrir as portas 80 e 443 do servidor (2 min)
Console da AWS → **EC2** → **Instâncias** → clique na instância → aba **Segurança** → clique no
**grupo de segurança** → **Editar regras de entrada** → confira que existem:
- HTTP, porta 80, origem `0.0.0.0/0`
- HTTPS, porta 443, origem `0.0.0.0/0`

## 2. Ligar o HTTPS (3 min)
No servidor, cole:
```
sudo bash /opt/pje-app/src/deploy/atualizar.sh
sudo bash /opt/pje-app/src/deploy/ativar_https.sh
```
No fim aparece `HTTPS ligado: https://52-67-160-198.sslip.io`. Guarde esse endereço (sem o `https://`).

## 3. Criar o login do Google (10 min)
1. Abra <https://console.cloud.google.com/>, crie um projeto chamado **Digníssimo Estagiário**.
2. Menu **APIs e serviços** → **Tela de permissão OAuth** (ou "Google Auth Platform") → tipo **Externo** →
   nome do app "Digníssimo Estagiário", seu e-mail de suporte →
   em **Domínios autorizados**, adicione `amazoncognito.com` → salve. Depois clique em **Publicar app**.
3. **Credenciais** (ou "Clientes") → **Criar credenciais** → **ID do cliente OAuth** → tipo **Aplicativo da Web**:
   - **Origens JavaScript autorizadas**: `https://dignissimo-estagiario.auth.sa-east-1.amazoncognito.com`
   - **URIs de redirecionamento autorizados**:
     `https://dignissimo-estagiario.auth.sa-east-1.amazoncognito.com/oauth2/idpresponse`
4. Copie o **ID do cliente** e a **Chave secreta do cliente** (vai usar no passo 4).

> Se no passo 4 a AWS disser que o prefixo `dignissimo-estagiario` já existe, escolha outro (ex.
> `dignissimo-laura`) e troque nos dois endereços acima.

## 4. Criar o login e o backup na AWS (5 min)
1. Console da AWS, região **América do Sul (São Paulo) sa-east-1** → **CloudFormation** → **Criar pilha** →
   **Com novos recursos**.
2. **Fazer upload de um arquivo de modelo** → escolha `deploy/aws/dignissimo.yaml` (baixe do GitHub:
   repositório → pasta `deploy/aws` → arquivo → botão de download).
3. Nome da pilha: **dignissimo**. Parâmetros:
   - `EnderecoWeb`: o endereço do passo 2 (ex. `52-67-160-198.sslip.io`)
   - `GoogleClientId` e `GoogleClientSecret`: os do passo 3
   - `PrefixoDominioLogin`: deixe `dignissimo-estagiario` (ou o que usou no passo 3)
4. Avance, marque **"Estou ciente de que o AWS CloudFormation pode criar recursos do IAM com nomes
   personalizados"** e **Enviar**. Espere ficar `CREATE_COMPLETE` (1 a 2 minutos).

## 5. Ligar o servidor ao login e ao backup (3 min)
1. **EC2** → **Instâncias** → marque a instância → **Ações** → **Segurança** → **Modificar função do IAM** →
   escolha **dignissimo-servidor** → **Atualizar função do IAM**.
   *Se já havia outra função ali*, mantenha a dela e anexe a política que aparece em **Saídas** →
   `PoliticaServidor` da pilha (IAM → Funções → a função → Adicionar permissões).
2. No servidor, cole:
```
sudo bash /opt/pje-app/src/deploy/configurar_login.sh
```
No fim aparece `Pronto! O app já mostra a tela de entrada.`

## Depois
- **Você** entra primeiro (Google ou e-mail): os perfis que já existem passam para a sua conta,
  porque o app ainda tem a chave de acesso guardada. Quem entrar depois começa com uma conta vazia.
- Para trabalhar em escritório: **Perfil → sua conta → Convidar advogado**. A pessoa entra com o
  e-mail convidado e aceita o convite (ou digita o código).
- Backups ficam 60 dias em S3 → bucket `dignissimo-backups-...` → pasta `backups/`.
- A chave de acesso antiga continua valendo como acesso de administração.
