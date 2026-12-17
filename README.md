# Лабораторні роботи 1–2 — REST API у Microsoft Azure

## Опис застосунку

REST API на Node.js (`Express` + `pg` + `ioredis`) для роботи з користувачами та постами у PostgreSQL із cache-aside кешуванням у Redis.

### Ендпоінти
- `GET /` — інформація про сервіс, версія (`APP_VERSION`) і статус кешу (`cache_enabled`, `cache_ttl_seconds`)
- `GET /health` — перевірка доступності API, PostgreSQL (`SELECT 1`) і стану Redis
- `GET /api/users`, `GET /api/users/:id`, `POST /api/users`, `DELETE /api/users/:id` — операції над користувачами
- `GET /api/posts` — список останніх 50 постів з авторами (кешується в Redis за схемою cache-aside, заголовок `X-Cache: HIT | MISS | BYPASS`)
- `GET /api/posts/:id`, `POST /api/posts` — читання одного поста та створення нового поста
- `GET /api/cache/stats`, `POST /api/cache/reset` — діагностичні метрики кешу та `pg_stat_database`

## Публічна адреса

Актуальна публічна адреса через **Azure Application Gateway**:

- `http://104.46.15.101`
- Перевірка стану: `http://104.46.15.101/health`
- API користувачів: `http://104.46.15.101/api/users`
- API постів: `http://104.46.15.101/api/posts`

Після повторного розгортання через `terraform apply` адресу можна отримати командою:

```bash
cd terraform
terraform output -raw public_url
```

> Примітка: контейнери `api-service` і `redis`, а також база даних PostgreSQL не мають публічних адрес і доступні лише всередині приватної віртуальної мережі `lab-vnet`.

## Архітектура (Microsoft Azure)

- **Вхідний трафік:** `azurerm_application_gateway` (`Standard_v2`) з публічним IP (`pip-appgw`) у підмережі `snet-appgw` (`10.0.1.0/24`) маршрутизує трафік на внутрішній HTTPS-ingress (`443`) Container App із health probe на `/health`.
- **Застосунок:** `azurerm_container_app` (`api-service`, `Consumption`, `0.25 vCPU`, `0.5 GiB`, масштабування `1–4` екземпляри за середнім CPU `60%`) у приватному `azurerm_container_app_environment` (`internal_load_balancer_enabled = true`) у делегованій підмережі `snet-aca` (`10.0.2.0/23`, `Microsoft.App/environments`).
- **Кеш:** приватний контейнер `azurerm_container_app.redis` (`redis:7-alpine`, внутрішній TCP ingress `6379`) у `lab-env`.
- **База даних:** `azurerm_postgresql_flexible_server` у делегованій приватній підмережі `snet-db` (`10.0.4.0/24`), `public_network_access_enabled = false`, доступ за іменем через `azurerm_private_dns_zone`.
- **Мережева ізоляція (NSG):**
  - `nsg-db` дозволяє вхідний трафік на порт `5432` з підмережі застосунку `snet-aca` та блокує доступ з `snet-appgw` й інтернету.
  - `nsg-aca` приймає HTTPS (`443`) із підмережі `snet-appgw` та блокує вхідний трафік із `snet-db` й інтернету.
- **Моніторинг та алерти:** `azurerm_monitor_diagnostic_setting.appgw` (логи доступу Application Gateway у Log Analytics `lab-logs-eu`), `azurerm_portal_dashboard.lab` із 5 графіками та `azurerm_monitor_metric_alert.high_cpu` (CPU > 70%, email через `azurerm_monitor_action_group.email`, адреса в `terraform.tfvars`).
- **CI/CD (GitHub Actions + OIDC):** при push у `main` workflow автентифікується в Azure через User-Assigned Managed Identity та Federated Identity Credential (без статичних ключів доступу), збирає образ із тегом `${{ github.sha }}`, публікує його в ACR і оновлює `api-service`.

## Документація лабораторної роботи 2

- [docs/AUTOSCALING.md](docs/AUTOSCALING.md) — політика автоскейлінгу, cooldown, хронологія прогону та панель моніторингу
- [docs/LOADTEST.md](docs/LOADTEST.md) — сценарій `k6`, команда запуску та підсумковий звіт
- [docs/ALERTS.md](docs/ALERTS.md) — правило сповіщення, фактичний час спрацьовування й оцінка реакції
- [docs/CACHE.md](docs/CACHE.md) — схема cache-aside, порівняння «без кешу / з кешем», аналіз актуальності даних
- [loadtest/README.md](loadtest/README.md) — інструкція запуску навантажувального тесту

## Структура проєкту

```text
.
├── .github/
│   └── workflows/
│       └── deploy.yml
├── docs/
│   ├── ALERTS.md
│   ├── AUTOSCALING.md
│   ├── CACHE.md
│   └── LOADTEST.md
├── loadtest/
│   ├── README.md
│   └── script.js
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── database.tf
│   ├── app.tf
│   ├── monitoring.tf
│   ├── oidc.tf
│   └── outputs.tf
├── .dockerignore
├── .gitignore
├── compose.yaml
├── Dockerfile
├── index.js
├── package.json
├── package-lock.json
└── README.md
```
