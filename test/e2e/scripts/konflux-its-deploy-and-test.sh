#!/bin/bash
# MCP Lifecycle Operator — Konflux ITS deploy & test orchestrator.
#
# Called by the Konflux IntegrationTestScenario pipeline after provisioning
# an ephemeral HyperShift cluster. The script is extended incrementally:
#
#   RHAI-154917  Validate cluster access
#   RHAI-154919  Deploy the operator (cert-manager, CRDs, make deploy)
#   RHAI-154920  Run e2e tests
#   RHAI-154921  Deploy via RHOAI / module operator
#
# USAGE:
#   MCPLO_IMAGE=quay.io/opendatahub/odh-mcp-lifecycle-operator@sha256:... \
#     ./test/e2e/scripts/konflux-its-deploy-and-test.sh
#
# ENV (required):
#   MCPLO_IMAGE      Operator image to deploy (usually from Konflux SNAPSHOT).
#   KUBECONFIG       Path to the target cluster's kubeconfig.
#
# ENV (optional):
#   ARTIFACT_DIR     Where logs and test artifacts are written (default: ./_artifacts).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
cd "${PROJECT_ROOT}"

ARTIFACT_DIR="${ARTIFACT_DIR:-${PROJECT_ROOT}/_artifacts}"
mkdir -p "${ARTIFACT_DIR}"

# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------
if [[ -z "${MCPLO_IMAGE:-}" ]]; then
  echo "ERROR: MCPLO_IMAGE is not set" >&2
  exit 1
fi

if [[ -z "${KUBECONFIG:-}" ]]; then
  echo "ERROR: KUBECONFIG is not set" >&2
  exit 1
fi

echo "============================================"
echo "  MCP Lifecycle Operator — Konflux ITS"
echo "============================================"
echo "  MCPLO_IMAGE:   ${MCPLO_IMAGE}"
echo "  KUBECONFIG:    ${KUBECONFIG}"
echo "  ARTIFACT_DIR:  ${ARTIFACT_DIR}"
echo "============================================"
echo ""

# ---------------------------------------------------------------------------
# Verify cluster access
# ---------------------------------------------------------------------------
echo ">>> Verifying cluster access..."
oc whoami | tee "${ARTIFACT_DIR}/cluster-access.log"
echo ""

echo ">>> Cluster nodes:"
oc get nodes -o wide | tee -a "${ARTIFACT_DIR}/cluster-access.log"
echo ""

echo ">>> Cluster version:"
oc get clusterversion | tee -a "${ARTIFACT_DIR}/cluster-access.log"
echo ""

echo ">>> Cluster access verified successfully."
echo ""

# ---------------------------------------------------------------------------
# Deploy cert-manager
# ---------------------------------------------------------------------------
echo ">>> Installing cert-manager..."
make -f Makefile-ocp.mk deploy-certmanager 2>&1 | tee "${ARTIFACT_DIR}/cert-manager-install.log"
echo ">>> cert-manager installed successfully."
echo ""

# ---------------------------------------------------------------------------
# Deploy operator
# ---------------------------------------------------------------------------
echo ">>> Installing CRDs..."
make -f Makefile-ocp.mk install IMG="${MCPLO_IMAGE}" 2>&1 | tee "${ARTIFACT_DIR}/operator-install.log"
echo ">>> CRDs installed."
echo ""

echo ">>> Creating operator namespace..."
kubectl create namespace mcp-lifecycle-operator-system --dry-run=client -o yaml | kubectl apply -f -

echo ">>> Deploying operator with image ${MCPLO_IMAGE}..."
make -f Makefile-ocp.mk deploy IMG="${MCPLO_IMAGE}" 2>&1 | tee "${ARTIFACT_DIR}/operator-deploy.log"
echo ""

echo ">>> Waiting for operator rollout..."
kubectl rollout status deployment/mcp-lifecycle-operator-controller-manager \
  -n mcp-lifecycle-operator-system --timeout=120s 2>&1 | tee -a "${ARTIFACT_DIR}/operator-deploy.log"
echo ">>> Operator deployed successfully."
echo ""

# ---------------------------------------------------------------------------
# Run e2e tests (by profile, matching the Jenkins quality gates)
# ---------------------------------------------------------------------------
for profile in sanity tier1 tier2 tier3; do
  echo ">>> Running e2e profile: ${profile}..."
  go test -tags=e2e ./test/e2e/ -count=1 -timeout 1h -profile="${profile}" \
    2>&1 | tee "${ARTIFACT_DIR}/e2e-${profile}.log"
  echo ">>> Profile ${profile} passed."
  echo ""
done
echo ">>> All e2e profiles passed."
