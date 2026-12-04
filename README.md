# Módulo Terraform: AWS Bedrock AgentCore Runtime

## Descripción

Módulo de Referencia Terraform para el despliegue y gestión de Amazon Bedrock AgentCore Runtime. Proporciona un entorno de ejecución containerizado seguro, escalable y completamente administrado para agentes de IA con soporte para múltiples protocolos (MCP, HTTP, A2A), autenticación JWT y redes VPC.

### ¿Qué es Amazon Bedrock AgentCore Runtime?

Amazon Bedrock AgentCore Runtime es un servicio serverless que proporciona un entorno de hosting seguro para desplegar agentes de IA con ejecución containerizada, aislamiento de sesiones en microVMs, soporte de protocolos MCP/HTTP/A2A, autenticación JWT/IAM y gestión del ciclo de vida.

## Diagrama de Arquitectura

![Arquitectura AWS Bedrock AgentCore Runtime](./generated-diagrams/bedrock-agentcore-architecture.png)

## Estructura del Módulo

```
terraform-aws-bedrock-agentcore-runtime/
├── .gitignore
├── CHANGELOG.md
├── README.md
├── data.tf
├── locals.tf
├── main.tf
├── outputs.tf
├── providers.tf
├── variables.tf
├── versions.tf
├── scripts/
│   └── default-log-group.sh   # adopta el log group del endpoint DEFAULT
├── tests/
│   └── default_log_group.tftest.hcl
└── sample/
    ├── README.md
    ├── data.tf
    ├── locals.tf
    ├── main.tf
    ├── outputs.tf
    ├── providers.tf
    ├── terraform.tfvars
    └── variables.tf
```

## Uso

```hcl
module "bedrock_agentcore" {
  source  = "git::https://github.com/org/terraform-aws-bedrock-agentcore-runtime.git?ref=v2.0.0"

  providers = {
    aws.project = aws.principal
  }

  client      = var.client
  project     = var.project
  environment = var.environment

  agent_runtimes = local.agent_runtimes_transformed
}
```

## Inputs

| Variable | Tipo | Requerido | Default | Descripción |
|----------|------|-----------|---------|-------------|
| `client` | `string` | Sí | - | Nombre del cliente (2-20 chars, minúsculas) |
| `project` | `string` | Sí | - | Nombre del proyecto (2-30 chars, minúsculas) |
| `environment` | `string` | Sí | - | Entorno: `dev`, `qa`, `pdn` |
| `agent_runtimes` | `map(object)` | No | `{}` | Mapa de configuraciones de AgentCore Runtimes |
| `additional_tags` | `map(string)` | No | `{}` | Tags adicionales para todos los recursos |
| `enable_encryption` | `bool` | No | `true` | Cifrado habilitado (forzado a true) |
| `kms_key_id` | `string` | No | `null` | ARN o alias de clave KMS |
| `enable_logging` | `bool` | No | `true` | Habilitar logging en CloudWatch |
| `log_retention_days` | `number` | No | `30` | Retención de logs en días |
| `cli_credentials` | `object` | No | `{}` | Perfil (`profile`) y rol a asumir (`role_arn`) de la CLI que adopta el log group DEFAULT; los mismos del provider del Root. Vacíos, usa las credenciales del entorno |

### Atributos destacados de `agent_runtimes`

| Atributo | Tipo | Requerido | Default | Descripción |
|----------|------|-----------|---------|-------------|
| `role_arn` | `string` | Sí | - | ARN del rol IAM (inyectado desde Seguridad, PC-IAC-023) |
| `platform_version` | `string` | No | `null` (API: `V1`) | Versión de plataforma: `V1` o `V2`. Controla cómo AgentCore arranca el agente |

#### `platform_version` (V1 | V2)

Controla cómo AgentCore Runtime arranca el agente:

- Cuando se **omite** (`null`): aplica el default del API — `V1` al crear un runtime nuevo, y el valor actual se conserva al actualizar (sin diff).
- **`V2`**: restaura cada instancia desde un snapshot preparado, lo que mantiene cold starts consistentes sin importar el tamaño de la imagen y habilita facturación por uso.

Consideraciones al usar `V2`:

- Las operaciones de create/update tardan **minutos** en vez de segundos (los timeouts del recurso ya son de 30m).
- `environment_variables` tiene un **límite de tamaño total menor** que en `V1`.
- Disponibilidad **limitada a un subconjunto de regiones**.
- El argumento es **actualizable in-place** (el API soporta mover un runtime entre `V1` y `V2`).

Ver [Platform versions](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/runtime-how-it-works.html#runtime-platform-versions) en la documentación de AWS.

### Estructura de `agent_runtimes`

```hcl
agent_runtimes = {
  "agent-key" = {
    description      = string           # Descripción del agente
    container_uri    = string           # URI de imagen ECR (opcional si code_configuration)
    role_arn         = string           # ARN del rol IAM (OBLIGATORIO, PC-IAC-023)
    network_mode     = string           # "PUBLIC" o "VPC" (default: "PUBLIC")
    protocol         = string           # "MCP", "HTTP" o "A2A" (default: "MCP")
    platform_version = string           # "V1" o "V2" (opcional; default API: V1)
    create_endpoint  = bool             # Crear endpoint (default: true)
    code_configuration = object({...})  # Alternativa a container_uri
    vpc_config       = object({...})    # Requerido si network_mode = "VPC"
    environment_variables = map(string) # Variables de entorno
    jwt_authorizer   = object({...})    # Autenticación JWT (opcional)
    lifecycle_config = object({...})    # Timeouts de sesión (default: 900s/28800s)
    allowed_headers  = list(string)     # Headers HTTP permitidos
    additional_tags  = map(string)      # Tags específicos del runtime
  }
}
```

## Outputs

| Output | Tipo | Descripción |
|--------|------|-------------|
| `agent_runtime_ids` | `map(string)` | Mapa de keys a IDs de runtime |
| `agent_runtime_arns` | `map(string)` | Mapa de keys a ARNs de runtime |
| `agent_runtime_versions` | `map(string)` | Mapa de keys a versiones |
| `endpoint_arns` | `map(string)` | Mapa de keys a ARNs de endpoints |
| `workload_identity_arns` | `map(string)` | Mapa de keys a ARNs de workload identity |
| `agent_runtime_configurations` | `map(object)` | Resumen consolidado (id, arn, version, endpoint_arn) |
| `log_group_default_endpoint_names` | `map(string)` | Mapa de keys al nombre del log group del endpoint DEFAULT |
| `log_group_default_endpoint_arns` | `map(string)` | Mapa de keys al ARN del log group del endpoint DEFAULT |

## Requisitos

| Requisito | Versión |
|-----------|---------|
| Terraform | >= 1.5.0 (>= 1.7.0 para `terraform test`) |
| AWS Provider | >= 6.68.0, < 7.0.0 |
| AWS CLI | v2, en la máquina que corre Terraform |

La CLI la usa `scripts/default-log-group.sh` (ver Decisiones de Diseño, punto 5). La CLI no ve las credenciales
del provider: el Root le pasa las mismas en `cli_credentials` (perfil y rol a asumir). Además de los permisos para
crear el runtime, la identidad que despliega necesita sobre `/aws/bedrock-agentcore/runtimes/*`:
`logs:CreateLogGroup`, `logs:PutRetentionPolicy`, `logs:AssociateKmsKey`, `logs:TagResource` y
`logs:DeleteLogGroup`; además `logs:DescribeLogGroups`, que se concede sobre `log-group:*`. El chequeo de cuenta
usa `sts:GetCallerIdentity`, que no necesita permiso. Con clave KMS, la política de la clave
debe dejar usarla a `logs.<región>.amazonaws.com`.

## Pruebas

```bash
terraform init -backend=false
terraform test
```

`tests/default_log_group.tftest.hcl` corre `plan` con el provider simulado, sin credenciales. Comprueba el nombre y
el ARN del log group DEFAULT, que un cambio de retención o de clave vuelva a aplicar su configuración, que un
endpoint propio conserve su log group y que sin runtimes no haya nada que adoptar. Los provisioners no corren en el
plan: el script se prueba con un `apply` en una cuenta.

El ejemplo se valida con `terraform validate` en `sample/`.

## Cumplimiento PC-IAC

| Regla | Descripción | Implementación |
|-------|-------------|----------------|
| PC-IAC-001 | Estructura de Módulo | 10 archivos raíz + 8 archivos en sample/, más `scripts/` (log group DEFAULT) y `tests/` (PC-IAC-018) |
| PC-IAC-002 | Variables | Todas con type, description y validation. map(object) para for_each |
| PC-IAC-003 | Nomenclatura | Patrón `{client}-{project}-{env}-agentcore-{key}` en locals.tf. Replace a `_` por restricción API |
| PC-IAC-004 | Etiquetas | Tags con merge(), Name explícito, additional_tags expuesto |
| PC-IAC-005 | Providers | configuration_aliases = [aws.project] en versions.tf |
| PC-IAC-007 | Outputs | Granulares (IDs, ARNs), con description obligatorio |
| PC-IAC-010 | For_Each | for_each en todos los recursos con map(object) |
| PC-IAC-011 | Data Sources | Solo data sources genéricos permitidos en el módulo |
| PC-IAC-020 | Seguridad | Cifrado forzado, role_arn inyectado externamente |
| PC-IAC-023 | Responsabilidad Única | Solo recursos intrínsecos a AgentCore. Sin IAM roles/policies |

## Decisiones de Diseño

### 1. Nomenclatura con replace("-", "_")

El nombre del recurso `agentRuntimeName` se construye siguiendo el patrón PC-IAC-003 (`{client}-{project}-{environment}-agentcore-{key}`) pero los guiones se reemplazan por underscores (`_`) debido a la restricción de la API de AWS que solo permite el patrón `[a-zA-Z][a-zA-Z0-9_]{0,47}`. El tag `Name` mantiene la nomenclatura estándar con guiones.

### 2. role_arn obligatorio (PC-IAC-023)

El módulo no crea roles IAM internamente. El `role_arn` es un campo obligatorio que debe ser inyectado desde el dominio de Seguridad. Esto cumple con el principio de Responsabilidad Única y la separación de dominios (PC-IAC-022).

### 3. Cifrado forzado (PC-IAC-020)

La variable `enable_encryption` está forzada a `true` mediante validación. No es posible desplegar recursos sin cifrado.

### 4. Patrón de transformación en sample/ (PC-IAC-026)

El directorio `sample/` sigue el flujo: `terraform.tfvars → variables.tf → data.tf → locals.tf → main.tf`. Los IDs dinámicos (como `role_arn`) se declaran vacíos en tfvars y se inyectan desde data sources en `locals.tf`.

### 5. Log group del endpoint DEFAULT adoptado con la CLI

AgentCore crea el log group `/aws/bedrock-agentcore/runtimes/<runtime id>-DEFAULT` al crear el runtime, así que un
`aws_cloudwatch_log_group` con ese nombre falla en el primer `apply` con `ResourceAlreadyExistsException`. No se
puede importar, porque su nombre depende del id del runtime, que se conoce después del `apply`, y ningún recurso del
provider fija retención o clave en un log group que no administra.

Por eso el módulo lo adopta con dos `terraform_data` que corren `scripts/default-log-group.sh`:

- `default_log_group` lo crea si falta, le pone retención, clave KMS y tags, y lo borra en el `destroy`. Se
  reemplaza si cambia el id del runtime.
- `default_log_group_settings` vuelve a aplicar retención, clave y tags cuando cambian, sin recrear el log group.

La CLI no recibe las credenciales del provider, así que el módulo le pasa las de `cli_credentials`: con `profile`
usa ese perfil y con `role_arn` asume ese rol desde él, como un provider con `profile` y `assume_role`. Se guardan
en el `input` del `terraform_data` porque el provisioner de `destroy` solo lee `self`; cambiarlas actualiza ese
`input` sin recrear nada. El script falla si las credenciales de la CLI son de otra cuenta que la del provider. Como la retención y la clave
del log group DEFAULT las aplica el script, Checkov ya no las ve en el plan (CKV_AWS_158 y CKV_AWS_66 solo cubren el
log group del endpoint propio); las pruebas comprueban que el script las recibe.
