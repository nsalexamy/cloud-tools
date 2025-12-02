#!/bin/bash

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

# Most Kubernetes resources are deleted by deleting the EKS cluster

echo "Deleting EKS cluster"
eksctl delete cluster --name $EKS_CLUSTER_NAME --region $AWS_REGION


# After deleting the EKS cluster, the VPC and the security group might be not deleted
# Sometimes they are deleted, sometimes not
# If they are not deleted, you cannot create a new EKS cluster with the same name
# So, we delete them manually

# get the VPC_ID having the EKS_CLUSTER_NAME
VPC_ID=$(aws ec2 describe-vpcs --filters "Name=tag:alpha.eksctl.io/cluster-name,Values=$EKS_CLUSTER_NAME" --query "Vpcs[*].VpcId" --output text)
echo "Target VPC_ID: $VPC_ID"

# if VPC_ID is empty, exit
if [ -z "$VPC_ID" ]; then
    echo "VPC_ID is not found"
    exit 1
fi



# get all network interfaces belonging to the VPC_ID
echo "Network interfaces"
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC_ID" --query "NetworkInterfaces[*].NetworkInterfaceId" --output text


echo "Deleting network interfaces"
# delete all network interfaces belonging to the VPC_ID
aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$VPC_ID" --query "NetworkInterfaces[*].NetworkInterfaceId" --output text | tr ' \t' '\n' | xargs -I {} aws ec2 delete-network-interface --network-interface-id {}

echo "Security Groups"
# get the security group ID having VPC_ID
CLUSTER_SG=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" --query "SecurityGroups[*].GroupId" --output text)

echo "Cluster Security Group: $CLUSTER_SG"

echo "Deleting network interfaces attached to security groups: $CLUSTER_SG"
aws ec2 describe-network-interfaces --filters "Name=group-id,Values=$CLUSTER_SG" --query "NetworkInterfaces[*].NetworkInterfaceId" --output text | tr ' \t' '\n' | xargs -I {} aws ec2 delete-network-interface --network-interface-id {}

echo "Cleaning up VPC_Lattice"
# get VPC Lattice services
VPC_LATTICE=$(aws ec2 describe-security-groups --filters "Name=group-name,Values=VPC_Lattice" --query "SecurityGroups[*].GroupId" --output text)

echo "Deleting security groups: $CLUSTER_SG"
# delete the security groups having VPC_ID
aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" --query "SecurityGroups[*].GroupId" --output text | tr ' \t' '\n' | xargs -I {} aws ec2 delete-security-group --group-id {}

echo "Subnets"
# get the subnet IDs having VPC_ID
aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query "Subnets[*].SubnetId" --output text

echo "Deleting subnets"
# delete the subnets having VPC_ID
aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query "Subnets[*].SubnetId" --output text | tr ' \t' '\n' | xargs -I {} aws ec2 delete-subnet --subnet-id {}


echo "Deleting VPC"
# delete the VPC
aws ec2 delete-vpc --vpc-id $VPC_ID
