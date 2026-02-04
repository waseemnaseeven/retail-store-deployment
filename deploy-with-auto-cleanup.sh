#!/usr/bin/env bash

# ═══════════════════════════════════════════════════════════
# 🚀 RETAIL STORE DEPLOYMENT WITH AUTO-CLEANUP
# ═══════════════════════════════════════════════════════════
# This script deploys the infrastructure and automatically
# destroys it after a specified time to prevent unnecessary costs.
# ═══════════════════════════════════════════════════════════

set -euo pipefail  # Exit on error, undefined variables, pipe failures

# Configuration
readonly CLEANUP_MINUTES=10  # Change to 360 for 6 hours in production
readonly CLEANUP_SECONDS=$((CLEANUP_MINUTES * 60))
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_FILE="${SCRIPT_DIR}/deployment.log"
readonly UPDATE_INTERVAL=120  # Progress update every 2 minutes

# Calculate destroy time (portable for Linux and macOS)
if date -d "+${CLEANUP_MINUTES} minutes" '+%Y-%m-%d %H:%M:%S' &>/dev/null; then
    # GNU date (Linux)
    readonly DESTROY_TIME=$(date -d "+${CLEANUP_MINUTES} minutes" '+%Y-%m-%d %H:%M:%S')
else
    # BSD date (macOS)
    readonly DESTROY_TIME=$(date -v+${CLEANUP_MINUTES}M '+%Y-%m-%d %H:%M:%S')
fi

# Global flag for cleanup cancellation
CLEANUP_CANCELLED=false

# ═══════════════════════════════════════════════════════════
# Functions
# ═══════════════════════════════════════════════════════════

# Handle interrupt signals
handle_interrupt() {
    echo ""
    echo "⚠️  Interrupt received! Cancelling auto-cleanup..."
    CLEANUP_CANCELLED=true
    echo "$(date): Auto-cleanup cancelled by user" >> "${LOG_FILE}"
    echo ""
    echo "💡 Infrastructure is still running. To destroy manually:"
    echo "   cd deployment && terraform destroy"
    exit 130
}

# Format time remaining
format_time() {
    local total_seconds=$1
    local minutes=$((total_seconds / 60))
    local seconds=$((total_seconds % 60))
    echo "${minutes}m ${seconds}s"
}

# Set up signal handlers
trap handle_interrupt SIGINT SIGTERM

# Display banner
echo "════════════════════════════════════════════════════════"
echo "🚀 RETAIL STORE DEPLOYMENT WITH AUTO-CLEANUP"
echo "════════════════════════════════════════════════════════"
echo ""
echo "⚠️  IMPORTANT: This deployment will be automatically"
echo "    destroyed in ${CLEANUP_MINUTES} minutes at: ${DESTROY_TIME}"
echo ""
echo "📝 Logs will be saved to: ${LOG_FILE}"
echo ""
read -r -p "Continue? (yes/no): " confirm

if [[ "${confirm}" != "yes" ]]; then
    echo "❌ Deployment cancelled"
    exit 0
fi

# ═══════════════════════════════════════════════════════════
# Step 1: Run the deployment script
# ═══════════════════════════════════════════════════════════
echo ""
echo "🚀 Starting deployment..."
echo "$(date): Starting deployment" > "${LOG_FILE}"

if ! bash "${SCRIPT_DIR}/deploy.sh" 2>&1 | tee -a "${LOG_FILE}"; then
    echo "❌ Deployment failed! Check ${LOG_FILE} for details"
    exit 1
fi

echo ""
echo "✅ Deployment completed successfully!"
echo "$(date): Deployment completed" >> "${LOG_FILE}"

# ═══════════════════════════════════════════════════════════
# Step 2: Schedule automatic cleanup
# ═══════════════════════════════════════════════════════════
echo ""
echo "⏰ Scheduling automatic cleanup in ${CLEANUP_MINUTES} minutes..."
echo "   Destroy time: ${DESTROY_TIME}"
echo ""
echo "💡 To cancel auto-cleanup, press Ctrl+C"
echo "   Or find process: ps aux | grep 'deploy-with-auto-cleanup.sh'"
echo ""
echo "🔔 Keeping this terminal open..."
echo ""

# Cleanup infrastructure
cleanup_infrastructure() {
    echo ""
    echo "════════════════════════════════════════════════════════"
    echo "🧹 AUTO-CLEANUP TRIGGERED"
    echo "════════════════════════════════════════════════════════"
    echo "$(date): Starting automatic cleanup" >> "${LOG_FILE}"
    
    cd "${SCRIPT_DIR}/deployment" || {
        echo "❌ Failed to change to deployment directory"
        echo "$(date): Failed to change directory" >> "${LOG_FILE}"
        return 1
    }
    
    # Ensure proper EKS access before cleanup
    echo "🔑 Ensuring proper EKS cluster access..."
    
    # First, ensure access entries are configured
    if terraform apply -auto-approve \
        -target=data.aws_caller_identity.current \
        -target=aws_eks_access_entry.admin \
        -target=aws_eks_access_policy_association.admin 2>&1 | tee -a "${LOG_FILE}"; then
        echo "✅ EKS access configured"
    else
        echo "⚠️  Warning: Could not configure EKS access"
    fi
    
    # Update kubeconfig
    echo "🔧 Updating kubeconfig..."
    if aws eks update-kubeconfig --name retail-store --region "${AWS_REGION:-eu-west-1}" 2>&1 | tee -a "${LOG_FILE}"; then
        echo "✅ Kubeconfig updated"
    else
        echo "⚠️  Warning: Could not update kubeconfig"
    fi
    
    echo ""
    echo "🗑️  Step 1: Destroying Helm releases and Kubernetes resources..."
    if terraform destroy -auto-approve \
        -target=helm_release.carts \
        -target=helm_release.catalog \
        -target=helm_release.checkout \
        -target=helm_release.orders \
        -target=helm_release.ui \
        -target=helm_release.assets \
        -target=module.retail_app_eks.module.eks_blueprints_addons \
        -target=module.retail_app_eks.kubernetes_namespace_v1.adot \
        -target=module.retail_app_eks.aws_eks_addon.adot 2>&1 | tee -a "${LOG_FILE}"; then
        echo "✅ Kubernetes resources destroyed"
    else
        echo "⚠️  Warning: Some Kubernetes resources may have failed to destroy"
    fi
    
    echo ""
    echo "🗑️  Step 2: Destroying all remaining infrastructure..."
    if terraform destroy -auto-approve 2>&1 | tee -a "${LOG_FILE}"; then
        echo ""
        echo "✅ Infrastructure successfully destroyed!"
        echo "$(date): Cleanup completed successfully" >> "${LOG_FILE}"
    else
        echo ""
        echo "⚠️  Cleanup encountered errors. Check ${LOG_FILE}"
        echo ""
        echo "💡 Manual cleanup steps:"
        echo "   1. cd deployment"
        echo "   2. terraform destroy -target=helm_release.* -target=module.retail_app_eks.module.eks_blueprints_addons"
        echo "   3. terraform destroy"
        echo ""
        echo "$(date): Cleanup failed - manual intervention required" >> "${LOG_FILE}"
        return 1
    fi
    
    echo ""
    echo "════════════════════════════════════════════════════════"
    echo "📊 CLEANUP SUMMARY"
    echo "════════════════════════════════════════════════════════"
    echo "Started:  $(head -1 "${LOG_FILE}" | cut -d: -f1-3)"
    echo "Finished: $(date)"
    echo "Log file: ${LOG_FILE}"
    echo "════════════════════════════════════════════════════════"
}

# Wait for the specified time with progress updates
ELAPSED=0

while [[ ${ELAPSED} -lt ${CLEANUP_SECONDS} ]] && [[ "${CLEANUP_CANCELLED}" == "false" ]]; do
    REMAINING=$((CLEANUP_SECONDS - ELAPSED))
    
    echo "⏳ Time until auto-cleanup: $(format_time ${REMAINING}) (destroy at ${DESTROY_TIME})"
    
    # Sleep for update interval or remaining time, whichever is less
    SLEEP_TIME=$((REMAINING < UPDATE_INTERVAL ? REMAINING : UPDATE_INTERVAL))
    sleep "${SLEEP_TIME}"
    
    ELAPSED=$((ELAPSED + SLEEP_TIME))
done

# Execute cleanup if not cancelled
if [[ "${CLEANUP_CANCELLED}" == "false" ]]; then
    cleanup_infrastructure
else
    echo "🛑 Auto-cleanup was cancelled"
fi
