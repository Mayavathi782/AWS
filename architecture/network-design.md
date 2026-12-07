# Network Design & Resource Inventory Template

**Project:** EWB AWS VPC Peering (`Project = EWB-VPC-Peering`)  
**Student:** `Mayavathi E` (`2024-2028 batch`)  
**Region:** `ap-south-1` (Asia Pacific – Mumbai)  
**Architecture Pattern:** Hub-style Bastion in VPC A (`ewb-vpc-a`) + Private Application Servers in VPC A (`ewb-app-a`) and VPC B (`ewb-app-b`) connected via Same-Account, Same-Region VPC Peering (`ewb-a-b-peer`).

---

## 1. CIDR Plan & Non-Overlap Validation

| Scope | Resource Name | CIDR Block | IP Range | Usable Host Range (AWS reserves first 4 & last 1 per subnet) | Public IPv4 Assignment |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **VPC A** | `ewb-vpc-a` | `10.10.0.0/16` | `10.10.0.0` – `10.10.255.255` | 65,536 total IPs | N/A |
| **Subnet (Public)** | `ewb-a-public` | `10.10.1.0/24` | `10.10.1.0` – `10.10.1.255` | `10.10.1.4` – `10.10.1.254` (251 usable) | Disabled at subnet; enabled on `ewb-bastion` only |
| **Subnet (Private)** | `ewb-a-private` | `10.10.2.0/24` | `10.10.2.0` – `10.10.2.255` | `10.10.2.4` – `10.10.2.254` (251 usable) | **Disabled** |
| **VPC B** | `ewb-vpc-b` | `10.20.0.0/16` | `10.20.0.0` – `10.20.255.255` | 65,536 total IPs | N/A |
| **Subnet (Private)** | `ewb-b-private` | `10.20.1.0/24` | `10.20.1.0` – `10.20.1.255` | `10.20.1.4` – `10.20.1.254` (251 usable) | **Disabled** |

### Why These CIDRs Are Valid for VPC Peering
- **Zero VPC CIDR overlap:** `10.10.0.0/16` covers second octet `10`, while `10.20.0.0/16` covers second octet `20`. They are completely disjoint.
- **No secondary CIDR overlap:** Neither VPC has secondary IPv4 CIDRs or IPv6 CIDRs.
- **Subnet containment:** `10.10.1.0/24` and `10.10.2.0/24` fall strictly inside `10.10.0.0/16`; `10.20.1.0/24` falls strictly inside `10.20.0.0/16`.
- **AWS Reserved Subnet Addresses (per `/24`):**
  - `.0` = Network address
  - `.1` = AWS VPC Router
  - `.2` = AWS DNS Server
  - `.3` = Reserved by AWS for future use
  - `.255` = Network broadcast address
  - Our chosen static private IPs (`10.10.1.10`, `10.10.2.10`, `10.20.1.10`) sit cleanly inside the usable `.4–.254` host range.

---

## 2. EC2 Instance Plan

| Instance Name | VPC | Subnet | Private IPv4 | Public IPv4 | OS / Instance Type | Key Pair | Security Group |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `ewb-bastion` | `ewb-vpc-a` | `ewb-a-public` | `10.10.1.10` | **Enabled** | Amazon Linux 2023 / `t3.micro` | `ewb-lab` | `ewb-sg-bastion` |
| `ewb-app-a` | `ewb-vpc-a` | `ewb-a-private` | `10.10.2.10` | **Disabled (None)** | Amazon Linux 2023 / `t3.micro` | `ewb-lab` | `ewb-sg-app-a` |
| `ewb-app-b` | `ewb-vpc-b` | `ewb-b-private` | `10.20.1.10` | **Disabled (None)** | Amazon Linux 2023 / `t3.micro` | `ewb-lab` | `ewb-sg-app-b` |

- **Storage:** Small root EBS volume (Amazon Linux 2023 default 8 GiB `gp3`), **Delete on termination = Yes**.
- **Key Hygiene:** Private key `ewb-lab.pem` stays exclusively on the student's local laptop (`~/.ssh/ewb-lab.pem`, `chmod 400`).

---

## 3. Route Table Plan

### `ewb-rt-a-public` (Explicitly associated with `ewb-a-public`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.10.0.0/16` | `local` | Bastion <-> App-A communication inside VPC A |
| `0.0.0.0/0` | `ewb-igw-a` (`igw-...`) | Inbound/outbound internet access for the public bastion only |
| `10.20.0.0/16` | `ewb-a-b-peer` (`pcx-...`) | Allows Bastion SSH ProxyJump to reach `ewb-app-b` in VPC B |

### `ewb-rt-a-private` (Explicitly associated with `ewb-a-private`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.10.0.0/16` | `local` | App-A <-> Bastion communication inside VPC A |
| `10.20.0.0/16` | `ewb-a-b-peer` (`pcx-...`) | Forward path from App-A (`10.10.2.10`) to App-B (`10.20.1.10`) |

### `ewb-rt-b-private` (Explicitly associated with `ewb-b-private`)
| Destination | Target | Purpose |
| :--- | :--- | :--- |
| `10.20.0.0/16` | `local` | Internal VPC B routing |
| `10.10.0.0/16` | `ewb-a-b-peer` (`pcx-...`) | Return path from App-B (`10.20.1.10`) back to App-A (`10.10.2.10`) and Bastion (`10.10.1.10`) |

> **Important:** Neither `ewb-rt-a-private` nor `ewb-rt-b-private` has a `0.0.0.0/0` route or NAT Gateway. VPC B has no IGW and **does not** gain internet access through VPC A over VPC Peering.

---

## 4. Security Group Plan (Inbound Rules)

| Security Group | VPC | Protocol / Type | Port / ICMP | Source CIDR | Reason |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ewb-sg-bastion` | `ewb-vpc-a` | SSH (TCP) | `22` | `<MY_PUBLIC_IP>/32` | Admin SSH from local laptop only (never `0.0.0.0/0`) |
| `ewb-sg-app-a` | `ewb-vpc-a` | SSH (TCP) | `22` | `10.10.1.10/32` | SSH via `ProxyJump` from Bastion private IP |
| `ewb-sg-app-a` | `ewb-vpc-a` | Custom ICMP - IPv4 | Type `8`, Code `0` (Echo Request) | `10.20.1.10/32` | Reverse ping test from `ewb-app-b` |
| `ewb-sg-app-b` | `ewb-vpc-b` | SSH (TCP) | `22` | `10.10.1.10/32` | SSH via `ProxyJump` from Bastion private IP |
| `ewb-sg-app-b` | `ewb-vpc-b` | Custom ICMP - IPv4 | Type `8`, Code `0` (Echo Request) | `10.10.2.10/32` | Forward ping test from `ewb-app-a` |

- **Outbound Rules:** Keep default Allow All (`0.0.0.0/0`).
- **Network ACLs:** Keep default Allow All VPC NACLs.

---

## 5. AWS Resource Inventory (Live Tracking Template)

> **Rule:** Never invent AWS resource IDs. Fill in actual IDs immediately after creating each resource in Phase 4.

| Resource Type | Name Tag | Actual AWS Resource ID | Region / AZ | CIDR / IP Details | Tags Applied |
| :--- | :--- | :--- | :--- | :--- | :--- |
| VPC A | `ewb-vpc-a` | `[PENDING AWS EXECUTION]` | `ap-south-1` | `10.10.0.0/16` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| VPC B | `ewb-vpc-b` | `[PENDING AWS EXECUTION]` | `ap-south-1` | `10.20.0.0/16` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Public Subnet A | `ewb-a-public` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | `10.10.1.0/24` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Private Subnet A | `ewb-a-private` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | `10.10.2.0/24` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Private Subnet B | `ewb-b-private` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | `10.20.1.0/24` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Internet Gateway | `ewb-igw-a` | `[PENDING AWS EXECUTION]` | `ap-south-1` | Attached to `ewb-vpc-a` only | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Route Table (A Public) | `ewb-rt-a-public` | `[PENDING AWS EXECUTION]` | `ewb-vpc-a` | `local`, `0.0.0.0/0 -> igw`, `10.20.0.0/16 -> pcx` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Route Table (A Private) | `ewb-rt-a-private` | `[PENDING AWS EXECUTION]` | `ewb-vpc-a` | `local`, `10.20.0.0/16 -> pcx` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Route Table (B Private) | `ewb-rt-b-private` | `[PENDING AWS EXECUTION]` | `ewb-vpc-b` | `local`, `10.10.0.0/16 -> pcx` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Security Group (Bastion) | `ewb-sg-bastion` | `[PENDING AWS EXECUTION]` | `ewb-vpc-a` | SSH `22` from `<MY_IP>/32` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Security Group (App-A) | `ewb-sg-app-a` | `[PENDING AWS EXECUTION]` | `ewb-vpc-a` | SSH `22` from `10.10.1.10/32`, ICMP from `10.20.1.10/32` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| Security Group (App-B) | `ewb-sg-app-b` | `[PENDING AWS EXECUTION]` | `ewb-vpc-b` | SSH `22` from `10.10.1.10/32`, ICMP from `10.10.2.10/32` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| EC2 Key Pair | `ewb-lab` | `[PENDING AWS EXECUTION]` | `ap-south-1` | RSA `.pem` stored locally only | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| EC2 Bastion | `ewb-bastion` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | Private: `10.10.1.10` / Public: `[PENDING]` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| EC2 App-A | `ewb-app-a` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | Private: `10.10.2.10` / Public: **None** | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| EC2 App-B | `ewb-app-b` | `[PENDING AWS EXECUTION]` | `[PENDING AZ]` | Private: `10.20.1.10` / Public: **None** | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
| VPC Peering | `ewb-a-b-peer` | `[PENDING AWS EXECUTION]` | `ap-south-1` | Requester: `ewb-vpc-a`, Accepter: `ewb-vpc-b`, Status: `[PENDING]` | `Project=EWB-VPC-Peering`, `Student=Mayavathi E` |
