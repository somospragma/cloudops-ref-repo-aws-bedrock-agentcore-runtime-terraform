# ============================================================================
# Sample Implementation - Configuración del ejemplo
# ============================================================================
# PC-IAC-026: configuración declarativa sin ARNs fijos. role_arn queda vacío y
# locals.tf lo toma del rol que encuentra data.tf por nomenclatura.
# Solo valores ficticios.
# ============================================================================

aws_region  = "us-east-1"
client      = "pragma"
project     = "assistant"
environment = "dev"

agent_runtimes = {
  "support" = {
    description   = "Agente de soporte"
    container_uri = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pragma-assistant-dev-ecr-support:1.0.0"
    role_arn      = "" # Se toma de data.aws_iam_role.agentcore
    network_mode  = "PUBLIC"
    protocol      = "HTTP"

    # Sin endpoint propio: se invoca por DEFAULT, cuyo log group adopta el módulo.
    create_endpoint = false

    environment_variables = {
      LOG_LEVEL = "INFO"
    }

    log_retention_days = 30
  }
}

additional_tags = {
  Owner      = "team-assistant"
  CostCenter = "cc-0001"
}
