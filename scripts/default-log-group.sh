#!/usr/bin/env bash
# Deja el log group del endpoint DEFAULT de un runtime de AgentCore como lo pide el módulo.
#   ensure: lo crea si falta (AgentCore puede haberlo creado antes) y le pone retención, clave KMS y tags.
#   delete: lo borra; si ya no existe, no es un error.
# Entrada (env): LG_NAME LG_REGION LG_ACCOUNT_ID; ensure además LG_RETENTION_DAYS, LG_TAGS_JSON y, opcional, LG_KMS_KEY_ID.
# Credenciales (opcionales): LG_PROFILE elige el perfil y LG_ROLE_ARN asume el rol desde él, como el provider del Root.
# Sin ellos, usa las credenciales del entorno.
set -euo pipefail

action="${1:?usage: default-log-group.sh ensure|delete}"
: "${LG_NAME:?}" "${LG_REGION:?}" "${LG_ACCOUNT_ID:?}"
logs() { aws logs --region "$LG_REGION" "$@"; }

# Perfil y rol del provider. Las variables de credenciales le ganan al perfil:
# https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-envvars.html
if [[ -n "${LG_PROFILE:-}" ]]; then
  export AWS_PROFILE="$LG_PROFILE"
fi
if [[ -n "${LG_ROLE_ARN:-}" ]]; then
  creds="$(aws sts assume-role --role-arn "$LG_ROLE_ARN" --role-session-name terraform-default-log-group \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)"
  read -r key secret token <<<"$creds"
  export AWS_ACCESS_KEY_ID="$key" AWS_SECRET_ACCESS_KEY="$secret" AWS_SESSION_TOKEN="$token"
  unset AWS_PROFILE
fi

# Falla si las credenciales son de otra cuenta que la del provider.
caller="$(aws sts get-caller-identity --query Account --output text)"
if [[ "$caller" != "$LG_ACCOUNT_ID" ]]; then
  echo "credentials are for account $caller, expected $LG_ACCOUNT_ID" >&2
  exit 1
fi

# Corre un comando y toma como éxito el código de error indicado.
tolerate() {
  local code="$1" out
  shift
  if ! out="$("$@" 2>&1)"; then
    [[ "$out" == *"$code"* ]] || { echo "$out" >&2; return 1; }
  fi
}

case "$action" in
  ensure)
    : "${LG_RETENTION_DAYS:?}" "${LG_TAGS_JSON:?}"
    create=(logs create-log-group --log-group-name "$LG_NAME")
    if [[ -n "${LG_KMS_KEY_ID:-}" ]]; then
      create+=(--kms-key-id "$LG_KMS_KEY_ID")
    fi
    tolerate ResourceAlreadyExistsException "${create[@]}"

    logs put-retention-policy --log-group-name "$LG_NAME" --retention-in-days "$LG_RETENTION_DAYS"
    if [[ -n "${LG_KMS_KEY_ID:-}" ]]; then
      logs associate-kms-key --log-group-name "$LG_NAME" --kms-key-id "$LG_KMS_KEY_ID"
    fi

    arn="$(logs describe-log-groups --log-group-name-prefix "$LG_NAME" \
      --query "logGroups[?logGroupName=='${LG_NAME}'].arn | [0]" --output text)"
    logs tag-resource --resource-arn "${arn%:\*}" --tags "$LG_TAGS_JSON"
    ;;
  delete)
    tolerate ResourceNotFoundException logs delete-log-group --log-group-name "$LG_NAME"
    ;;
  *)
    echo "unknown action: $action" >&2
    exit 2
    ;;
esac
