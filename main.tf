# ============================================================================
# Amazon Bedrock AgentCore Runtime - Main Resources
# ============================================================================
# PC-IAC-023: Solo recursos intrínsecos al servicio AgentCore.
# Los roles IAM deben ser creados en el dominio de Seguridad e inyectados
# mediante la variable role_arn en cada entrada de agent_runtimes.
# ============================================================================

# Agent Runtime
resource "aws_bedrockagentcore_agent_runtime" "this" {
  for_each = var.agent_runtimes

  # PC-IAC-003: Nomenclatura estándar con replace por restricción de API AWS.
  # agentRuntimeName solo acepta [a-zA-Z][a-zA-Z0-9_]{0,47}
  agent_runtime_name = replace("${local.name_prefix}-agentcore-${each.key}", "-", "_")
  description        = each.value.description
  role_arn           = each.value.role_arn

  # Platform version (V1|V2). Cuando es null, aplica el default del API (V1 en
  # create; el valor actual se conserva en update). V2 arranca cada instancia
  # restaurando un snapshot preparado.
  platform_version = each.value.platform_version

  # Agent Runtime Artifact Configuration
  agent_runtime_artifact {
    dynamic "container_configuration" {
      for_each = each.value.container_uri != null ? [1] : []
      content {
        container_uri = each.value.container_uri
      }
    }

    dynamic "code_configuration" {
      for_each = each.value.code_configuration != null ? [each.value.code_configuration] : []
      content {
        entry_point = code_configuration.value.entry_point
        runtime     = code_configuration.value.runtime

        code {
          s3 {
            bucket     = code_configuration.value.s3_bucket
            prefix     = code_configuration.value.s3_prefix
            version_id = code_configuration.value.s3_version_id
          }
        }
      }
    }
  }

  # Network Configuration
  network_configuration {
    network_mode = each.value.network_mode

    dynamic "network_mode_config" {
      for_each = each.value.network_mode == "VPC" && each.value.vpc_config != null ? [each.value.vpc_config] : []
      content {
        security_groups = network_mode_config.value.security_groups
        subnets         = network_mode_config.value.subnets
      }
    }
  }

  # Environment Variables
  environment_variables = each.value.environment_variables

  # Authorization Configuration
  dynamic "authorizer_configuration" {
    for_each = each.value.jwt_authorizer != null ? [each.value.jwt_authorizer] : []
    content {
      custom_jwt_authorizer {
        discovery_url    = authorizer_configuration.value.discovery_url
        allowed_audience = authorizer_configuration.value.allowed_audience
        allowed_clients  = authorizer_configuration.value.allowed_clients
      }
    }
  }

  # Lifecycle Configuration
  lifecycle_configuration {
    idle_runtime_session_timeout = each.value.lifecycle_config.idle_timeout
    max_lifetime                 = each.value.lifecycle_config.max_lifetime
  }

  # Protocol Configuration
  dynamic "protocol_configuration" {
    for_each = each.value.protocol != null ? [1] : []
    content {
      server_protocol = each.value.protocol
    }
  }

  # Request Header Configuration
  dynamic "request_header_configuration" {
    for_each = each.value.allowed_headers != null ? [1] : []
    content {
      request_header_allowlist = each.value.allowed_headers
    }
  }

  # PC-IAC-004: Tag Name explícito + additional_tags.
  # Los tags transversales (Client, Project, Environment, ManagedBy) se
  # inyectan vía default_tags del provider desde el Root (PC-IAC-004 Sec. 2).
  tags = merge(
    { Name = "${local.name_prefix}-agentcore-${each.key}" },
    var.additional_tags
  )

  provider = aws.project
}

# CloudWatch Log Group for Agent Runtime DEFAULT endpoint
# AgentCore crea este log group ({agent_runtime_id}-DEFAULT) al crear el runtime, así que un
# aws_cloudwatch_log_group fallaba siempre con ResourceAlreadyExistsException. Su nombre depende del id del
# runtime, que se conoce después del apply: no se puede importar (el id de un import se conoce en el plan) y
# ningún recurso del provider fija retención o KMS en un log group que no administra. El script lo crea si
# falta, le pone retención, clave KMS y tags, y lo borra en el destroy. Necesita la CLI de AWS; corre con el perfil
# y el rol de var.cli_credentials, que el Root iguala a los de su provider.
resource "terraform_data" "default_log_group" {
  for_each = var.agent_runtimes

  # Un runtime nuevo es un log group nuevo: se borra el anterior y se crea el nuevo.
  triggers_replace = [aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id]

  # El provisioner de destroy solo puede leer self.
  input = {
    name       = "${local.log_group_prefix}/${aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id}-DEFAULT"
    arn        = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_prefix}/${aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id}-DEFAULT"
    region     = data.aws_region.current.region
    account_id = data.aws_caller_identity.current.account_id
    profile    = var.cli_credentials.profile
    role_arn   = var.cli_credentials.role_arn
  }

  provisioner "local-exec" {
    command = "bash \"${path.module}/scripts/default-log-group.sh\" ensure"
    environment = {
      LG_NAME           = self.input.name
      LG_REGION         = self.input.region
      LG_ACCOUNT_ID     = self.input.account_id
      LG_PROFILE        = self.input.profile
      LG_ROLE_ARN       = self.input.role_arn
      LG_RETENTION_DAYS = each.value.log_retention_days
      LG_KMS_KEY_ID     = each.value.kms_key_id == null ? "" : each.value.kms_key_id
      LG_TAGS_JSON      = jsonencode(merge({ Name = self.input.name }, var.additional_tags))
    }
  }

  provisioner "local-exec" {
    when    = destroy
    command = "bash \"${path.module}/scripts/default-log-group.sh\" delete"
    environment = {
      LG_NAME       = self.input.name
      LG_REGION     = self.input.region
      LG_ACCOUNT_ID = self.input.account_id
      LG_PROFILE    = self.input.profile
      LG_ROLE_ARN   = self.input.role_arn
    }
  }
}

# Vuelve a aplicar retención, clave KMS y tags cuando cambian, sin recrear ni borrar el log group.
resource "terraform_data" "default_log_group_settings" {
  for_each = var.agent_runtimes

  triggers_replace = [
    terraform_data.default_log_group[each.key].input.name,
    each.value.log_retention_days,
    each.value.kms_key_id,
    var.additional_tags,
  ]

  provisioner "local-exec" {
    command = "bash \"${path.module}/scripts/default-log-group.sh\" ensure"
    environment = {
      LG_NAME           = terraform_data.default_log_group[each.key].input.name
      LG_REGION         = terraform_data.default_log_group[each.key].input.region
      LG_ACCOUNT_ID     = terraform_data.default_log_group[each.key].input.account_id
      LG_PROFILE        = terraform_data.default_log_group[each.key].input.profile
      LG_ROLE_ARN       = terraform_data.default_log_group[each.key].input.role_arn
      LG_RETENTION_DAYS = each.value.log_retention_days
      LG_KMS_KEY_ID     = each.value.kms_key_id == null ? "" : each.value.kms_key_id
      LG_TAGS_JSON      = jsonencode(merge({ Name = terraform_data.default_log_group[each.key].input.name }, var.additional_tags))
    }
  }
}

# CloudWatch Log Group for Agent Runtime custom endpoint
# El nombre del log group sigue el patrón {agent_runtime_id}-{endpoint_name}.
resource "aws_cloudwatch_log_group" "agent_runtime_endpoint" {
  for_each = {
    for key, config in var.agent_runtimes : key => config
    if config.create_endpoint
  }

  name              = "${local.log_group_prefix}/${aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id}-${local.endpoint_names[each.key]}"
  retention_in_days = each.value.log_retention_days
  kms_key_id        = each.value.kms_key_id

  # PC-IAC-004: Tag Name explícito + additional_tags.
  tags = merge(
    { Name = "${local.log_group_prefix}/${aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id}-${local.endpoint_names[each.key]}" },
    var.additional_tags
  )

  provider = aws.project
}

# Agent Runtime Endpoints
resource "aws_bedrockagentcore_agent_runtime_endpoint" "this" {
  for_each = {
    for key, config in var.agent_runtimes : key => config
    if config.create_endpoint
  }

  name                  = local.endpoint_names[each.key]
  agent_runtime_id      = aws_bedrockagentcore_agent_runtime.this[each.key].agent_runtime_id
  agent_runtime_version = each.value.endpoint_version
  description           = "Endpoint for ${each.key} agent runtime"

  # PC-IAC-004: Tag Name explícito + additional_tags.
  tags = merge(
    { Name = "${local.name_prefix}-endpoint-${each.key}" },
    var.additional_tags
  )

  # Asegurar que los log groups existan antes de que el endpoint lo necesite
  depends_on = [
    terraform_data.default_log_group_settings,
    aws_cloudwatch_log_group.agent_runtime_endpoint
  ]

  provider = aws.project
}
