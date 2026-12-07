#!/usr/bin/env bash
# ==============================================================================
# 02-create-subnets.sh
# Creates the three required subnets in the same Availability Zone:
#   - ewb-a-public  (10.10.1.0/24) in ewb-vpc-a
#   - ewb-a-private (10.10.2.0/24) in ewb-vpc-a
#   - ewb-b-private (10.20.1.0/24) in ewb-vpc-b
# Public IPv4 auto-assignment remains DISABLED on private subnets (and enabled
# per-instance on ewb-bastion during launch, as instructed in the workbook).
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
AZ_NAME="${AZ_NAME:-${AWS_REGION}a}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"

lookup_vpc_id() {
  local name="$1"
  aws ec2 describe-vpcs \
    --region "$AWS_REGION" \
    --filters "Name=tag:Name,Values=$name" "Name=tag:Project,Values=$PROJECT_TAG" \
    --query "Vpcs[0].VpcId" \
    --output text
}

VPC_A_ID="${VPC_A_ID:-$(lookup_vpc_id ewb-vpc-a)}"
VPC_B_ID="${VPC_B_ID:-$(lookup_vpc_id ewb-vpc-b)}"

if [[ -z "$VPC_A_ID" || "$VPC_A_ID" == "None" || -z "$VPC_B_ID" || "$VPC_B_ID" == "None" ]]; then
  echo "[ERROR] VPC IDs not found. Run 01-create-vpc.sh or export VPC_A_ID and VPC_B_ID." >&2
  exit 1
fi

create_subnet_if_missing() {
  local vpc_id="$1"
  local name="$2"
  local cidr="$3"

  local existing_id
  existing_id=$(aws ec2 describe-subnets \
    --region "$AWS_REGION" \
    --filters "Name=vpc-id,Values=$vpc_id" "Name=tag:Name,Values=$name" \
    --query "Subnets[0].SubnetId" \
    --output text)

  if [[ -n "$existing_id" && "$existing_id" != "None" ]]; then
    echo "[OK] Subnet '$name' already exists: $existing_id" >&2
    echo "$existing_id"
    return 0
  fi

  echo "[INFO] Creating subnet '$name' ($cidr) in $AZ_NAME..." >&2
  local subnet_id
  subnet_id=$(aws ec2 create-subnet \
    --region "$AWS_REGION" \
    --vpc-id "$vpc_id" \
    --cidr-block "$cidr" \
    --availability-zone "$AZ_NAME" \
    --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=$name},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "Subnet.SubnetId" \
    --output text)

  # Explicitly ensure auto-assign public IPv4 is disabled at subnet level
  aws ec2 modify-subnet-attribute \
    --region "$AWS_REGION" \
    --subnet-id "$subnet_id" \
    --no-map-public-ip-on-launch

  echo "[CREATED] $name -> $subnet_id" >&2
  echo "$subnet_id"
}

SUBNET_A_PUBLIC_ID=$(create_subnet_if_missing "$VPC_A_ID" "ewb-a-public" "10.10.1.0/24")
SUBNET_A_PRIVATE_ID=$(create_subnet_if_missing "$VPC_A_ID" "ewb-a-private" "10.10.2.0/24")
SUBNET_B_PRIVATE_ID=$(create_subnet_if_missing "$VPC_B_ID" "ewb-b-private" "10.20.1.0/24")

echo ""
echo "=== Verification: Subnets ==="
aws ec2 describe-subnets \
  --region "$AWS_REGION" \
  --subnet-ids "$SUBNET_A_PUBLIC_ID" "$SUBNET_A_PRIVATE_ID" "$SUBNET_B_PRIVATE_ID" \
  --query "Subnets[].{Name:Tags[?Key=='Name']|[0].Value,SubnetId:SubnetId,VpcId:VpcId,CIDR:CidrBlock,AZ:AvailabilityZone,AutoPublicIP:MapPublicIpOnLaunch}" \
  --output table

echo ""
echo "Export these variables:"
echo "export SUBNET_A_PUBLIC_ID=\"$SUBNET_A_PUBLIC_ID\""
echo "export SUBNET_A_PRIVATE_ID=\"$SUBNET_A_PRIVATE_ID\""
echo "export SUBNET_B_PRIVATE_ID=\"$SUBNET_B_PRIVATE_ID\""
