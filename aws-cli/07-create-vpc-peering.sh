#!/usr/bin/env bash
# ==============================================================================
# 07-create-vpc-peering.sh
# Creates same-account, same-region VPC Peering connection 'ewb-a-b-peer':
#   - Requester: ewb-vpc-a (10.10.0.0/16)
#   - Accepter:  ewb-vpc-b (10.20.0.0/16)
# Explicitly accepts the peering request and waits until status becomes 'active'.
# IMPORTANT: Run the Baseline Failure test from App-A BEFORE running this script!
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"

VPC_A_ID="${VPC_A_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-a" --query "Vpcs[0].VpcId" --output text)}"
VPC_B_ID="${VPC_B_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-b" --query "Vpcs[0].VpcId" --output text)}"

PCX_ID=$(aws ec2 describe-vpc-peering-connections \
  --region "$AWS_REGION" \
  --filters "Name=tag:Name,Values=ewb-a-b-peer" "Name=status-code,Values=pending-acceptance,active" \
  --query "VpcPeeringConnections[0].VpcPeeringConnectionId" \
  --output text)

if [[ -z "$PCX_ID" || "$PCX_ID" == "None" ]]; then
  echo "[INFO] Requesting VPC peering connection 'ewb-a-b-peer' ($VPC_A_ID -> $VPC_B_ID)..."
  PCX_ID=$(aws ec2 create-vpc-peering-connection \
    --region "$AWS_REGION" \
    --vpc-id "$VPC_A_ID" \
    --peer-vpc-id "$VPC_B_ID" \
    --peer-region "$AWS_REGION" \
    --tag-specifications "ResourceType=vpc-peering-connection,Tags=[{Key=Name,Value=ewb-a-b-peer},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "VpcPeeringConnection.VpcPeeringConnectionId" \
    --output text)
  echo "[CREATED] Peering request: $PCX_ID"
else
  echo "[OK] Peering connection 'ewb-a-b-peer' already exists: $PCX_ID"
fi

STATUS=$(aws ec2 describe-vpc-peering-connections \
  --region "$AWS_REGION" \
  --vpc-peering-connection-ids "$PCX_ID" \
  --query "VpcPeeringConnections[0].Status.Code" \
  --output text)

if [[ "$STATUS" == "pending-acceptance" ]]; then
  echo "[INFO] Accepting peering connection $PCX_ID (required even in the same account)..."
  aws ec2 accept-vpc-peering-connection \
    --region "$AWS_REGION" \
    --vpc-peering-connection-id "$PCX_ID" >/dev/null
fi

echo "[INFO] Waiting for peering connection $PCX_ID to become 'active'..."
for _ in {1..12}; do
  STATUS=$(aws ec2 describe-vpc-peering-connections \
    --region "$AWS_REGION" \
    --vpc-peering-connection-ids "$PCX_ID" \
    --query "VpcPeeringConnections[0].Status.Code" \
    --output text)
  if [[ "$STATUS" == "active" ]]; then
    break
  fi
  sleep 2
done

echo ""
echo "=== Checkpoint 03 Verification: Active VPC Peering Connection ==="
aws ec2 describe-vpc-peering-connections \
  --region "$AWS_REGION" \
  --vpc-peering-connection-ids "$PCX_ID" \
  --query "VpcPeeringConnections[].{Name:Tags[?Key=='Name']|[0].Value,PeeringId:VpcPeeringConnectionId,Status:Status.Code,RequesterVpc:RequesterVpcInfo.VpcId,RequesterCidr:RequesterVpcInfo.CidrBlock,AccepterVpc:AccepterVpcInfo.VpcId,AccepterCidr:AccepterVpcInfo.CidrBlock}" \
  --output table

echo ""
echo "export PCX_ID=\"$PCX_ID\""
