# Pruebas del módulo sin credenciales: plan con el provider simulado (Terraform >= 1.7).
# Los provisioners no corren en el plan, así que el script no se ejecuta.

mock_provider "aws" {
  alias = "project"

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime" {
    override_during = plan
    defaults = {
      agent_runtime_id = "pragma_assistant_dev_agentcore_support-AbCdEf1234"
    }
  }
}

variables {
  client      = "pragma"
  project     = "assistant"
  environment = "dev"

  agent_runtimes = {
    support = {
      container_uri      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pragma-assistant-dev-ecr-support:1.0.0"
      role_arn           = "arn:aws:iam::123456789012:role/pragma-assistant-dev-agentcore-role"
      protocol           = "HTTP"
      create_endpoint    = false
      kms_key_id         = "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000"
      log_retention_days = 90
    }
  }

  additional_tags = {
    Owner = "team-assistant"
  }
}

run "default_log_group_is_adopted" {
  command = plan

  assert {
    condition     = terraform_data.default_log_group["support"].input.name == "/aws/bedrock-agentcore/runtimes/pragma_assistant_dev_agentcore_support-AbCdEf1234-DEFAULT"
    error_message = "El log group DEFAULT se llama como lo crea AgentCore: <runtime id>-DEFAULT."
  }

  assert {
    condition     = terraform_data.default_log_group["support"].input.arn == "arn:aws:logs:us-east-1:123456789012:log-group:/aws/bedrock-agentcore/runtimes/pragma_assistant_dev_agentcore_support-AbCdEf1234-DEFAULT"
    error_message = "El ARN del log group DEFAULT se arma con la partición, la región y la cuenta del provider."
  }

  assert {
    condition     = output.log_group_default_endpoint_names["support"] == terraform_data.default_log_group["support"].input.name
    error_message = "La salida del nombre del log group DEFAULT se mantiene."
  }
}

run "default_log_group_settings_follow_the_config" {
  command = plan

  assert {
    condition = (
      contains(terraform_data.default_log_group_settings["support"].triggers_replace, 90) &&
      contains(terraform_data.default_log_group_settings["support"].triggers_replace, "arn:aws:kms:us-east-1:123456789012:key/00000000-0000-0000-0000-000000000000")
    )
    error_message = "Cambiar la retención o la clave vuelve a aplicar la configuración del log group DEFAULT."
  }
}

run "custom_endpoint_keeps_its_log_group" {
  command = plan

  variables {
    agent_runtimes = {
      support = {
        container_uri      = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pragma-assistant-dev-ecr-support:1.0.0"
        role_arn           = "arn:aws:iam::123456789012:role/pragma-assistant-dev-agentcore-role"
        protocol           = "HTTP"
        create_endpoint    = true
        log_retention_days = 30
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.agent_runtime_endpoint) == 1 && length(terraform_data.default_log_group) == 1
    error_message = "Con endpoint propio, su log group lo crea el módulo y el DEFAULT se adopta igual."
  }
}

run "no_runtimes_no_log_groups" {
  command = plan

  variables {
    agent_runtimes = {}
  }

  assert {
    condition     = length(terraform_data.default_log_group) == 0 && length(terraform_data.default_log_group_settings) == 0
    error_message = "Sin runtimes no hay log groups que adoptar."
  }
}

run "cli_uses_the_root_credentials" {
  command = plan

  variables {
    cli_credentials = {
      profile  = "dev"
      role_arn = "arn:aws:iam::123456789012:role/deploy"
    }
  }

  assert {
    condition     = terraform_data.default_log_group["support"].input.profile == "dev" && terraform_data.default_log_group["support"].input.role_arn == "arn:aws:iam::123456789012:role/deploy"
    error_message = "El script recibe el perfil y el rol del Root, también para el destroy."
  }
}

run "cli_without_credentials_uses_the_environment" {
  command = plan

  assert {
    condition     = terraform_data.default_log_group["support"].input.profile == "" && terraform_data.default_log_group["support"].input.role_arn == ""
    error_message = "Sin cli_credentials, el script usa las credenciales del entorno."
  }
}

run "rejects_a_role_that_is_not_an_arn" {
  command = plan

  variables {
    cli_credentials = {
      role_arn = "deploy"
    }
  }

  expect_failures = [var.cli_credentials]
}
