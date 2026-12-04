# ============================================================================
# Amazon Bedrock AgentCore Runtime - Data Sources
# ============================================================================
# PC-IAC-011: Los data sources de búsqueda de recursos deben declararse
# en el Módulo Raíz (IaC Root), no en el Módulo de Referencia.
# Solo se permiten data sources genéricos (aws_region, aws_partition, etc.).
# ============================================================================

# Arman el ARN del log group DEFAULT y la cuenta contra la que el script valida las credenciales (main.tf).
data "aws_region" "current" {
  provider = aws.project
}

data "aws_caller_identity" "current" {
  provider = aws.project
}

data "aws_partition" "current" {
  provider = aws.project
}
