# EWB AWS VPC Peering – Student Project Implementation

**Source Workbook:** `EWB-Courses-AWS-VPC-Peering-Student-Project.pdf` (EWB Cloud Labs – AWS Architect Associate, Project 01 / Oct 2026)  
**Student Name:** `Mayavathi E` (`2024-2028 batch`)  
**Target AWS Region:** `ap-south-1` (Mumbai)  
**Tagging Standard:** `Project = EWB-VPC-Peering`, `Student = Mayavathi E`

---

## Project Overview

This project implements a two-VPC AWS networking architecture (`ewb-vpc-a` and `ewb-vpc-b`) connected via a same-account, same-region AWS VPC Peering connection (`ewb-a-b-peer`). It demonstrates secure, bidirectional private IPv4 communication between two private Amazon Linux 2023 application servers (`ewb-app-a` and `ewb-app-b`) administered through a single public bastion host (`ewb-bastion`) using SSH `ProxyJump`—without assigning public IPv4 addresses to either application server, without copying private keys onto EC2, and without deploying a NAT Gateway.

---

## Architecture Diagram

![EWB AWS VPC Peering Architecture](architecture/architecture-diagram.png)

- Vector version: [architecture/architecture-diagram.svg](architecture/architecture-diagram.svg)
- Detailed IP plan & inventory template: [architecture/network-design.md](architecture/network-design.md)

---

## AWS Services Used

- **Amazon VPC** (`ewb-vpc-a`, `ewb-vpc-b`, Subnets, Custom Route Tables, Internet Gateway `ewb-igw-a`, VPC Peering `ewb-a-b-peer`)
- **Amazon EC2** (`t3.micro`, Amazon Linux 2023 x86_64, Key Pair `ewb-lab`)
- **Amazon EBS** (`gp3` 8 GiB root volumes with `DeleteOnTermination=true`)
- **VPC Security Groups** (`ewb-sg-bastion`, `ewb-sg-app-a`, `ewb-sg-app-b`) & default Network ACLs

---

## VPC, Subnet & Instance Details

| Resource | Name Tag | CIDR / Private IPv4 | Public IPv4 | Route Table |
| :--- | :--- | :--- | :--- | :--- |
| VPC A | `ewb-vpc-a` | `10.10.0.0/16` | N/A | N/A |
| Public Subnet A | `ewb-a-public` | `10.10.1.0/24` | Disabled at subnet | `ewb-rt-a-public` |
| Private Subnet A | `ewb-a-private` | `10.10.2.0/24` | Disabled | `ewb-rt-a-private` |
| VPC B | `ewb-vpc-b` | `10.20.0.0/16` | N/A | N/A |
| Private Subnet B | `ewb-b-private` | `10.20.1.0/24` | Disabled | `ewb-rt-b-private` |
| Bastion EC2 | `ewb-bastion` | `10.10.1.10` | Enabled | `ewb-rt-a-public` |
| App Server A | `ewb-app-a` | `10.10.2.10` | **None (Disabled)** | `ewb-rt-a-private` |
| App Server B | `ewb-app-b` | `10.20.1.10` | **None (Disabled)** | `ewb-rt-b-private` |

---

## VPC Peering & Routing Configuration

- **Peering Connection:** `ewb-a-b-peer` (Requester: `ewb-vpc-a`, Accepter: `ewb-vpc-b`, same account, same Region `ap-south-1`, one-to-one and non-transitive).
- **Route Tables:**
  - `ewb-rt-a-public` (`ewb-a-public`): `10.10.0.0/16 -> local`, `0.0.0.0/0 -> ewb-igw-a`, `10.20.0.0/16 -> ewb-a-b-peer` (for Bastion `ProxyJump` SSH to App-B).
  - `ewb-rt-a-private` (`ewb-a-private`): `10.10.0.0/16 -> local`, `10.20.0.0/16 -> ewb-a-b-peer` (forward path).
  - `ewb-rt-b-private` (`ewb-b-private`): `10.20.0.0/16 -> local`, `10.10.0.0/16 -> ewb-a-b-peer` (return path).
- **Isolation Guarantee:** VPC B has no Internet Gateway, no NAT Gateway, and no `0.0.0.0/0` route, and cannot use VPC A's IGW over VPC Peering.

---

## Security Group Rules (Inbound)

| Security Group | VPC | Protocol / Port | Source | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `ewb-sg-bastion` | `ewb-vpc-a` | SSH (TCP `22`) | `<MY_PUBLIC_IP>/32` | Admin SSH from local machine only |
| `ewb-sg-app-a` | `ewb-vpc-a` | SSH (TCP `22`) | `10.10.1.10/32` | SSH via `ProxyJump` from Bastion |
| `ewb-sg-app-a` | `ewb-vpc-a` | Custom ICMP Echo Request (`8`/`0`) | `10.20.1.10/32` | Reverse ping from `ewb-app-b` |
| `ewb-sg-app-b` | `ewb-vpc-b` | SSH (TCP `22`) | `10.10.1.10/32` | SSH via `ProxyJump` from Bastion |
| `ewb-sg-app-b` | `ewb-vpc-b` | Custom ICMP Echo Request (`8`/`0`) | `10.10.2.10/32` | Forward ping from `ewb-app-a` |

---

## SSH & Connectivity Testing Status

> **Current Status:** Phases 1–3 (PDF Analysis, Architecture Design, AWS CLI Scripts, SSH `ProxyJump` Config, and Documentation) are complete. Live AWS execution, testing, evidence screenshots, and final PDF report generation are **pending AWS authentication and live deployment**.

Planned tests (see [documentation/implementation-guide.md](documentation/implementation-guide.md)):
1. **Baseline Failure:** `ping -c 4 10.20.1.10` from `ewb-app-a` before peering -> `0` replies *(Pending live execution)*.
2. **Forward Ping Success:** `ping -c 4 10.20.1.10` from `ewb-app-a` after peering & routes -> `4` replies, `0%` loss *(Pending live execution)*.
3. **Reverse Ping Success:** `ping -c 4 10.10.2.10` from `ewb-app-b` -> `4` replies, `0%` loss *(Pending live execution)*.
4. **Private SSH (`ProxyJump`):** `ssh ewb-app-b` from local laptop -> shell on `10.20.1.10` *(Pending live execution)*.
5. **Public IPv4 Isolation:** Verify App-A and App-B have empty Public IPv4 fields *(Pending live execution)*.
6. **Controlled ICMP Failure & Recovery:** Temporarily remove ICMP rule on `ewb-sg-app-b` -> ping fails -> restore exact rule -> ping succeeds *(Pending live execution)*.

---

## Project Structure

```text
EWB-AWS-VPC-PEERING/
├── .gitignore
├── README.md
├── architecture/
│   ├── architecture-diagram.png
│   ├── architecture-diagram.svg
│   └── network-design.md
├── aws-cli/
│   ├── 01-create-vpc.sh
│   ├── 02-create-subnets.sh
│   ├── 03-create-internet-gateway.sh
│   ├── 04-create-route-tables.sh
│   ├── 05-create-security-groups.sh
│   ├── 06-launch-ec2.sh
│   ├── 07-create-vpc-peering.sh
│   ├── 08-configure-peering-routes.sh
│   ├── 09-validate.sh
│   └── 10-cleanup.sh
├── ssh/
│   └── ssh-config-example
├── documentation/
│   ├── implementation-guide.md
│   ├── route-table-explanation.md
│   ├── security-rules.md
│   ├── troubleshooting.md
│   ├── viva-questions.md
│   └── submission-checklist.md
├── evidence/
└── report/
```

---

## Deployment & Cleanup Instructions

1. **Authenticate AWS CLI** (`aws login --remote` in WSL Ubuntu, region `ap-south-1`).
2. **Run deployment scripts sequentially** (`aws-cli/01-create-vpc.sh` through `08-configure-peering-routes.sh`, capturing the baseline ping failure between `06` and `07`).
3. **Configure local SSH** using [ssh/ssh-config-example](ssh/ssh-config-example) (`chmod 400 ~/.ssh/ewb-lab.pem`) and run `aws-cli/09-validate.sh` + connectivity/failure tests.
4. **Cleanup safely** only after saving all screenshots and generating the PDF report:
   ```bash
   bash aws-cli/10-cleanup.sh --confirm-delete
   ```

---

## Cost & Security Guardrails

- Running 3 `t3.micro` instances, 3 × 8 GiB `gp3` EBS volumes, and 1 public IPv4 address (`ewb-bastion`) can incur AWS charges depending on Free Tier eligibility, credits, and regional pricing. Keep resources only for the lab duration and run cleanup immediately afterward.
- Private keys (`*.pem`), `.aws/`, `.env`, and credentials are strictly excluded via [`.gitignore`](.gitignore) and must never be committed or uploaded to EC2.
