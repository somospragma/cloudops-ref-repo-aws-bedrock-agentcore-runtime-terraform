# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed
- El log group del endpoint DEFAULT ya no hace fallar el primer apply con `ResourceAlreadyExistsException`: AgentCore lo crea junto con el runtime, así que un script (`scripts/default-log-group.sh`, que corre `terraform_data`) lo crea si falta y le aplica retención, clave KMS y tags. Requiere la CLI de AWS, que corre con el perfil y el rol de `cli_credentials`.

### Added
- `cli_credentials` (perfil y rol a asumir) para que la CLI del log group DEFAULT use la misma identidad que el provider del Root.
- Pruebas con `terraform test` y provider simulado en `tests/` (PC-IAC-018).
- `sample/terraform.tfvars`, versionado con valores ficticios (PC-IAC-001).
- Soporte para `platform_version` (`V1`|`V2`) en `agent_runtimes`, que controla cómo AgentCore arranca el agente. `V2` restaura cada instancia desde un snapshot preparado (cold starts consistentes, facturación por uso). Cuando se omite, aplica el default del API: `V1` al crear y el valor actual se conserva al actualizar.

### Changed
- Elevado el pin mínimo del provider AWS a `>= 6.68.0` (versión que añade el argumento `platform_version` al recurso `aws_bedrockagentcore_agent_runtime`).
- **BREAKING**: `role_arn` es ahora obligatorio en `agent_runtimes` (PC-IAC-023). Los roles IAM deben crearse en el dominio de Seguridad.
- **BREAKING**: Eliminada creación automática de roles IAM (`aws_iam_role`, `aws_iam_role_policy`) del módulo.
- **BREAKING**: Eliminados outputs `iam_role_arns` e `iam_role_names`.
- **BREAKING**: `environment` ahora acepta `dev`, `qa`, `pdn` en lugar de `dev`, `staging`, `prod`.
- Agregado `configuration_aliases = [aws.project]` en `versions.tf` (PC-IAC-005).
- Activados tags en todos los recursos con `merge()` y `Name` explícito (PC-IAC-004).
- Agregadas validaciones faltantes en `kms_key_id`, `enable_logging` (PC-IAC-002).
- Descomentada validación de keys de `agent_runtimes`.
- Simplificado output `agent_runtime_configurations` para exponer solo IDs, ARNs y versions (PC-IAC-007).
- Reestructurado `sample/` con patrón de transformación PC-IAC-026.
- Eliminado directorio `examples/` (PC-IAC-001 solo permite `sample/`).

### Added
- `sample/locals.tf` con transformaciones e inyección dinámica de role_arn.
- `sample/data.tf` con data source para obtener IAM role por nomenclatura.
- `sample/providers.tf` con configuración de provider separada.
- Comentarios de referencia PC-IAC en todos los archivos.

### Removed
- `aws_iam_role.agent_runtime` resource.
- `aws_iam_role_policy.agent_runtime` resource.
- Data sources `aws_caller_identity`, `aws_region`, `aws_partition` (ya no necesarios).
- Directorio `examples/`.
- Outputs `iam_role_arns`, `iam_role_names`.

## [1.0.0] - 2025-01-15

### Added
- Initial release of Terraform AWS Bedrock AgentCore Runtime module
- Support for AWS Provider >= 6.24.0
- Complete enterprise-grade module structure
- Production-ready examples and documentation

[Unreleased]: https://github.com/org/terraform-aws-bedrock-agentcore-runtime/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/org/terraform-aws-bedrock-agentcore-runtime/releases/tag/v1.0.0
