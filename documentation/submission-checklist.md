# PDF Requirement & Submission Checklist

**Primary Source of Truth:** `EWB-Courses-AWS-VPC-Peering-Student-Project.pdf` (14 pages)

---

## Part 1: Page-Wise PDF Requirement Checklist (Pages 1–14)

| PDF Page | Section | Exact Requirement | Status |
| :--- | :--- | :--- | :--- |
| **Page 1** | Cover | Project title: *AWS VPC Peering – Connect two VPCs. Prove private connectivity.* Record Student Name, Batch, Project 01 / Oct 2026. Architecture summary: 2 VPCs (`10.10.0.0/16`, `10.20.0.0/16`), 3 EC2 instances, 1 peering connection (`pcx`). | [ ] Pending Report |
| **Page 2** | 01 / Project Brief | Keep both application servers private (no public IPv4). Use one public bastion in VPC A. Use one AWS account, one Region (prefer `ap-south-1` Mumbai). Use Amazon Linux 2023 and local OpenSSH (or WSL on Windows). Confirm account credits & pricing; **no NAT Gateway**; plan cleanup on Page 14. | [x] Analyzed |
| **Page 3** | 02 / Architecture | Conceptual architecture: Local Laptop -> SSH/22 -> IGW (attached to VPC A) -> Public subnet A (`10.10.1.0/24`, Bastion `10.10.1.10`) -> Private subnet A (`10.10.2.0/24`, App-A `10.10.2.10`) & via Bastion/Peering -> Private subnet B (`10.20.1.0/24`, App-B `10.20.1.10`). VPC B has **no IGW** and **no internet access through VPC A**. | [ ] Pending Diagram |
| **Page 4** | 03 / Resource Plan | Exact resource names and CIDRs/IPs: `ewb-vpc-a` (`10.10.0.0/16`), `ewb-a-public` (`10.10.1.0/24`), `ewb-a-private` (`10.10.2.0/24`), `ewb-vpc-b` (`10.20.0.0/16`), `ewb-b-private` (`10.20.1.0/24`), `ewb-bastion` (`10.10.1.10` + public IPv4), `ewb-app-a` (`10.10.2.10`, no public IP), `ewb-app-b` (`10.20.1.10`, no public IP), `ewb-igw-a`, `ewb-rt-a-public`, `ewb-rt-a-private`, `ewb-rt-b-private`, `ewb-sg-bastion`, `ewb-sg-app-a`, `ewb-sg-app-b`, `ewb-a-b-peer`, key pair `ewb-lab`. Tags on every resource: `Project = EWB-VPC-Peering`, `Student = <YOUR_NAME>`. Record all actual IDs. | [ ] Pending AWS |
| **Page 5** | 04 / Build the Network (VPC A) | Create VPC A using **VPC only** (`10.10.0.0/16`, no IPv6, Default tenancy). Create `ewb-a-public` (`10.10.1.0/24`) and `ewb-a-private` (`10.10.2.0/24`) in the same AZ where available. Create & attach `ewb-igw-a`. Create `ewb-rt-a-public` (associate `ewb-a-public`, add `0.0.0.0/0 -> ewb-igw-a`, keep `local`). Create `ewb-rt-a-private` (associate `ewb-a-private`, keep `local` only, leave auto-assign public IPv4 disabled). **Checkpoint 01:** Capture subnet associations, public default route, and private route table (`local` only). | [ ] Pending AWS |
| **Page 6** | 05 / Network & Security (VPC B & SGs) | Create `ewb-vpc-b` (`10.20.0.0/16`), `ewb-b-private` (`10.20.1.0/24`, auto-assign public IPv4 disabled), `ewb-rt-b-private` (associate `ewb-b-private`, `local` only, no IGW). Create 3 SGs with exact inbound rules: `ewb-sg-bastion` (SSH TCP 22 from `<MY_PUBLIC_IP>/32`), `ewb-sg-app-a` (SSH TCP 22 from `10.10.1.10/32`; Custom ICMP Echo Request Type 8 Code 0 from `10.20.1.10/32`), `ewb-sg-app-b` (SSH TCP 22 from `10.10.1.10/32`; Custom ICMP Echo Request Type 8 Code 0 from `10.10.2.10/32`). Keep default allow-all outbound rules and default allow-all Network ACLs. Never expose `0.0.0.0/0`. | [ ] Pending AWS |
| **Page 7** | 06 / Compute (Launch EC2) | Create RSA key pair `ewb-lab` and download `.pem` locally (never upload to EC2). Launch 3 instances with Amazon Linux 2023, small x86 type (e.g., `t3.micro`), small root EBS with delete-on-termination enabled: `ewb-bastion` (`ewb-a-public`, `10.10.1.10`, Auto-assign public IP: Enable, `ewb-sg-bastion`), `ewb-app-a` (`ewb-a-private`, `10.10.2.10`, Auto-assign public IP: Disable, `ewb-sg-app-a`), `ewb-app-b` (`ewb-b-private`, `10.20.1.10`, Auto-assign public IP: Disable, `ewb-sg-app-b`). **Checkpoint 02:** Record all 3 instance IDs, private IPs, bastion public IPv4, and confirm App-A & App-B have empty Public IPv4 fields. | [ ] Pending AWS |
| **Page 8** | 07 / Administration (SSH ProxyJump) | Store `ewb-lab.pem` locally (`~/.ssh/ewb-lab.pem` in WSL/macOS/Linux), run `chmod 400 ~/.ssh/ewb-lab.pem`, configure `~/.ssh/config` for `ewb-bastion`, `ewb-app-a`, and `ewb-app-b` with `User ec2-user`, `IdentitiesOnly yes`, `ProxyJump ewb-bastion`. Test `ssh ewb-bastion`, then `ssh ewb-app-a`. **Baseline Capture:** Inside App-A, run `ping -c 4 10.20.1.10` before peering and record 0 replies. | [ ] Pending Test |
| **Page 9** | 08 / Establish Peering | Create peering connection `ewb-a-b-peer` (Requester: `ewb-vpc-a`, Accepter: `ewb-vpc-b`, Same account, Same Region). Explicitly **Accept request** (`Actions > Accept request`). Wait for status `Active`. Record `pcx-...`, requester VPC ID, accepter VPC ID, CIDRs. **Checkpoint 03:** Screenshot showing connection name, `Active` status, and both VPC IDs. | [ ] Pending AWS |
| **Page 10** | 09 / Routing | Update all 3 route tables using actual `pcx-ID`: `ewb-rt-a-private` add `10.20.0.0/16 -> pcx-ID`; `ewb-rt-b-private` add `10.10.0.0/16 -> pcx-ID`; `ewb-rt-a-public` add `10.20.0.0/16 -> pcx-ID` (needed for Bastion ProxyJump to App-B). Keep all `local` routes and `0.0.0.0/0 -> igw-ID` in `ewb-rt-a-public`. **Checkpoint 04:** Save routes and subnet associations for all 3 tables. | [ ] Pending AWS |
| **Page 11** | 10 / Verification | Execute all 5 tests + instance ID commands (`hostname`, `hostname -I`): 01 Baseline (`ping -c 4 10.20.1.10` before peering -> No replies), 02 Forward (`ping -c 4 10.20.1.10` from App-A -> 4 replies, 0% loss), 03 Reverse (`ping -c 4 10.10.2.10` from App-B -> 4 replies, 0% loss), 04 Private SSH (`ssh ewb-app-b` from laptop -> shell on App-B), 05 Isolation (no public IPv4 on App-A or App-B). **Controlled Failure Test:** Temporarily remove ONLY App-B inbound ICMP Echo Request from `10.10.2.10/32` (keep SSH rule) -> ping fails -> restore exact rule -> ping succeeds again. | [ ] Pending Test |
| **Page 12** | 11 / Troubleshooting & Viva | Document troubleshooting order (`1. Instance state -> 2. Destination IP -> 3. Subnet route table -> 4. Security group rule`) and all failure scenarios (Bastion timeout, App-A SSH fail, App-B SSH fail, Ping fail after acceptance, Peering creation fail, `Permission denied (publickey)`, custom ACLs). Answer all 4 viva questions and explain one-to-one, non-transitive peering. | [ ] Pending Docs |
| **Page 13** | 12 / Student Deliverables | Compile submission PDF `YourName_EWB_VPC_Peering.pdf` covering all 7 submission checklist sections and 100-mark evaluation rubric. Every screenshot labeled with screenshot number, host/resource, test name, expected result, and actual result. Exclude all keys, passwords, and tokens. | [ ] Pending Report |
| **Page 14** | 13 / Cleanup | Save all evidence first. Step 1: Terminate 3 EC2 instances, verify EBS volumes/snapshots deleted, release any EIP, delete unused key pair & local key if no longer needed. Step 2: Remove peer routes, delete `ewb-a-b-peer`, wait for ENIs to clear, delete SGs, remove associations/delete subnets & custom route tables, detach & delete `ewb-igw-a`, delete both VPCs. Step 3: Filter by `Project=EWB-VPC-Peering`, check EC2/EBS/IPv4/VPC/Billing, capture cleanup evidence. | [ ] Pending Cleanup |

---

## Part 2: Final Acceptance Checklist (Section 18)

- [ ] Two non-overlapping VPCs created (`ewb-vpc-a`, `ewb-vpc-b`).
- [ ] Correct VPC CIDRs configured (`10.10.0.0/16`, `10.20.0.0/16`).
- [ ] Three required subnets created (`ewb-a-public`, `ewb-a-private`, `ewb-b-private`).
- [ ] Correct explicit subnet associations configured.
- [ ] Internet Gateway (`ewb-igw-a`) attached only to VPC A.
- [ ] All three custom route tables configured (`ewb-rt-a-public`, `ewb-rt-a-private`, `ewb-rt-b-private`).
- [ ] Three EC2 instances launched (`ewb-bastion`, `ewb-app-a`, `ewb-app-b`).
- [ ] Bastion has public IPv4 (`10.10.1.10` + public IP).
- [ ] App-A has no public IPv4 (`10.10.2.10`).
- [ ] App-B has no public IPv4 (`10.20.1.10`).
- [ ] All three security groups configured correctly (`ewb-sg-bastion`, `ewb-sg-app-a`, `ewb-sg-app-b`).
- [ ] VPC Peering connection (`ewb-a-b-peer`) created and `ACTIVE`.
- [ ] Forward route configured (`10.20.0.0/16 -> pcx-ID` in `ewb-rt-a-private`).
- [ ] Return route configured (`10.10.0.0/16 -> pcx-ID` in `ewb-rt-b-private`).
- [ ] Bastion public route configured for VPC B (`10.20.0.0/16 -> pcx-ID` in `ewb-rt-a-public`).
- [ ] SSH `ProxyJump` works (`ssh ewb-bastion`, `ssh ewb-app-a`, `ssh ewb-app-b`).
- [ ] Baseline ping failure captured (App-A -> `10.20.1.10` before peering).
- [ ] Forward ping success captured (App-A -> `10.20.1.10` after peering & routes).
- [ ] Reverse ping success captured (App-B -> `10.10.2.10` after peering & routes).
- [ ] App-B private SSH access proven (`ssh ewb-app-b`).
- [ ] Controlled ICMP failure captured (after removing ICMP rule on `ewb-sg-app-b`).
- [ ] ICMP recovery captured (after restoring ICMP rule on `ewb-sg-app-b`).
- [ ] Troubleshooting documented.
- [ ] Viva questions answered.
- [ ] Architecture diagram completed.
- [ ] Actual resource IDs recorded.
- [ ] Final PDF report generated (`YourName_EWB_VPC_Peering.pdf` / `report/final-report.pdf`).
- [ ] Cleanup performed and verified.
