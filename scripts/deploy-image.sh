#!/usr/bin/env bash
set -Eeuo pipefail

# Script escolhido para o item 5 da prova:
# faz deploy de uma nova imagem em um Deployment Kubernetes, aguarda o rollout
# terminar e restaura a imagem anterior automaticamente se algo falhar.
#
# Decisao: preferi essa opcao porque ela demonstra uma rotina comum de operacao
# em Kubernetes e conversa diretamente com a estrategia de tags imutaveis no GHCR.
# O rollback salva explicitamente as imagens atuais antes da alteracao, entao a
# recuperacao nao depende apenas do historico interno do Deployment.

NAMESPACE="${NAMESPACE:-realworld}"
DEPLOYMENT="${DEPLOYMENT:-realworld-api}"
APP_CONTAINER="${APP_CONTAINER:-api}"
INIT_CONTAINER="${INIT_CONTAINER:-migrate}"
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-180s}"

usage() {
  cat <<USAGE
Uso:
  $0 ghcr.io/gabslin/vaga-api:<tag>

Variaveis opcionais:
  NAMESPACE        Namespace do Deployment. Padrao: ${NAMESPACE}
  DEPLOYMENT       Nome do Deployment. Padrao: ${DEPLOYMENT}
  APP_CONTAINER    Nome do container da API. Padrao: ${APP_CONTAINER}
  INIT_CONTAINER   Nome do initContainer de migrations. Padrao: ${INIT_CONTAINER}
  ROLLOUT_TIMEOUT  Tempo maximo do rollout. Padrao: ${ROLLOUT_TIMEOUT}

Exemplo:
  $0 ghcr.io/gabslin/vaga-api:main-42-abcdef1234567890abcdef1234567890abcdef12
USAGE
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

NEW_IMAGE="${1:-}"

if [[ -z "${NEW_IMAGE}" ]]; then
  usage >&2
  exit 1
fi

if ! command -v kubectl >/dev/null 2>&1; then
  echo "Erro: kubectl nao encontrado no PATH." >&2
  exit 1
fi

DEPLOYMENT_REF="deployment/${DEPLOYMENT}"

echo "Validando acesso ao Deployment ${DEPLOYMENT_REF} no namespace ${NAMESPACE}..."
kubectl -n "${NAMESPACE}" get "${DEPLOYMENT_REF}" >/dev/null

PREVIOUS_APP_IMAGE="$(
  kubectl -n "${NAMESPACE}" get "${DEPLOYMENT_REF}" \
    -o jsonpath="{.spec.template.spec.containers[?(@.name=='${APP_CONTAINER}')].image}"
)"

PREVIOUS_INIT_IMAGE="$(
  kubectl -n "${NAMESPACE}" get "${DEPLOYMENT_REF}" \
    -o jsonpath="{.spec.template.spec.initContainers[?(@.name=='${INIT_CONTAINER}')].image}"
)"

if [[ -z "${PREVIOUS_APP_IMAGE}" ]]; then
  echo "Erro: container ${APP_CONTAINER} nao encontrado no Deployment." >&2
  exit 1
fi

if [[ -z "${PREVIOUS_INIT_IMAGE}" ]]; then
  echo "Erro: initContainer ${INIT_CONTAINER} nao encontrado no Deployment." >&2
  exit 1
fi

rollback() {
  echo "Rollout falhou. Restaurando imagens anteriores..."
  echo "  ${APP_CONTAINER}: ${PREVIOUS_APP_IMAGE}"
  echo "  ${INIT_CONTAINER}: ${PREVIOUS_INIT_IMAGE}"

  patch_images "${PREVIOUS_APP_IMAGE}" "${PREVIOUS_INIT_IMAGE}"

  kubectl -n "${NAMESPACE}" rollout status "${DEPLOYMENT_REF}" \
    --timeout="${ROLLOUT_TIMEOUT}"

  echo "Rollback concluido."
}

patch_images() {
  local app_image="$1"
  local init_image="$2"

  kubectl -n "${NAMESPACE}" patch "${DEPLOYMENT_REF}" --type strategic -p "{
    \"spec\": {
      \"template\": {
        \"spec\": {
          \"containers\": [
            {\"name\": \"${APP_CONTAINER}\", \"image\": \"${app_image}\"}
          ],
          \"initContainers\": [
            {\"name\": \"${INIT_CONTAINER}\", \"image\": \"${init_image}\"}
          ]
        }
      }
    }
  }"
}

echo "Imagem atual da API: ${PREVIOUS_APP_IMAGE}"
echo "Imagem atual das migrations: ${PREVIOUS_INIT_IMAGE}"
echo "Aplicando nova imagem: ${NEW_IMAGE}"

patch_images "${NEW_IMAGE}" "${NEW_IMAGE}"

if kubectl -n "${NAMESPACE}" rollout status "${DEPLOYMENT_REF}" --timeout="${ROLLOUT_TIMEOUT}"; then
  echo "Deploy concluido com sucesso."
  kubectl -n "${NAMESPACE}" get pods -l app.kubernetes.io/name="${DEPLOYMENT}" -o wide
else
  rollback
  exit 1
fi
