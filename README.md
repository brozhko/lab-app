# Лабораторна робота 1 — Розгортання REST API в Microsoft Azure

## Опис застосунку

REST API на Node.js (`Express` + `pg`) для керування списком користувачів у PostgreSQL.

### Ендпоінти
- `GET /` — інформація про сервіс та версія (`APP_VERSION` — хеш коміту при деплої через CI/CD)
- `GET /health` — перевірка доступності сервісу та з'єднання з PostgreSQL (`200 OK` або `503 Service Unavailable`)
- `GET /api/users` — отримання списку користувачів із бази даних
- `POST /api/users` — створення користувача (`{"name": "...", "email": "..."}`)
- `DELETE /api/users/:id` — видалення користувача за ID

## Публічна адреса

Публічною точкою входу є **Azure Application Gateway** (`terraform output -raw public_url`).
Після розгортання через `terraform apply` виведіть адресу командою:

```bash
cd terraform
terraform output -raw public_url
```

> Примітка: контейнер `api-service` та база даних PostgreSQL не мають публічних адрес і доступні лише всередині приватної віртуальної мережі `lab-vnet`.

## Архітектура (Microsoft Azure)

- **Вхідний трафік:** `azurerm_application_gateway` (`Standard_v2`) з публічним IP (`pip-appgw`) у підмережі `snet-appgw` (`10.0.1.0/24`) маршрутизує трафік на внутрішній HTTPS-ingress (`443`) Container App із health probe на `/health`.
- **Застосунок:** `azurerm_container_app` (`Consumption` workload profile) у приватному `azurerm_container_app_environment` (`internal_load_balancer_enabled = true`) у делегованій підмережі `snet-aca` (`10.0.2.0/23`, `Microsoft.App/environments`). Образ завантажується з приватного реєстру `azurerm_container_registry` через User-Assigned Managed Identity (`AcrPull`), без admin-паролів.
- **База даних:** `azurerm_postgresql_flexible_server` у делегованій приватній підмережі `snet-db` (`10.0.4.0/24`), `public_network_access_enabled = false`, доступ за іменем через `azurerm_private_dns_zone`.
- **Мережева ізоляція (NSG):**
  - `nsg-db` дозволяє вхідний трафік на порт `5432` з підмережі застосунку `snet-aca` та блокує доступ з `snet-appgw` й інтернету (без блокування службового трафіку Azure).
  - `nsg-aca` приймає HTTPS (`443`) із підмережі `snet-appgw` та блокує вхідний трафік із `snet-db` й інтернету.
- **CI/CD (GitHub Actions + OIDC):** при push у `main` workflow автентифікується в Azure через User-Assigned Managed Identity та Federated Identity Credential (без статичних ключів доступу), збирає образ із тегом `${{ github.sha }}`, публікує його в ACR і оновлює `api-service`.

## Структура проєкту

```text
.
├── .github/
│   └── workflows/
│       └── deploy.yml
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── database.tf
│   ├── app.tf
│   ├── oidc.tf
│   └── outputs.tf
├── .dockerignore
├── .gitignore
├── compose.yaml
├── Dockerfile
├── index.js
├── package.json
└── README.md
```

## Локальний запуск (Docker Compose)

```bash
docker compose up --build -d
```

Перевірка збереження даних після `docker compose down`:

```bash
curl -X POST http://localhost:3000/api/users \
  -H "Content-Type: application/json" \
  -d '{"name":"Pavlo","email":"pavlo@example.com"}'

docker compose down
docker compose up -d
curl http://localhost:3000/api/users
```

## Розгортання в хмарі (Terraform)

1. Створіть `terraform/terraform.tfvars` (файл у `.gitignore`):
   ```hcl
   db_password = "StrongPassword123!"
   ```
2. Застосуйте інфраструктуру (потрібна активна сесія `az login`):
   ```bash
   cd terraform
   terraform init
   terraform apply
   ```
3. Налаштуйте змінні репозиторію в GitHub (`Settings → Secrets and variables → Actions → Variables`) зі значень `terraform output`:
   - `AZURE_CLIENT_ID` (`terraform output -raw azure_client_id`)
   - `AZURE_TENANT_ID` (`terraform output -raw azure_tenant_id`)
   - `AZURE_SUBSCRIPTION_ID` (`terraform output -raw azure_subscription_id`)
   - `ACR_NAME` (`terraform output -raw acr_name`)
   - `ACR_LOGIN_SERVER` (`terraform output -raw acr_login_server`)
4. Для повного видалення всіх ресурсів після захисту:
   ```bash
   cd terraform
   terraform destroy
   ```
