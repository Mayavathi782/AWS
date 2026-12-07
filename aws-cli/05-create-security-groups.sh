#!/usr/bin/env bash
# ==============================================================================
# 05-create-security-groups.sh
# Creates the three least-privilege security groups and exact inbound rules:
#   - ewb-sg-bastion (VPC A): SSH/22 from MY_PUBLIC_IP/32 (NEVER 0.0.0.0/0)
#   - ewb-sg-app-a   (VPC A): SSH/22 from 10.10.1.10/32; ICMP Echo from 10.20.1.10/32
#   - ewb-sg-app-b   (VPC B): SSH/22 from 10.10.1.10/32; ICMP Echo from 10.10.2.10/32
# Usage:
#   export MY_PUBLIC_IP="x.x.x.x"   # without /32 (script appends /32)
#   bash 05-create-security-groups.sh
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"
MY_PUBLIC_IP="${MY_PUBLIC_IP:-}"

if [[ -z "$MY_PUBLIC_IP" ]]; then
  echo "[ERROR] Please set MY_PUBLIC_IP to your current public IPv4 address (without /32)." >&2
  echo "Example: export MY_PUBLIC_IP=\"203.0.113.25\"" >&2
  exit 1
fi

if [[ "$MY_PUBLIC_IP" == "0.0.0.0" || "$MY_PUBLIC_IP" == "0.0.0.0/0" ]]; then
  echo "[ERROR] Refusing to allow SSH from 0.0.0.0/0. Use your single public IPv4 /32." >&2
  exit 1
fi

MY_PUBLIC_CIDR="${MY_PUBLIC_IP%/32}/32"

VPC_A_ID="${VPC_A_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-a" --query "Vpcs[0].VpcId" --output text)}"
VPC_B_ID="${VPC_B_ID:-$(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-vpc-b" --query "Vpcs[0].VpcId" --output text)}"

create_sg_if_missing() {
  local vpc_id="$1"
  local sg_name="$2"
  local desc="$3"

  local sg_id
  sg_id=$(aws ec2 describe-security-groups \
    --region "$AWS_REGION" \
    --filters "Name=vpc-id,Values=$vpc_id" "Name=group-name,Values=$sg_name" \
    --query "SecurityGroups[0].GroupId" \
    --output text)

  if [[ -z "$sg_id" || "$sg_id" == "None" ]]; then
    echo "[INFO] Creating security group '$sg_name' in $vpc_id..." >&2
    sg_id=$(aws ec2 create-security-group \
      --region "$AWS_REGION" \
      --group-name "$sg_name" \
      --description "$desc" \
      --vpc-id "$vpc_id" \
      --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$sg_name},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
      --query "GroupId" \
      --output text)
    echo "[CREATED] $sg_name -> $sg_id" >&2
  else
    echo "[OK] Security group '$sg_name' already exists: $sg_id" >&2
  fi

  echo "$sg_id"
}

authorize_tcp_22() {
  local sg_id="$1"
  local cidr="$2"
  local desc="$3"
  aws ec2 authorize-security-group-ingress \
    --region "$AWS_REGION" \
    --group-id "$sg_id" \
    --ip-permissions "IpProtocol=tcp,FromPort=22,ToPort=22,IpRanges=[{CidrIp=$cidr,Description=\"$desc\"}]" \
    2>/dev/null || echo "[OK] TCP/22 from $cidr already exists on $sg_id (or check conflicts)"
}

authorize_icmp_echo() {
  local sg_id="$1"
  local cidr="$2"
  local desc="$3"
  aws ec2 authorize-security-group-ingress \
    --region "$AWS_REGION" \
    --group-id "$sg_id" \
    --ip-permissions "IpProtocol=icmp,FromPort=8,ToPort=0,IpRanges=[{CidrIp=$cidr,Description=\"$desc\"}]" \
    2>/dev/null || echo "[OK] ICMP Type 8 Code 0 from $cidr already exists on $sg_id"
}

SG_BASTION_ID=$(create_sg_if_missing "$VPC_A_ID" "ewb-sg-bastion" "Bastion SSH from student public IP only")
SG_APP_A_ID=$(create_sg_if_missing "$VPC_A_ID" "ewb-sg-app-a" "App-A SSH from bastion and ICMP from App-B")
SG_APP_B_ID=$(create_sg_if_missing "$VPC_B_ID" "ewb-sg-app-b" "App-B SSH from bastion and ICMP from App-A")

# Rules for ewb-sg-bastion
authorize_tcp_22 "$SG_BASTION_ID" "$MY_PUBLIC_CIDR" "Student laptop SSH access"

# Rules for ewb-sg-app-a
authorize_tcp_22 "$SG_APP_A_ID" "10.10.1.10/32" "SSH via ProxyJump from ewb-bastion"
authorize_icmp_echo "$SG_APP_A_ID" "10.20.1.10/32" "ICMP Echo Request from ewb-app-b"

# Rules for ewb-sg-app-b
authorize_tcp_22 "$SG_APP_B_ID" "10.10.1.10/32" "SSH via ProxyJump from ewb-bastion"
authorize_icmp_echo "$SG_APP_B_ID" "10.10.2.10/32" "ICMP Echo Request from ewb-app-a"

echo ""
echo "=== Verification: Security Group Inbound Rules ==="
aws ec2 describe-security-groups \
  --region "$AWS_REGION" \
  --group-ids "$SG_BASTION_ID" "$SG_APP_A_ID" "$SG_APP_B_ID" \
  --query "SecurityGroups[].{Name:GroupName,GroupId:GroupId,Inbound:IpPermissions[].{Proto:IpProtocol,From:FromPort,To:ToPort,CIDRs:IpRanges[].CidrIp}}" \
  --output json

echo ""
echo "export SG_BASTION_ID=\"$SG_BASTION_ID\""
echo "export SG_APP_A_ID=\"$SG_APP_A_ID\""
echo "export SG_APP_B_ID=\"$SG_APP_B_ID\""
