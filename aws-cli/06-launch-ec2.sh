#!/usr/bin/env bash
# ==============================================================================
# 06-launch-ec2.sh
# Creates RSA key pair 'ewb-lab' (saved locally to ~/.ssh/ewb-lab.pem) and
# launches the three Amazon Linux 2023 t3.micro instances:
#   - ewb-bastion (ewb-a-public,  10.10.1.10, Public IPv4: Enabled)
#   - ewb-app-a   (ewb-a-private, 10.10.2.10, Public IPv4: Disabled)
#   - ewb-app-b   (ewb-b-private, 10.20.1.10, Public IPv4: Disabled)
# Root EBS volumes use DeleteOnTermination=true.
# NEVER copy the .pem file onto any EC2 instance.
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
STUDENT_NAME="${STUDENT_NAME:-Mayavathi E}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t3.micro}"
KEY_NAME="${KEY_NAME:-ewb-lab}"
PEM_PATH="${PEM_PATH:-$HOME/.ssh/${KEY_NAME}.pem}"

# 1. Create local RSA key pair if not already in AWS
KEY_EXISTS=$(aws ec2 describe-key-pairs \
  --region "$AWS_REGION" \
  --filters "Name=key-name,Values=$KEY_NAME" \
  --query "KeyPairs[0].KeyName" \
  --output text)

if [[ -z "$KEY_EXISTS" || "$KEY_EXISTS" == "None" ]]; then
  echo "[INFO] Creating RSA key pair '$KEY_NAME' and saving privately to $PEM_PATH..."
  mkdir -p "$(dirname "$PEM_PATH")"
  aws ec2 create-key-pair \
    --region "$AWS_REGION" \
    --key-name "$KEY_NAME" \
    --key-type rsa \
    --key-format pem \
    --tag-specifications "ResourceType=key-pair,Tags=[{Key=Name,Value=$KEY_NAME},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "KeyMaterial" \
    --output text > "$PEM_PATH"
  chmod 400 "$PEM_PATH"
  echo "[CREATED] Local key saved at $PEM_PATH with permissions 400."
else
  echo "[OK] Key pair '$KEY_NAME' already exists in AWS. Ensure your local PEM is at $PEM_PATH (chmod 400)."
fi

# 2. Look up latest official Amazon Linux 2023 x86_64 AMI in the target Region
echo "[INFO] Resolving latest Amazon Linux 2023 x86_64 AMI in $AWS_REGION..."
AL2023_AMI_ID=$(aws ssm get-parameter \
  --region "$AWS_REGION" \
  --name "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" \
  --query "Parameter.Value" \
  --output text)
echo "[OK] Using AMI: $AL2023_AMI_ID"

# Resolve Subnet and Security Group IDs
SUBNET_A_PUBLIC_ID="${SUBNET_A_PUBLIC_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-a-public" --query "Subnets[0].SubnetId" --output text)}"
SUBNET_A_PRIVATE_ID="${SUBNET_A_PRIVATE_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-a-private" --query "Subnets[0].SubnetId" --output text)}"
SUBNET_B_PRIVATE_ID="${SUBNET_B_PRIVATE_ID:-$(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-b-private" --query "Subnets[0].SubnetId" --output text)}"

SG_BASTION_ID="${SG_BASTION_ID:-$(aws ec2 describe-security-groups --region "$AWS_REGION" --filters "Name=group-name,Values=ewb-sg-bastion" --query "SecurityGroups[0].GroupId" --output text)}"
SG_APP_A_ID="${SG_APP_A_ID:-$(aws ec2 describe-security-groups --region "$AWS_REGION" --filters "Name=group-name,Values=ewb-sg-app-a" --query "SecurityGroups[0].GroupId" --output text)}"
SG_APP_B_ID="${SG_APP_B_ID:-$(aws ec2 describe-security-groups --region "$AWS_REGION" --filters "Name=group-name,Values=ewb-sg-app-b" --query "SecurityGroups[0].GroupId" --output text)}"

launch_if_missing() {
  local name="$1"
  local subnet_id="$2"
  local sg_id="$3"
  local private_ip="$4"
  local assoc_public="$5" # true or false

  local existing_id
  existing_id=$(aws ec2 describe-instances \
    --region "$AWS_REGION" \
    --filters "Name=tag:Name,Values=$name" "Name=tag:Project,Values=$PROJECT_TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query "Reservations[0].Instances[0].InstanceId" \
    --output text)

  if [[ -n "$existing_id" && "$existing_id" != "None" ]]; then
    echo "[OK] Instance '$name' already exists: $existing_id" >&2
    echo "$existing_id"
    return 0
  fi

  echo "[INFO] Launching '$name' ($INSTANCE_TYPE) in $subnet_id at $private_ip (PublicIP=$assoc_public)..." >&2
  local iid
  iid=$(aws ec2 run-instances \
    --region "$AWS_REGION" \
    --image-id "$AL2023_AMI_ID" \
    --instance-type "$INSTANCE_TYPE" \
    --key-name "$KEY_NAME" \
    --network-interfaces "DeviceIndex=0,SubnetId=$subnet_id,Groups=[$sg_id],PrivateIpAddress=$private_ip,AssociatePublicIpAddress=$assoc_public" \
    --block-device-mappings "DeviceName=/dev/xvda,Ebs={VolumeSize=8,VolumeType=gp3,DeleteOnTermination=true}" \
    --tag-specifications \
      "ResourceType=instance,Tags=[{Key=Name,Value=$name},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
      "ResourceType=volume,Tags=[{Key=Name,Value=${name}-root},{Key=Project,Value=$PROJECT_TAG},{Key=Student,Value=$STUDENT_NAME}]" \
    --query "Instances[0].InstanceId" \
    --output text)

  echo "[CREATED] $name -> $iid" >&2
  echo "$iid"
}

BASTION_ID=$(launch_if_missing "ewb-bastion" "$SUBNET_A_PUBLIC_ID" "$SG_BASTION_ID" "10.10.1.10" "true")
APP_A_ID=$(launch_if_missing "ewb-app-a" "$SUBNET_A_PRIVATE_ID" "$SG_APP_A_ID" "10.10.2.10" "false")
APP_B_ID=$(launch_if_missing "ewb-app-b" "$SUBNET_B_PRIVATE_ID" "$SG_APP_B_ID" "10.20.1.10" "false")

echo "[INFO] Waiting for all three instances to reach 'running' and pass status checks..."
aws ec2 wait instance-status-ok --region "$AWS_REGION" --instance-ids "$BASTION_ID" "$APP_A_ID" "$APP_B_ID"

echo ""
echo "=== Checkpoint 02 Verification: EC2 Instances ==="
aws ec2 describe-instances \
  --region "$AWS_REGION" \
  --instance-ids "$BASTION_ID" "$APP_A_ID" "$APP_B_ID" \
  --query "Reservations[].Instances[].{Name:Tags[?Key=='Name']|[0].Value,InstanceId:InstanceId,State:State.Name,PrivateIP:PrivateIpAddress,PublicIP:PublicIpAddress,Subnet:SubnetId}" \
  --output table

BASTION_PUBLIC_IP=$(aws ec2 describe-instances \
  --region "$AWS_REGION" \
  --instance-ids "$BASTION_ID" \
  --query "Reservations[0].Instances[0].PublicIpAddress" \
  --output text)

echo ""
echo "export BASTION_ID=\"$BASTION_ID\""
echo "export APP_A_ID=\"$APP_A_ID\""
echo "export APP_B_ID=\"$APP_B_ID\""
echo "export BASTION_PUBLIC_IP=\"$BASTION_PUBLIC_IP\""
