#!/bin/bash
set -e  # Stop on error

# ═══════════════════════════════════════════════════════════
# 🚀 RETAIL STORE DEPLOYMENT - AUTOMATED SCRIPT
# ═══════════════════════════════════════════════════════════

export AWS_REGION="eu-west-1"

echo "🔧 Region: $AWS_REGION"
echo ""

# ═══════════════════════════════════════════════════════════
# Step 1: Verify AWS credentials
# ═══════════════════════════════════════════════════════=═══
echo "✅ Verifying AWS credentials..."
aws sts get-caller-identity --region $AWS_REGION || {
    echo "❌ AWS credentials not configured!"
    exit 1
}
echo ""

# ═══════════════════════════════════════════════════════════
# Step 2: Initialize Terraform
# ═══════════════════════════════════════════════════════════
cd deployment
echo "📦 Initializing Terraform..."
terraform init
echo ""

# ═══════════════════════════════════════════════════════════
# Step 3: Deploy VPC + Dependencies + EKS
# ═══════════════════════════════════════════════════════════
echo "🏗️  Deploying infrastructure (VPC, RDS, EKS)..."
echo "⏱️  This will take ~20-25 minutes..."
terraform apply -auto-approve \
    -target=module.tags \
    -target=module.vpc \
    -target=aws_security_group.catalog \
    -target=aws_security_group.orders \
    -target=aws_security_group.checkout \
    -target=module.dependencies \
    -target=module.retail_app_eks.module.eks_cluster

echo ""
echo "⏳ Waiting 60s for cluster stabilization..."
sleep 60

# ═══════════════════════════════════════════════════════════
# Step 4: Configure kubectl
# ═══════════════════════════════════════════════════════════
terraform apply -auto-approve \
    -target=data.aws_caller_identity.current \
    -target=aws_eks_access_entry.admin \
    -target=aws_eks_access_policy_association.admin

echo "🔑 Configuring kubectl..."
aws eks update-kubeconfig --name retail-store --region $AWS_REGION

echo "��� Verifying cluster access..."
kubectl get nodes || {
    echo "❌ Cannot access cluster!"
    exit 1
}
echo ""

# ═══════════════════════════════════════════════════════════
# Step 5: Deploy Addons
# ═══════════════════════════════════════════════════════════
echo "🔌 Deploying EKS addons (AWS LB Controller, Cert Manager, ADOT)..."
terraform apply -auto-approve \
    -target=module.retail_app_eks.module.eks_blueprints_addons \
    -target=module.retail_app_eks.kubernetes_namespace_v1.adot \
    -target=module.retail_app_eks.aws_eks_addon.adot \
    -target=module.retail_app_eks.time_sleep.addons \
    -target=module.retail_app_eks.null_resource.cluster_blocker \
    -target=module.retail_app_eks.null_resource.addons_blocker

echo ""
echo "⏳ Waiting 90s for addons and trunk ENI attachment..."
sleep 90

# ═══════════════════════════════════════════════════════════
# Step 6: Verify trunk ENI (CRITICAL!)
# ═══════════════════════════════════════════════════════════
echo "🔍 Verifying trunk ENI attachment..."
READY_NODES=$(kubectl get nodes -o json | jq -r '.items[] | select(.metadata.labels["vpc.amazonaws.com/has-trunk-attached"] == "true") | .metadata.name' | wc -l)
echo "   Ready nodes with trunk ENI: $READY_NODES/3"

if [ "$READY_NODES" -lt 3 ]; then
    echo "⚠️  Not all nodes ready yet, waiting 60s more..."
    sleep 60
fi
echo ""

# ══════════════════════════════════════════════════════════
# Step 7: Deploy everything else (microservices)
# ══════════════════════════════════════════════════════════
echo "🚢 Deploying microservices..."
terraform apply -auto-approve

echo ""
echo "⏳ Waiting 120s for LoadBalancer provisioning..."
sleep 120

# ═══════════════════════════════════════════════════════════
# Step 8: Get application URL
# ═══════════════════════════════════════════════════════════
echo ""
echo "════════════════════════════════════════════════════════"
echo "✨ DEPLOYMENT COMPLETE!"
echo "════════════════════════════════════════════════════════"
echo ""
APP_URL=$(terraform output -raw retail_app_url 2>/dev/null || echo "Provisioning...")
echo "🌐 Application URL: $APP_URL"
echo ""
echo "📊 Verify deployment:"
echo "   kubectl get pods -A"
echo "   kubectl get svc -n ui"
echo ""
echo "🧹 To destroy:"
echo "   cd deployment && terraform destroy"
echo "════════════════════════════════════════════════════════"