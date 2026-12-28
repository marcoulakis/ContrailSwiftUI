# Contrail: roadmap

Plano de trabalho do Contrail: o que falta, o que já foi combinado, idiomas, melhorias, extras e o backend na AWS.

**Legenda:** ⬜ a fazer · 🟨 em andamento · ✅ feito

---

## 1. Precisa ser feito

- ⬜ **Licença do repo:** MIT, GPL ou todos os direitos reservados.
- ⬜ **Bug do callsign da Aegean:** "A3 0701" vira `AEE3` em vez de `AEE701`, e o rastreamento ao vivo não encontra o voo. O teste que falha é `LiveTrackerTests.testCallsignCandidates`.
- ⬜ **Pinturas reais:** o `MockLiveryProvider` só cobre a família A320. A350, 787 e outros aparecem brancos.
- ⬜ **Commits assinados** (SSH), para o selo "Verified".
- ⬜ **Requisitos da App Store:**
  - ⬜ manifesto de privacidade (`PrivacyInfo.xcprivacy`);
  - ⬜ revisar o uso dos logos das companhias;
  - ⬜ excluir a conta dentro do app, obrigatório quando houver login;
  - ⬜ política de privacidade publicada.
- ⬜ **Fim da chave própria:** hoje cada usuário precisa da própria chave da AeroDataBox. O backend resolve isso (seção 6).
- ✅ README com imagens

## 2. Combinado e adiado

- ⬜ Servidor de push (APNs): alertas e Live Activity com o app fechado (fases B2 e B3)
- ⬜ FlightAware AeroAPI como fonte opcional (fase B6)
- ⬜ Servidor real de pinturas (fase B4)
- ⬜ Aba **Friends** (fase B5)
- ⬜ Buscar horários reais de voos passados dentro do app
- ⬜ Texto de verificação da ANAC indo para *Note* nos voos *Not Boarded*

## 3. Idiomas

- ⬜ **String Catalogs** (`Localizable.xcstrings`) no app, nos widgets e na Live Activity.
- ⬜ **Idiomas:**

  | Idioma | Ordem |
  |---|---|
  | Inglês | base |
  | Português do Brasil, português de Portugal | primeiro |
  | Espanhol, francês, alemão, italiano, grego | primeiro |
  | Japonês | depois |
  | Árabe | depois, com layout da direita para a esquerda |

- ⬜ **Plurais pelo catálogo:** hoje "1 flight / 2 flights" é montado à mão no código.
- ⬜ **Datas, números e unidades pela língua do aparelho:** "7 Dec 2025", "10.557 km".
- ⬜ **Mensagens do servidor traduzidas:** os alertas push saem na língua do usuário (o app informa o idioma ao backend).
- ⬜ **Ficha da App Store** traduzida.
- **O que não traduz:** a linha "PASSPORT • PASS • PASAPORTE" fica como está, porque faz parte do design.

## 4. Pode melhorar

- ⬜ Passport e Delay Report com fontes que acompanham o tamanho de texto do sistema.
- ⬜ O padrão de quem instala do zero deixa de ser *Simulated* e passa a ser o backend.
- ⬜ Testes de interface e de visual nas telas novas: Passport, Delay Report e Aircraft Stats.
- ⬜ Cachear o formatador de datas dos voos antigos.
- ⬜ Sincronizar os voos entre iPhone e iPad pelo iCloud (CloudKit), detalhes na seção 6.

## 5. Cerejas do bolo 🍒

- ⬜ **Escanear o cartão de embarque** (código de barras IATA): preenche voo, data, assento, classe e código de reserva.
- ⬜ **Passaporte como imagem** holográfica para compartilhar, tipo "Wrapped" do ano.
- ⬜ Carimbos por país e conquistas.
- ⬜ Globo 3D com todas as rotas voadas.
- ⬜ Siri e Atalhos ("qual meu portão?").
- ⬜ Complicação no Apple Watch.
- ⬜ Widget do passaporte.
- ⬜ Vibração no pouso e na mudança de portão.

---

## 6. Backend e infraestrutura na AWS

### O que o backend faz

O backend cuida só do que precisa de servidor. Voos e reservas continuam no aparelho.

1. **Intermediário dos dados de voo:**
   - As chaves da AeroDataBox e da FlightAware ficam no servidor, então ninguém precisa da própria chave.
   - Uma resposta guardada em cache serve todos os usuários do mesmo voo, economizando a cota da API.
2. **Vigia de voos:**
   - Consulta só os voos que alguém acompanha.
   - O ritmo se adapta: a cada 10 min perto do voo, de hora em hora nas 24 h antes e duas vezes por dia fora disso.
   - Detecta mudanças de portão, atraso, embarque, decolagem, pouso, esteira e cancelamento.
3. **Push:**
   - Alertas comuns pelo APNs.
   - Atualizações da Live Activity com o app fechado, com a posição do avião vinda do adsb.lol durante o voo.
   - *Push-to-start* para abrir a Live Activity sozinha antes do embarque.
4. **Pinturas:** imagens por companhia e modelo, servidas por CDN.
5. **Friends (depois):** login, amizades e compartilhamento de voos.

> **Privacidade:** o servidor recebe só número do voo, data e os tokens de push. Código de reserva, bilhete e assento nunca saem do aparelho.

### Arquitetura

```mermaid
flowchart LR
    App[iPhone<br>Contrail] -->|HTTPS| CF[CloudFront + WAF]
    CF --> APIGW[API Gateway<br>HTTP API]
    APIGW -->|JWT| COG[Cognito<br>Sign in with Apple]
    APIGW --> API[Lambda api]
    API --> DDB[(DynamoDB)]

    SCHED[EventBridge Scheduler<br>a cada 1 min] --> PLAN[Lambda agendador]
    PLAN --> Q1[[SQS vigia]]
    Q1 --> WATCH[Lambda vigia]
    WATCH -->|consulta| EXT[AeroDataBox<br>FlightAware<br>adsb.lol]
    WATCH --> DDB
    WATCH -->|mudou| Q2[[SQS push]]
    Q2 --> PUSH[Lambda push]
    PUSH -->|HTTP/2| APNS[APNs<br>alertas e Live Activity]
    APNS --> App

    S3[(S3 pinturas)] --> CF
    SM[Secrets Manager] -.-> WATCH
    SM -.-> PUSH
```

### Serviços e por quê

| Peça | Serviço | Motivo |
|---|---|---|
| API | API Gateway HTTP API + Lambda | Barato, escala sozinho, sem servidor ligado |
| Login | Cognito com Sign in with Apple | Só para Friends e sincronização; o resto funciona com um ID anônimo do aparelho |
| Banco | DynamoDB em tabela única, com TTL | Leitura por chave (voo + data), cache que expira sozinho, custo quase zero com pouco uso |
| Agendamento | EventBridge Scheduler (1 min) + índice `nextPollAt` | Cada voo é consultado uma vez, por mais usuários que o acompanhem |
| Filas | SQS (vigia e push), com fila de mensagens com erro | Repetição automática e controle do ritmo de chamadas às APIs |
| Push | Lambda chamando o APNs direto por HTTP/2 com chave `.p8` | O SNS não lida bem com o tipo de push da Live Activity |
| Segredos | Secrets Manager | Nenhuma chave fica no código nem no app |
| Pinturas | S3 + CloudFront | Imagens em cache perto do usuário |
| Proteção | WAF com limite por IP e por usuário | Impede que alguém esgote a cota da API |
| Observabilidade | CloudWatch (logs, métricas, alarmes), X-Ray, AWS Budgets | Alarmes de erro, de cota da API e de gasto |
| Infraestrutura | AWS CDK, com ambientes `dev` e `prod` | Tudo versionado no repo |
| Deploy | GitHub Actions com OIDC | Sem chaves da AWS guardadas no GitHub |
| Região | `eu-west-1` ou `eu-central-1` | Perto do usuário; dá para replicar depois |

### Linguagem

- **Swift (recomendado):** usaria o runtime oficial de Swift para Lambda, com um pacote compartilhado `ContrailCore` contendo `FlightSnapshot`, a lógica de status e atraso e o parser do AeroDataBox. App e servidor usariam o mesmo código.
- **Alternativa, TypeScript:** tem mais exemplos prontos na AWS, mas os modelos ficariam duplicados.

### Tabela DynamoDB (esboço)

| Chave principal | Chave de ordenação | Conteúdo |
|---|---|---|
| `FLIGHT#<número>#<data>` | `STATE` | último retrato do voo, `nextPollAt`, fonte, TTL |
| `FLIGHT#…` | `WATCH#<deviceId>` | quem acompanha e quais alertas quer |
| `DEVICE#<id>` | `PROFILE` | token APNs, idioma, fuso, unidades |
| `DEVICE#<id>` | `LA#<activityId>` | token de push da Live Activity |
| `USER#<sub>` | `FRIEND#<sub>` | amizades (fase Friends) |

### Endpoints

| Método | Caminho | Faz |
|---|---|---|
| `GET` | `/flights?number=&date=` | Consulta, passando pelo cache |
| `POST` / `DELETE` | `/watch` | Acompanhar ou parar de acompanhar um voo |
| `PUT` | `/device` | Token APNs, idioma e preferências |
| `PUT` | `/live-activity` | Token da Live Activity de um voo |
| `GET` | `/liveries/{airline}/{aircraft}` | Pintura do avião |
| `DELETE` | `/account` | Apaga tudo (exigência da App Store) |

### Mudanças no app

- ⬜ Nova fonte **Contrail Cloud**, que passa a ser o padrão. *Simulated* e chave própria continuam como opções.
- ⬜ Registro do token APNs e envio do token de cada Live Activity.
- ⬜ Acompanhar e parar de acompanhar os voos no servidor ao adicionar ou apagar um voo.
- ⬜ Os alertas locais atuais continuam como reserva sem internet ou sem servidor.

### Sincronizar entre aparelhos

**Recomendado: CloudKit** (SwiftData + iCloud) em vez da AWS. É privado, de graça e não deixa dados pessoais no servidor. A AWS fica só para push, dados de voo e Friends.

### Custo estimado

| Item | Custo |
|---|---|
| AWS em uso pessoal ou com poucos usuários | cerca de US$ 0 a 5 por mês; Lambda, DynamoDB e API Gateway quase cabem no nível gratuito |
| APIs de voo (AeroDataBox, FlightAware) | o custo de verdade; por isso o cache compartilhado e o alarme de gasto |
| Apple Developer Program | US$ 99 por ano; necessário para o APNs |

### Fases

| Fase | Entrega | Status |
|---|---|---|
| **B0** | Conta AWS com MFA, Budgets e CDK. Ambiente `dev`. GitHub Actions com OIDC. | ⬜ |
| **B1** | Intermediário dos dados de voo com cache. O app deixa de exigir chave. | ⬜ |
| **B2** | Vigia de voos + push de alertas (portão, atraso, cancelamento, pouso, esteira), traduzidos. | ⬜ |
| **B3** | Live Activity por push, com posição do adsb.lol e *push-to-start*. | ⬜ |
| **B4** | Pinturas reais no S3 + CloudFront. | ⬜ |
| **B5** | Sign in with Apple + Friends. Exclusão de conta. | ⬜ |
| **B6** | Fonte FlightAware opcional e troca automática de fonte se uma falhar. | ⬜ |

---

## Ordem sugerida

1. Licença e bug do callsign.
2. Idiomas: preparar o String Catalog agora custa menos do que depois.
3. B0 → B1 → B2: o backend começa a valer a pena aqui.
4. B3, a Live Activity com o app fechado.
5. Cerejas: escanear o cartão de embarque e compartilhar o passaporte.
6. B4 a B6 e a App Store.
