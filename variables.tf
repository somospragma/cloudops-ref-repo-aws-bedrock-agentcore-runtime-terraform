# ============================================================================
# Amazon Bedrock AgentCore Runtime - Variables
# ============================================================================
# PC-IAC-002: Todas las variables declaran type, description y validation.
# PC-IAC-023: role_arn es obligatorio (inyectado desde dominio de Seguridad).
# ============================================================================

# Variables de Gobernanza (PC-IAC-002 Sec. 3)
variable "client" {
  description = "Client name for resource naming and tagging. Used as part of the naming convention: {client}-{project}-{environment}-{resource}"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{2,20}$", var.client))
    error_message = "Client name must be 2-20 characters, lowercase letters, numbers, and hyphens only."
  }

  validation {
    condition     = !can(regex("^-|-$", var.client))
    error_message = "Client name cannot start or end with a hyphen."
  }
}

variable "project" {
  description = "Project name for resource naming and tagging. Used as part of the naming convention: {client}-{project}-{environment}-{resource}"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{2,30}$", var.project))
    error_message = "Project name must be 2-30 characters, lowercase letters, numbers, and hyphens only."
  }

  validation {
    condition = !contains([
      "aws", "amazon", "bedrock", "agentcore", "runtime"
    ], var.project)
    error_message = "Project name cannot be a reserved AWS service name."
  }
}

variable "environment" {
  description = "Environment name (dev, qa, pdn). Used for resource naming, tagging, and environment-specific configurations"
  type        = string

  validation {
    condition     = contains(["dev", "qa", "pdn", "prod"], var.environment)
    error_message = "Environment must be one of: dev, qa, pdn, prod."
  }
}

# Agent Runtimes Configuration (PC-IAC-002 Sec. 4.1 - map(object) para for_each)
variable "agent_runtimes" {
  description = "Map of Bedrock AgentCore Runtimes to create. role_arn is required and must be injected from the Security domain (PC-IAC-023)."
  type = map(object({
    description      = optional(string, "Bedrock AgentCore Runtime")
    container_uri    = optional(string)
    role_arn         = string
    network_mode     = optional(string, "PUBLIC")
    protocol         = optional(string, "MCP")
    platform_version = optional(string)
    create_endpoint  = optional(bool, true)
    endpoint_version = optional(string)

    code_configuration = optional(object({
      entry_point   = list(string)
      runtime       = string
      s3_bucket     = string
      s3_prefix     = string
      s3_version_id = optional(string)
    }))

    vpc_config = optional(object({
      security_groups = list(string)
      subnets         = list(string)
    }))

    environment_variables = optional(map(string), {})

    jwt_authorizer = optional(object({
      discovery_url    = string
      allowed_audience = optional(list(string))
      allowed_clients  = optional(list(string))
    }))

    lifecycle_config = optional(object({
      idle_timeout = optional(number, 900)
      max_lifetime = optional(number, 28800)
      }), {
      idle_timeout = 900
      max_lifetime = 28800
    })

    allowed_headers = optional(list(string))
    additional_tags = optional(map(string), {})

    # Logging Configuration
    kms_key_id         = optional(string)
    log_retention_days = optional(number, 30)
  }))
  default = {}

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes : can(regex("^[a-z0-9-]{3,63}$", k))
    ])
    error_message = "Agent runtime keys must be 3-63 characters, lowercase letters, numbers, and hyphens only."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      can(regex("^arn:aws:iam::\\d{12}:role/.+$", v.role_arn))
    ])
    error_message = "role_arn must be a valid IAM role ARN (arn:aws:iam::<account>:role/<name>)."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.container_uri != null || v.code_configuration != null
    ])
    error_message = "Each agent runtime must have either container_uri or code_configuration specified."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      contains(["PUBLIC", "VPC"], v.network_mode)
    ])
    error_message = "Network mode must be either PUBLIC or VPC."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.protocol == null || contains(["HTTP", "MCP", "A2A"], v.protocol)
    ])
    error_message = "Protocol must be one of: HTTP, MCP, A2A."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      contains(["V1", "V2"], coalesce(v.platform_version, "V1"))
    ])
    error_message = "platform_version must be either V1 or V2. Omit it to keep the AWS default (V1 on create; existing value retained on update)."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.network_mode != "VPC" || v.vpc_config != null
    ])
    error_message = "VPC configuration is required when network_mode is VPC."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.code_configuration == null || contains(["PYTHON_3_10", "PYTHON_3_11", "PYTHON_3_12", "PYTHON_3_13"], try(v.code_configuration.runtime, ""))
    ])
    error_message = "Code runtime must be one of: PYTHON_3_10, PYTHON_3_11, PYTHON_3_12, PYTHON_3_13."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.lifecycle_config == null || (
        try(v.lifecycle_config.idle_timeout, 0) >= 60 &&
        try(v.lifecycle_config.idle_timeout, 0) <= 28800 &&
        try(v.lifecycle_config.max_lifetime, 0) >= 60 &&
        try(v.lifecycle_config.max_lifetime, 0) <= 28800 &&
        try(v.lifecycle_config.idle_timeout, 0) <= try(v.lifecycle_config.max_lifetime, 0)
      )
    ])
    error_message = "Lifecycle timeouts must be between 60 and 28800 seconds, and idle_timeout must be <= max_lifetime."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      contains([
        1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731,
        1096, 1827, 2192, 2557, 2922, 3288, 3653, 0
      ], v.log_retention_days)
    ])
    error_message = "log_retention_days must be a valid CloudWatch logs retention period."
  }

  validation {
    condition = alltrue([
      for k, v in var.agent_runtimes :
      v.kms_key_id == null || can(regex("^(arn:aws:kms:|alias/)", v.kms_key_id))
    ])
    error_message = "kms_key_id must be a valid KMS key ARN or alias."
  }
}

# Additional Tags (PC-IAC-004)
variable "additional_tags" {
  description = "Additional tags to apply to all resources beyond the base tags"
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for k, v in var.additional_tags : can(regex("^[A-Za-z0-9+\\-=._:/@]{1,128}$", k))
    ])
    error_message = "Tag keys must be 1-128 characters and contain only valid characters."
  }

  validation {
    condition = alltrue([
      for k, v in var.additional_tags : can(regex("^[A-Za-z0-9+\\-=._:/@\\s]{0,256}$", v))
    ])
    error_message = "Tag values must be 0-256 characters and contain only valid characters."
  }

  validation {
    condition     = !contains(keys(var.additional_tags), "Name")
    error_message = "Name tag is automatically managed and cannot be overridden."
  }
}

# Credenciales de la CLI que adopta el log group DEFAULT (scripts/default-log-group.sh).
# La CLI no ve las credenciales del provider: se le pasan las mismas que usa el Root.
variable "cli_credentials" {
  description = "Perfil y rol que usa la CLI de AWS del script del log group DEFAULT; deben ser los del provider del Root. Vacíos, la CLI usa las credenciales del entorno."
  type = object({
    profile  = optional(string, "")
    role_arn = optional(string, "")
  })
  default = {}

  validation {
    condition     = var.cli_credentials.role_arn == "" || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.cli_credentials.role_arn))
    error_message = "cli_credentials.role_arn must be empty or an IAM role ARN."
  }
}

# Encryption Configuration (PC-IAC-020)
variable "enable_encryption" {
  description = "Enable encryption for all resources (always true for security compliance)"
  type        = bool
  default     = true

  validation {
    condition     = var.enable_encryption == true
    error_message = "Encryption must be enabled for security compliance."
  }
}
