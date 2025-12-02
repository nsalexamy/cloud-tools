#!/bin/bash

echo "Post EKS setup started"

# check AWS_ACCOUNT_ID is set
if [ -z "$AWS_ACCOUNT_ID" ]; then
    echo "AWS_ACCOUNT_ID is not set"
    exit 1
fi

# check AWS_REGION is set
if [ -z "$AWS_REGION" ]; then
    echo "AWS_REGION is not set"
    exit 1
fi

# check EKS_CLUSTER_NAME is set
if [ -z "$EKS_CLUSTER_NAME" ]; then
    echo "EKS_CLUSTER_NAME is not set"
    exit 1
fi

#echo "Applying priority class for EKS cluster"
#kubectl apply -f priority-classes.yaml



# check if eks cluster uses OIDC
OIDC_ISSUER_URL=$(aws eks describe-cluster --name $EKS_CLUSTER_NAME --region $AWS_REGION --query "cluster.identity.oidc.issuer" --output text)

if [ "$OIDC_ISSUER_URL" = "None" ]; then
  # create IAM OIDC provider
  echo "Creating IAM OIDC provider"
  eksctl utils associate-iam-oidc-provider --region $AWS_REGION --cluster $EKS_CLUSTER_NAME --approve
else
  echo "EKS cluster $EKS_CLUSTER_NAME already uses OIDC"
fi



EKS_VERSION=$(aws eks describe-cluster --name $EKS_CLUSTER_NAME --region $AWS_REGION --query "cluster.version" --output text)

# check AmazonEKS_EFS_CSI_Policy policy is created
#if [ -z "$(aws iam list-policies --region $AWS_REGION --query "Policies[?PolicyName=='AmazonEKS_EFS_CSI_Policy'].PolicyName" --output text)" ]; then
#    echo "AmazonEKS_EFS_CSI_Policy policy is not created yet"
#    # create AmazonEKS_EFS_CSI_Policy policy
#    aws iam create-policy --policy-name AmazonEKS_EFS_CSI_Policy --policy-document file://iam-policy/efs-csi-policy.json
#
#else
#    echo "AmazonEKS_EFS_CSI_Policy policy is already created"
#fi

# create IAM role for EBS CSI driver
#echo "Creating IAM role for EBS CSI driver"
## check EKS_VERSION is 1.32 or later
#if [ $(echo "$EKS_VERSION >= 1.32" | bc) -eq 1 ]; then
#    echo "EKS version is 1.32 or later"
#    aws eks create-addon \
#      --cluster-name $EKS_CLUSTER_NAME \
#      --addon-name aws-ebs-csi-driver \
#      --region $AWS_REGION
#else
#    echo "EKS version is older than 1.32"
#
#  eksctl create iamserviceaccount  --name ebs-csi-controller-sa --namespace kube-system \
#    --cluster $EKS_CLUSTER_NAME  \
#    --attach-policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy \
#    --approve \
#    --role-only \
#    --role-name AmazonEKS_EBS_CSI_Driver_Role \
#    --region $AWS_REGION
#fi


source ./create-ebs.sh

# create Priority Classes
echo "Applying priority class for EKS cluster"
kubectl apply -f priority-classes.yaml

# Do not use this 
# It causes issues with the cluster autoscaler by restarting nodes unexpectedly
# echo "Install Auto Scaler"
# helm install aws-cluster-autoscaler cluster-autoscaler-9.46.6.tgz \
#   --namespace kube-system \
#   --version 9.46.6 \
#   --set cloudProvider=aws \
#   --set autoDiscovery.clusterName=$EKS_CLUSTER_NAME \
#   --set awsAccessKeyID=$AWS_ACCESS_KEY_ID \
#   --set awsRegion=$AWS_REGION \
#   --set awsSecretAccessKey=$AWS_SECRET_ACCESS_KEY

source ./create-autoscaler.sh