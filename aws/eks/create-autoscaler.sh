#!/bin/bash

echo "Creating Cluster Autoscaler"

# Create the IAM policy
IAM_POLICY_NAME="EKS-Cluster-Autoscaler-Policy"

# create the IAM policy if not exists
if ! aws iam list-policies --query "Policies[?PolicyName=='$IAM_POLICY_NAME'].[PolicyName]" --output text | grep -q "$IAM_POLICY_NAME"; then
    echo "Creating IAM policy $IAM_POLICY_NAME"
    POLICY_ARN=$(aws iam create-policy --policy-name "$IAM_POLICY_NAME" \
        --policy-document file://iam-policy/ca-policy.json --query "Policy.Arn" --output text)
else
  echo "IAM policy $IAM_POLICY_NAME already exists"
  POLICY_ARN=$(aws iam list-policies --query "Policies[?PolicyName=='$IAM_POLICY_NAME'].[Arn]" --output text)
fi


echo "IAM policy ARN: $POLICY_ARN"

echo "Creating Cluster Autoscaler IAM Service Account"

CA_RELEASE_NAME="aws-cluster-autoscaler"
CA_SERVICE_ACCOUNT="cluster-autoscaler"

# echo "Make sure the name is aws-cluster-autoscaler Not cluster-autoscaler"

eksctl create iamserviceaccount \
  --name $CA_SERVICE_ACCOUNT \
  --namespace kube-system \
  --cluster "$EKS_CLUSTER_NAME" \
  --attach-policy-arn "$POLICY_ARN" \
  --override-existing-serviceaccounts \
  --region "$AWS_REGION" \
  --approve

echo "Cluster Autoscaler IAM Service Account created successfully"

echo "Tagging Auto Scaling Group"
ASG=$(aws eks describe-nodegroup --cluster-name "$EKS_CLUSTER_NAME" \
  --nodegroup-name "$EKS_NODE_GROUP_NAME" --region "$AWS_REGION" \
  --query 'nodegroup.resources.autoScalingGroups[0].name' --output text)

echo "Auto Scaling Group: $ASG"  

aws autoscaling create-or-update-tags --tags \
  ResourceId="$ASG",ResourceType=auto-scaling-group,Key="k8s.io/cluster-autoscaler/enabled",Value="true",PropagateAtLaunch=true \
  ResourceId="$ASG",ResourceType=auto-scaling-group,Key="k8s.io/cluster-autoscaler/$EKS_CLUSTER_NAME",Value="owned",PropagateAtLaunch=true

echo "Auto Scaling Group tags updated successfully"

echo "Installing Cluster Autoscaler Helm Chart"

HELM_REPO_NAME="autoscaler"

if ! helm repo list | grep -q "$HELM_REPO_NAME"; then
    echo "Adding Helm repository $HELM_REPO_NAME"
    helm repo add "$HELM_REPO_NAME" https://kubernetes.github.io/autoscaler
else
    echo "Helm repository $HELM_REPO_NAME already exists"   
fi


K8S_MINOR=$(aws eks describe-cluster --name "$EKS_CLUSTER_NAME" --region "$AWS_REGION" \
  --query 'cluster.version' --output text)               # e.g. 1.30
CA_TAG="v${K8S_MINOR}.0" 

echo "Image Tag: $CA_TAG"

helm upgrade --install $CA_RELEASE_NAME autoscaler/cluster-autoscaler \
  -n kube-system \
  --set cloudProvider=aws \
  --set awsRegion="$AWS_REGION" \
  --set autoDiscovery.clusterName="$EKS_CLUSTER_NAME" \
  --set rbac.serviceAccount.create=false \
  --set rbac.serviceAccount.name=cluster-autoscaler \
  --set image.tag="$CA_TAG" \
  --set extraArgs.balance-similar-node-groups=true \
  --set extraArgs.skip-nodes-with-local-storage=false \
  --set extraArgs.skip-nodes-with-system-pods=false \
  --set extraArgs.scale-down-unneeded-time=20m \
  --set extraArgs.scale-down-utilization-threshold=0.5