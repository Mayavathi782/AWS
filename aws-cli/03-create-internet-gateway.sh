#!/usr/bin/env bash
# ==============================================================================
# 03-create-internet-gateway.sh
# Creates Internet Gateway 'ewb-igw-a' and attaches it ONLY to ewb-vpc-a.
# VPC B must NEVER receive an Internet Gateway.
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"

VPC_A_ID="${VPC_A_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-a" "Name=tag:Project,Values=$PROJECT_TAG" --query "Vpcs[0].VpcId" --output text)}"

if [[ -z "$VPC_A_ID" || "$VPC_A_ID" == "None" ]]; then
  echo "[ERROR] ewb-vpc-a not found. Run 01-create-vpc.sh first." >&2
  exit 1
fi

IGW_A_ID=$(aws ec2 describe-internet-gateways \
  --region "$AWS_REGION" \
  --filters "Name=tag:Name,Values=ewb-igw-a" "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "InternetGateways[0].InternetGatewayId" \
  --output text)

if [[ -z "$IGW_A_ID" || "$IGW_A_ID" == "None" ]]; then
  echo "[INFO] Creating Internet Gateway 'ewb-igw-a'..." >&2
  IGW_A_ID=$(aws ec2 create-internet-gateway \
    --region "$AWS_REGION" \
    --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=ewb-igw-a},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "InternetGateway.InternetGatewayId" \
    --output text)
  echo "[CREATED] ewb-igw-a -> $IGW_A_ID"
else
  echo "[OK] Internet Gateway 'ewb-igw-a' already exists: $IGW_A_ID"
fi

ATTACHED_VPC=$(aws ec2 describe-internet-gateways \
  --region "$AWS_REGION" \
  --internet-gateway-ids "$IGW_A_ID" \
  --query "InternetGateways[0].Attachments[0].VpcId" \
  --output text)

if [[ "$ATTACHED_VPC" != "$VPC_A_ID" ]]; then
  echo "[INFO] Attaching $IGW_A_ID to ewb-vpc-a ($VPC_A_ID)..."
  aws ec2 attach-internet-gateway \
    --region "$AWS_REGION" \
    --internet-gateway-id "$IGW_A_ID" \
    --vpc-id "$VPC_A_ID"
else
  echo "[OK] $IGW_A_ID is already attached to $VPC_A_ID"
fi

echo ""
echo "=== Verification: Internet Gateway ==="
aws ec2 describe-internet-gateways \
  --region "$AWS_REGION" \
  --internet-gateway-ids "$IGW_A_ID" \
  --query "InternetGateways[].{Name:Tags[?Key=='Name']|[0].Value,IGW_ID:InternetGatewayId,AttachedVPC:Attachments[0].VpcId,State:Attachments[0].State}" \
  --output table

echo ""
echo "export IGW_A_ID=\"$IGW_A_ID\""
