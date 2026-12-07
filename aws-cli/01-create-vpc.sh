#!/usr/bin/env bash
# ==============================================================================
# 01-create-vpc.sh
# Creates the two non-overlapping VPCs:
#   - ewb-vpc-a (10.10.0.0/16)
#   - ewb-vpc-b (10.20.0.0/16)
# Idempotent: Checks for existing VPCs by Name + Project tag before creating.
# Does NOT execute automatically; review and run in CloudShell or AWS CLI.
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"

create_vpc_if_missing() {
  local name="$1"
  local cidr="$2"

  echo "[INFO] Checking if VPC '$name' ($cidr) already exists in $AWS_REGION..." >&2
  local existing_id
  existing_id=$(aws ec2 describe-vpcs \
    --region "$AWS_REGION" \
    --filters "Name=tag:Name,Values=$name" "Name=tag:Project,Values=$PROJECT_TAG" \
    --query "Vpcs[0].VpcId" \
    --output text)

  if [[ -n "$existing_id" && "$existing_id" != "None" ]]; then
    echo "[OK] VPC '$name' already exists: $existing_id" >&2
    echo "$existing_id"
    return 0
  fi

  echo "[INFO] Creating VPC '$name' with CIDR $cidr (Default tenancy, no IPv6)..." >&2
  local vpc_id
  vpc_id=$(aws ec2 create-vpc \
    --region "$AWS_REGION" \
    --cidr-block "$cidr" \
    --instance-tenancy default \
    --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=$name},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "Vpc.VpcId" \
    --output text)

  # Enable DNS support and DNS hostnames (good practice for EC2 host identification)
  aws ec2 modify-vpc-attribute --region "$AWS_REGION" --vpc-id "$vpc_id" --enable-dns-support "{\"Value\":true}"
  aws ec2 modify-vpc-attribute --region "$AWS_REGION" --vpc-id "$vpc_id" --enable-dns-hostnames "{\"Value\":true}"

  echo "[CREATED] $name -> $vpc_id" >&2
  echo "$vpc_id"
}

VPC_A_ID=$(create_vpc_if_missing "ewb-vpc-a" "10.10.0.0/16")
VPC_B_ID=$(create_vpc_if_missing "ewb-vpc-b" "10.20.0.0/16")

echo ""
echo "=== Verification: VPCs in $AWS_REGION ==="
aws ec2 describe-vpcs \
  --region "$AWS_REGION" \
  --vpc-ids "$VPC_A_ID" "$VPC_B_ID" \
  --query "Vpcs[].{Name:Tags[?Key=='Name']|[0].Value,VpcId:VpcId,CIDR:CidrBlock,State:State}" \
  --output table

echo ""
echo "Export these variables for subsequent scripts:"
echo "export AWS_REGION=\"$AWS_REGION\""
echo "export VPC_A_ID=\"$VPC_A_ID\""
echo "export VPC_B_ID=\"$VPC_B_ID\""
