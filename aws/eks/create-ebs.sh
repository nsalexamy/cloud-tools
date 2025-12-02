#!/bin/bash

echo "Creating EBS from EKS cluster"

# To avoid role name conflict, use a unique role name with region
EBS_CSI_ROLE_NAME="AmazonEKS_EBS_CSI_Driver_Role_${EKS_CLUSTER_NAME}_${AWS_REGION}"

eksctl create iamserviceaccount  --name ebs-csi-controller-sa --namespace kube-system \
  --cluster $EKS_CLUSTER_NAME  \
  --attach-policy-arn arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy \
  --approve \
  --role-only \
  --role-name $EBS_CSI_ROLE_NAME \
  --region $AWS_REGION

eksctl create addon --name aws-ebs-csi-driver --cluster $EKS_CLUSTER_NAME \
  --region $AWS_REGION \
  --service-account-role-arn arn:aws:iam::$AWS_ACCOUNT_ID:role/$EBS_CSI_ROLE_NAME \
  --force


# Attach the IAM Role to EKS Cluster
# If your EKS cluster is 1.23 or later, enable the EBS CSI driver as an AWS-managed add-on:
#aws eks create-addon \
#  --cluster-name $EKS_CLUSTER_NAME \
#  --addon-name aws-ebs-csi-driver \
#  --service-account-role-arn arn:aws:iam::$AWS_ACCOUNT_ID:role/AmazonEKS_EBS_CSI_DriverRole \
#  --region $AWS_REGION \
#  --force

echo "Creating ebs-sc StorageClass"

# if ebs-sc.yaml does not exist, create it

if [ ! -f ebs-sc.yaml ]; then
    echo "Creating ebs-sc.yaml file"
  cat <<EOF > ./ebs-sc.yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: ebs-sc
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"   # <— makes it default  
provisioner: ebs.csi.aws.com
volumeBindingMode: WaitForFirstConsumer
parameters:
  type: gp3
  fsType: ext4
  encrypted: "true"

EOF

fi


kubectl apply -f ebs-sc.yaml

# annotation in the manifest file is not working, so use the command to set the default storage class
#kubectl patch storageclass gp2 -p '{"metadata": {"annotations": {"storageclass.kubernetes.io/is-default-class": "true"}}}'
kubectl patch storageclass ebs-sc -p '{"metadata": {"annotations": {"storageclass.kubernetes.io/is-default-class": "true"}}}'

echo "EBS StorageClass created"

