#!/usr/bin/env bash
# ==============================================================================
# 08-configure-peering-routes.sh
# Configures peering routes across ALL THREE route tables using the active pcx-ID:
#   - ewb-rt-a-private: 10.20.0.0/16 -> pcx-ID  (Forward path: App-A -> App-B)
#   - ewb-rt-b-private: 10.10.0.0/16 -> pcx-ID  (Return path: App-B -> VPC A)
#   - ewb-rt-a-public:  10.20.0.0/16 -> pcx-ID  (Bastion ProxyJump SSH -> App-B)
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"

PCX_ID="${PCX_ID:-$(aws ec2 describe-vpc-peering-connections --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-a-b-peer" "Name=status-code,Values=active" --query "VpcPeeringConnections[0].VpcPeeringConnectionId" --output text)}"
RT_A_PUBLIC_ID="${RT_A_PUBLIC_ID:-$(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-rt-a-public" --query "RouteTables[0].RouteTableId" --output text)}"
RT_A_PRIVATE_ID="${RT_A_PRIVATE_ID:-$(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-rt-a-private" --query "RouteTables[0].RouteTableId" --output text)}"
RT_B_PRIVATE_ID="${RT_B_PRIVATE_ID:-$(aws ec2 describe-route-tables --region "$AWS_REGION" --filters "Name=tag:Name,Values=ewb-rt-b-private" --query "RouteTables[0].RouteTableId" --output text)}"

if [[ -z "$PCX_ID" || "$PCX_ID" == "None" ]]; then
  echo "[ERROR] Active peering connection 'ewb-a-b-peer' not found. Run 07-create-vpc-peering.sh first." >&2
  exit 1
fi

upsert_peering_route() {
  local rt_id="$1"
  local rt_name="$2"
  local dest_cidr="$3"

  echo "[INFO] Setting route $dest_cidr -> $PCX_ID on $rt_name ($rt_id)..."
  aws ec2 replace-route \
    --region "$AWS_REGION" \
    --route-table-id "$rt_id" \
    --destination-cidr-block "$dest_cidr" \
    --vpc-peering-connection-id "$PCX_ID" 2>/dev/null || \
  aws ec2 create-route \
    --region "$AWS_REGION" \
    --route-table-id "$rt_id" \
    --destination-cidr-block "$dest_cidr" \
    --vpc-peering-connection-id "$PCX_ID" >/dev/null
}

upsert_peering_route "$RT_A_PRIVATE_ID" "ewb-rt-a-private" "10.20.0.0/16"
upsert_peering_route "$RT_B_PRIVATE_ID" "ewb-rt-b-private" "10.10.0.0/16"
upsert_peering_route "$RT_A_PUBLIC_ID"  "ewb-rt-a-public"  "10.20.0.0/16"

echo ""
echo "=== Checkpoint 04 Verification: All Three Route Tables ==="
aws ec2 describe-route-tables \
  --region "$AWS_REGION" \
  --route-table-ids "$RT_A_PUBLIC_ID" "$RT_A_PRIVATE_ID" "$RT_B_PRIVATE_ID" \
  --query "RouteTables[].{Name:Tags[?Key=='Name']|[0].Value,RouteTableId:RouteTableId,Subnets:Associations[].SubnetId,Routes:Routes[].{Dest:DestinationCidrBlock,Target:GatewayId||VpcPeeringConnectionId,State:State}}" \
  --output json
