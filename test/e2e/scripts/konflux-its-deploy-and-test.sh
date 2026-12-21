#!/bin/bash
# MCP Lifecycle Operator — Konflux ITS deploy & test orchestrator.
#
# Called by the Konflux IntegrationTestScenario pipeline after provisioning
# an ephemeral HyperShift cluster. The script is extended incrementally:
#
#   RHAI-154917  Validate cluster access (this iteration)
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
