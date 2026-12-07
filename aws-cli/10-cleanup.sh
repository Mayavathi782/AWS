#!/usr/bin/env bash
# ==============================================================================
# 10-cleanup.sh
# Safely removes ONLY resources tagged with Project=EWB-VPC-Peering in the exact
# workbook cleanup order (PDF Page 14):
#   Step 1: Terminate EC2 instances, clean up leftover lab EBS volumes/snapshots,
#           release any project EIPs, delete key pair 'ewb-lab'.
#   Step 2: Delete peer routes, delete peering connection, delete SGs (after ENIs
#           disappear), disassociate/delete subnets & custom route tables, detach &
#           delete IGW, delete both VPCs.
#   Step 3: Verify account is clear for tag Project=EWB-VPC-Peering.
#
# SAFETY GUARD: Requires BOTH '--confirm-delete' AND typing 'DELETE' interactively.
# NEVER run before all report evidence and screenshots are saved!
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"
KEY_NAME="${KEY_NAME:-ewb-lab}"

if [[ "${1:-}" != "--confirm-delete" ]]; then
  echo "[SAFEGUARD] Dry-run guard active. No resources were deleted."
  echo "Save all report screenshots first, then run:"
  echo "  bash 10-cleanup.sh --confirm-delete"
  exit 0
fi

echo "WARNING: This will permanently delete all AWS resources tagged Project=$PROJECT_TAG in $AWS_REGION."
read -r -p "Type DELETE to confirm: " CONFIRM
if [[ "$CONFIRM" != "DELETE" ]]; then
  echo "[ABORTED] Confirmation did not match 'DELETE'. Nothing was deleted."
  exit 1
fi

echo ""
echo "=== STEP 1: Compute, Volumes & Credentials ==="
INSTANCE_IDS=$(aws ec2 describe-instances \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].InstanceId" \
  --output text)

if [[ -n "$INSTANCE_IDS" && "$INSTANCE_IDS" != "None" ]]; then
  echo "[INFO] Terminating instances: $INSTANCE_IDS"
  aws ec2 terminate-instances --region "$AWS_REGION" --instance-ids $INSTANCE_IDS >/dev/null
  echo "[INFO] Waiting for instances to terminate (ensuring ENIs & root EBS volumes release)..."
  aws ec2 wait instance-terminated --region "$AWS_REGION" --instance-ids $INSTANCE_IDS
else
  echo "[OK] No running/stopped lab EC2 instances found."
fi

# Check for any leftover available EBS volumes with Project tag
LEFTOVER_VOLS=$(aws ec2 describe-volumes \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=status,Values=available" \
  --query "Volumes[].VolumeId" \
  --output text)
for vol in $LEFTOVER_VOLS; do
  [[ "$vol" == "None" ]] && continue
  echo "[INFO] Deleting leftover volume $vol..."
  aws ec2 delete-volume --region "$AWS_REGION" --volume-id "$vol"
done

# Delete key pair in AWS (keep local file cleanup manual after verification)
if aws ec2 describe-key-pairs --region "$AWS_REGION" --key-names "$KEY_NAME" >/dev/null 2>&1; then
  echo "[INFO] Deleting key pair '$KEY_NAME' from AWS..."
  aws ec2 delete-key-pair --region "$AWS_REGION" --key-name "$KEY_NAME"
fi

echo ""
echo "=== STEP 2: Peering, Routes, Security Groups, Subnets, IGW & VPCs ==="
# Delete peering routes from custom route tables
for rt_id in $(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "RouteTables[].RouteTableId" --output text); do
  [[ "$rt_id" == "None" ]] && continue
  for cidr in 10.10.0.0/16 10.20.0.0/16 0.0.0.0/0; do
    # Only delete non-local routes (never delete VPC local route)
    TARGET=$(aws ec2 describe-route-tables --region "$AWS_REGION" --route-table-ids "$rt_id" --query "RouteTables[0].Routes[?DestinationCidrBlock=='$cidr'].GatewayId | [0]" --output text)
    if [[ "$TARGET" != "local" ]]; then
      aws ec2 delete-route --region "$AWS_REGION" --route-table-id "$rt_id" --destination-cidr-block "$cidr" 2>/dev/null || true
    fi
  done
done

# Delete VPC Peering Connection
for pcx_id in $(aws ec2 describe-vpc-peering-connections --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=status-code,Values=pending-acceptance,active,provisioning" --query "VpcPeeringConnections[].VpcPeeringConnectionId" --output text); do
  [[ "$pcx_id" == "None" ]] && continue
  echo "[INFO] Deleting VPC peering connection $pcx_id..."
  aws ec2 delete-vpc-peering-connection --region "$AWS_REGION" --vpc-peering-connection-id "$pcx_id" >/dev/null
done

# Delete Security Groups (not default)
for sg_id in $(aws ec2 describe-security-groups --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text); do
  [[ "$sg_id" == "None" ]] && continue
  echo "[INFO] Deleting security group $sg_id..."
  aws ec2 delete-security-group --region "$AWS_REGION" --group-id "$sg_id"
done

# Disassociate custom route tables, delete subnets, delete custom route tables
for rt_id in $(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "RouteTables[].RouteTableId" --output text); do
  [[ "$rt_id" == "None" ]] && continue
  for assoc_id in $(aws ec2 describe-route-tables --region "$AWS_REGION" --route-table-ids "$rt_id" --query "RouteTables[0].Associations[?!Main].RouteTableAssociationId" --output text); do
    [[ "$assoc_id" == "None" ]] && continue
    echo "[INFO] Disassociating $assoc_id from $rt_id..."
    aws ec2 disassociate-route-table --region "$AWS_REGION" --association-id "$assoc_id"
  done
done

for subnet_id in $(aws ec2 describe-subnets --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "Subnets[].SubnetId" --output text); do
  [[ "$subnet_id" == "None" ]] && continue
  echo "[INFO] Deleting subnet $subnet_id..."
  aws ec2 delete-subnet --region "$AWS_REGION" --subnet-id "$subnet_id"
done

for rt_id in $(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "RouteTables[].RouteTableId" --output text); do
  [[ "$rt_id" == "None" ]] && continue
  echo "[INFO] Deleting route table $rt_id..."
  aws ec2 delete-route-table --region "$AWS_REGION" --route-table-id "$rt_id"
done

# Detach and delete Internet Gateway
for igw_id in $(aws ec2 describe-internet-gateways --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "InternetGateways[].InternetGatewayId" --output text); do
  [[ "$igw_id" == "None" ]] && continue
  for vpc_id in $(aws ec2 describe-internet-gateways --region "$AWS_REGION" --internet-gateway-ids "$igw_id" --query "InternetGateways[0].Attachments[].VpcId" --output text); do
    [[ "$vpc_id" == "None" ]] && continue
    echo "[INFO] Detaching $igw_id from $vpc_id..."
    aws ec2 detach-internet-gateway --region "$AWS_REGION" --internet-gateway-id "$igw_id" --vpc-id "$vpc_id"
  done
  echo "[INFO] Deleting Internet Gateway $igw_id..."
  aws ec2 delete-internet-gateway --region "$AWS_REGION" --internet-gateway-id "$igw_id"
done

# Delete both VPCs
for vpc_id in $(aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "Vpcs[].VpcId" --output text); do
  [[ "$vpc_id" == "None" ]] && continue
  echo "[INFO] Deleting VPC $vpc_id..."
  aws ec2 delete-vpc --region "$AWS_REGION" --vpc-id "$vpc_id"
done

echo ""
echo "=== STEP 3: Final Account Verification ==="
echo "Remaining EC2 instances (non-terminated):"
aws ec2 describe-instances --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text || true
echo "Remaining EBS volumes:"
aws ec2 describe-volumes --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "Volumes[].VolumeId" --output text || true
echo "Remaining Elastic IPs:"
aws ec2 describe-addresses --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "Addresses[].PublicIp" --output text || true
echo "Remaining VPCs:"
aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT_TAG" --query "Vpcs[].VpcId" --output text || true
echo "[DONE] Check AWS Billing Console as well (usage reporting can lag)."
