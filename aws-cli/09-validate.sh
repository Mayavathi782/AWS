#!/usr/bin/env bash
# ==============================================================================
# 09-validate.sh
# Verifies AWS control-plane configuration against all workbook requirements
# and prints the local SSH/ping commands for data-plane verification.
# ==============================================================================
set -euo pipefail

AWS_REGION="${AWS_REGION:-ap-south-1}"
PROJECT_TAG="${PROJECT_TAG:-EWB-VPC-Peering}"

echo "============================================================"
echo " AWS VPC PEERING — CONTROL PLANE VALIDATION ($AWS_REGION)"
echo "============================================================"

echo ""
echo "[1/6] VPCs (expect 10.10.0.0/16 and 10.20.0.0/16):"
aws ec2 describe-vpcs \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "Vpcs[].{Name:Tags[?Key=='Name']|[0].Value,VpcId:VpcId,CIDR:CidrBlock,State:State}" \
  --output table

echo ""
echo "[2/6] Subnets (expect AutoPublicIP=False on private subnets):"
aws ec2 describe-subnets \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "Subnets[].{Name:Tags[?Key=='Name']|[0].Value,SubnetId:SubnetId,CIDR:CidrBlock,AZ:AvailabilityZone,AutoPublicIP:MapPublicIpOnLaunch}" \
  --output table

echo ""
echo "[3/6] Internet Gateways (expect ewb-igw-a attached ONLY to ewb-vpc-a):"
aws ec2 describe-internet-gateways \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "InternetGateways[].{Name:Tags[?Key=='Name']|[0].Value,IGW:InternetGatewayId,AttachedVPC:Attachments[0].VpcId,State:Attachments[0].State}" \
  --output table

echo ""
echo "[4/6] VPC Peering (expect status = active):"
aws ec2 describe-vpc-peering-connections \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "VpcPeeringConnections[].{Name:Tags[?Key=='Name']|[0].Value,PcxId:VpcPeeringConnectionId,Status:Status.Code,Req:RequesterVpcInfo.VpcId,Acc:AccepterVpcInfo.VpcId}" \
  --output table

echo ""
echo "[5/6] EC2 Instances (expect PublicIP ONLY on ewb-bastion; None on App-A & App-B):"
aws ec2 describe-instances \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].{Name:Tags[?Key=='Name']|[0].Value,InstanceId:InstanceId,State:State.Name,PrivateIP:PrivateIpAddress,PublicIP:PublicIpAddress}" \
  --output table

echo ""
echo "[6/6] Security Groups (verify NO 0.0.0.0/0 inbound rules):"
aws ec2 describe-security-groups \
  --region "$AWS_REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "SecurityGroups[].{Name:GroupName,GroupId:GroupId,Inbound:IpPermissions[].{Proto:IpProtocol,From:FromPort,To:ToPort,Sources:IpRanges[].CidrIp}}" \
  --output json

echo ""
echo "============================================================"
echo " DATA-PLANE TESTS TO RUN ON YOUR LOCAL COMPUTER"
echo "============================================================"
echo "  1. ssh ewb-bastion"
echo "  2. ssh ewb-app-a    -> run: hostname && hostname -I && ping -c 4 10.20.1.10"
echo "  3. ssh ewb-app-b    -> run: hostname && hostname -I && ping -c 4 10.10.2.10"
echo "  4. Controlled failure: temporarily remove ONLY ICMP Echo Request (10.10.2.10/32)"
echo "     from ewb-sg-app-b, re-run 'ping -c 4 10.20.1.10' from App-A (expect failure),"
echo "     restore the exact rule, and re-run 'ping -c 4 10.20.1.10' (expect 0% loss)."
