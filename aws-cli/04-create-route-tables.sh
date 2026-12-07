#!/usr/bin/env bash
# ==============================================================================
# 04-create-route-tables.sh
# Creates the three custom route tables and explicitly associates each subnet:
#   1. ewb-rt-a-public  -> associated with ewb-a-public  (+ 0.0.0.0/0 -> ewb-igw-a)
#   2. ewb-rt-a-private -> associated with ewb-a-private (local route only for now)
#   3. ewb-rt-b-private -> associated with ewb-b-private (local route only for now)
# Peering routes are added later in 08-configure-peering-routes.sh (after baseline test).
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"

VPC_A_ID="${VPC_A_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-a" --query "Vpcs[0].VpcId" --output text)}"
VPC_B_ID="${VPC_B_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-b" --query "Vpcs[0].VpcId" --output text)}"
SUBNET_A_PUBLIC_ID="${SUBNET_A_PUBLIC_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-a-public" --query "Subnets[0].SubnetId" --output text)}"
SUBNET_A_PRIVATE_ID="${SUBNET_A_PRIVATE_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-a-private" --query "Subnets[0].SubnetId" --output text)}"
SUBNET_B_PRIVATE_ID="${SUBNET_B_PRIVATE_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-b-private" --query "Subnets[0].SubnetId" --output text)}"
IGW_A_ID="${IGW_A_ID:-$(aws ec2 describe-internet-gateways --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-igw-a" --query "InternetGateways[0].InternetGatewayId" --output text)}"

create_rt_and_associate() {
  local vpc_id="$1"
  local rt_name="$2"
  local subnet_id="$3"

  local rt_id
  rt_id=$(aws ec2 describe-route-tables \
    --region "$AWS_REGION" \
    --filters "Name=vpc-id,Values=$vpc_id" "Name=tag:Name,Values=$rt_name" \
    --query "RouteTables[0].RouteTableId" \
    --output text)

  if [[ -z "$rt_id" || "$rt_id" == "None" ]]; then
    echo "[INFO] Creating route table '$rt_name' in $vpc_id..." >&2
    rt_id=$(aws ec2 create-route-table \
      --region "$AWS_REGION" \
      --vpc-id "$vpc_id" \
      --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=$rt_name},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
      --query "RouteTable.RouteTableId" \
      --output text)
    echo "[CREATED] $rt_name -> $rt_id" >&2
  else
    echo "[OK] Route table '$rt_name' already exists: $rt_id" >&2
  fi

  local assoc_id
  assoc_id=$(aws ec2 describe-route-tables \
    --region "$AWS_REGION" \
    --route-table-ids "$rt_id" \
    --query "RouteTables[0].Associations[?SubnetId=='$subnet_id'].RouteTableAssociationId" \
    --output text)

  if [[ -z "$assoc_id" || "$assoc_id" == "None" ]]; then
    echo "[INFO] Associating $rt_name ($rt_id) with subnet $subnet_id..." >&2
    aws ec2 associate-route-table \
      --region "$AWS_REGION" \
      --route-table-id "$rt_id" \
      --subnet-id "$subnet_id" >/dev/null
  else
    echo "[OK] Subnet $subnet_id already associated with $rt_name" >&2
  fi

  echo "$rt_id"
}

RT_A_PUBLIC_ID=$(create_rt_and_associate "$VPC_A_ID" "ewb-rt-a-public" "$SUBNET_A_PUBLIC_ID")
RT_A_PRIVATE_ID=$(create_rt_and_associate "$VPC_A_ID" "ewb-rt-a-private" "$SUBNET_A_PRIVATE_ID")
RT_B_PRIVATE_ID=$(create_rt_and_associate "$VPC_B_ID" "ewb-rt-b-private" "$SUBNET_B_PRIVATE_ID")

# Add internet default route ONLY to ewb-rt-a-public
EXISTING_IGW_ROUTE=$(aws ec2 describe-route-tables \
  --region "$AWS_REGION" \
  --route-table-ids "$RT_A_PUBLIC_ID" \
  --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'].GatewayId" \
  --output text)

if [[ "$EXISTING_IGW_ROUTE" != "$IGW_A_ID" ]]; then
  echo "[INFO] Adding 0.0.0.0/0 -> $IGW_A_ID to ewb-rt-a-public..."
  aws ec2 replace-route --region "$AWS_REGION" --route-table-id "$RT_A_PUBLIC_ID" --destination-cidr-block "0.0.0.0/0" --gateway-id "$IGW_A_ID" 2>/dev/null || \
  aws ec2 create-route --region "$AWS_REGION" --route-table-id "$RT_A_PUBLIC_ID" --destination-cidr-block "0.0.0.0/0" --gateway-id "$IGW_A_ID" >/dev/null
else
  echo "[OK] 0.0.0.0/0 -> $IGW_A_ID already present on ewb-rt-a-public"
fi

echo ""
echo "=== Checkpoint 01 Verification: Route Tables & Subnet Associations ==="
aws ec2 describe-route-tables \
  --region "$AWS_REGION" \
  --route-table-ids "$RT_A_PUBLIC_ID" "$RT_A_PRIVATE_ID" "$RT_B_PRIVATE_ID" \
  --query "RouteTables[].{Name:Tags[?Key=='Name']|[0].Value,RouteTableId:RouteTableId,Subnets:Associations[].SubnetId,Routes:Routes[].{Dest:DestinationCidrBlock,Target:GatewayId||VpcPeeringConnectionId}}" \
  --output json

echo ""
echo "export RT_A_PUBLIC_ID=\"$RT_A_PUBLIC_ID\""
echo "export RT_A_PRIVATE_ID=\"$RT_A_PRIVATE_ID\""
echo "export RT_B_PRIVATE_ID=\"$RT_B_PRIVATE_ID\""
