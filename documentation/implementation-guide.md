# Beginner-Friendly Implementation Guide (AWS Console + AWS CLI)

**Student:** Mayavathi E  
**Batch:** 2024-2028 batch  
**Region:** `ap-south-1` (Mumbai)  
**Tags on Every Resource:** `Project = EWB-VPC-Peering`, `Student = Mayavathi E`

> **Before You Start (Cost & Security Check):**
> - Check your **AWS Billing / Free Tier / Credits** page first. Running 3 `t3.micro` instances, 3 small root EBS volumes, and 1 public IPv4 (`ewb-bastion`) can incur charges depending on Free Tier eligibility and current AWS pricing.
> - **Do NOT create a NAT Gateway.**
> - **Do NOT expose SSH (`22`) or ICMP to `0.0.0.0/0`.**
> - **Do NOT upload `ewb-lab.pem` to any EC2 instance.**

---

## Step 1: Create VPC A (`ewb-vpc-a`)

- **What we are creating:** An isolated virtual network (`ewb-vpc-a`) with IPv4 CIDR `10.10.0.0/16`.
- **Why it is required:** VPC A holds both your public bastion subnet and your first private application server (`ewb-app-a`).
- **AWS Console Navigation:**
  1. Sign in to the AWS Console and confirm the top-right Region selector says **Asia Pacific (Mumbai) `ap-south-1`**.
  2. Open **VPC** -> **Your VPCs** -> **Create VPC**.
  3. Choose **VPC only** (do not use *VPC and more*, so you control every subnet and route).
  4. **Name tag:** `ewb-vpc-a`
  5. **IPv4 CIDR block:** `10.10.0.0/16`
  6. **IPv6 CIDR block:** `No IPv6 CIDR block`
  7. **Tenancy:** `Default`
  8. Add tags: `Project = EWB-VPC-Peering`, `Student = Mayavathi E`.
  9. Click **Create VPC**.
- **AWS CLI Equivalent:** `bash aws-cli/01-create-vpc.sh` (creates both VPC A and VPC B).
- **Values to replace:** None (`10.10.0.0/16` is fixed by the workbook).
- **Expected output:** A new VPC ID (`vpc-xxxxxxxxxxxxxxxxx`) with State `Available` and IPv4 CIDR `10.10.0.0/16`.
- **Verify:** In **Your VPCs**, confirm `ewb-vpc-a` shows `10.10.0.0/16` and `Available`.

---

## Step 2: Create Subnets in VPC A (`ewb-a-public`, `ewb-a-private`)

- **What we are creating:** Two `/24` subnets inside `ewb-vpc-a`, placed in the same Availability Zone (for example, `ap-south-1a`).
- **Why it is required:** `ewb-a-public` (`10.10.1.0/24`) hosts the bastion; `ewb-a-private` (`10.10.2.0/24`) isolates `ewb-app-a` from the internet.
- **AWS Console Navigation:**
  1. Go to **VPC** -> **Subnets** -> **Create subnet**.
  2. **VPC ID:** Select `ewb-vpc-a`.
  3. **Subnet 1:** Name `ewb-a-public`, AZ `ap-south-1a`, IPv4 CIDR `10.10.1.0/24`, tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E`.
  4. Click **Add new subnet**.
  5. **Subnet 2:** Name `ewb-a-private`, AZ `ap-south-1a`, IPv4 CIDR `10.10.2.0/24`, tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E`.
  6. Click **Create subnet**.
- **AWS CLI Equivalent:** `bash aws-cli/02-create-subnets.sh`.
- **Expected output:** Both subnets appear with `Auto-assign public IPv4` = `No` (we enable public IPv4 only on the bastion EC2 instance during launch).
- **Screenshot to capture:** Save subnet list screenshot to `evidence/subnets/` after VPC B's subnet is also created.

---

## Step 3: Create & Attach Internet Gateway (`ewb-igw-a`)

- **What we are creating:** One Internet Gateway (`ewb-igw-a`) attached **only** to `ewb-vpc-a`.
- **Why it is required:** Allows your local laptop to SSH into `ewb-bastion` over the internet. VPC B must **never** have an IGW.
- **AWS Console Navigation:**
  1. Go to **VPC** -> **Internet gateways** -> **Create internet gateway**.
  2. **Name tag:** `ewb-igw-a` + tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E`. Click **Create internet gateway**.
  3. Select `ewb-igw-a` -> **Actions** -> **Attach to VPC** -> select `ewb-vpc-a` -> **Attach internet gateway**.
- **AWS CLI Equivalent:** `bash aws-cli/03-create-internet-gateway.sh`.
- **Expected output:** State changes from `Detached` to `Attached` for `ewb-vpc-a`.

---

## Step 4: Create VPC A Route Tables (`ewb-rt-a-public`, `ewb-rt-a-private`) — Checkpoint 01

- **What we are creating:** Two custom route tables in VPC A with explicit subnet associations.
- **Why it is required:** In AWS, a subnet becomes "public" only when its associated route table sends `0.0.0.0/0` to an Internet Gateway. Private subnets must NOT have a `0.0.0.0/0` route.
- **AWS Console Navigation:**
  1. Go to **VPC** -> **Route tables** -> **Create route table**.
  2. **Public Route Table:** Name `ewb-rt-a-public`, VPC `ewb-vpc-a`, tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E` -> **Create route table**.
     - Open **Subnet associations** -> **Edit subnet associations** -> check `ewb-a-public` -> **Save associations**.
     - Open **Routes** -> **Edit routes** -> **Add route**: Destination `0.0.0.0/0`, Target **Internet Gateway** -> select `ewb-igw-a` -> **Save changes** (keep the existing `10.10.0.0/16 -> local` route).
  3. **Private Route Table:** Create `ewb-rt-a-private` in `ewb-vpc-a` with the required tags.
     - Open **Subnet associations** -> **Edit subnet associations** -> check `ewb-a-private` -> **Save associations**.
     - Confirm **Routes** contains **only** `10.10.0.0/16 -> local`.
- **AWS CLI Equivalent:** `bash aws-cli/04-create-route-tables.sh`.
- **Checkpoint 01 Screenshot:** Capture `ewb-rt-a-public` (subnet association + `0.0.0.0/0 -> igw`) and `ewb-rt-a-private` (subnet association + `local` only) -> save to `evidence/route-tables/`.

---

## Step 5: Create VPC B (`ewb-vpc-b`, `ewb-b-private`, `ewb-rt-b-private`)

- **What we are creating:** A second, completely non-overlapping VPC (`10.20.0.0/16`) with one private subnet (`10.20.1.0/24`) and one private route table.
- **Why it is required:** Simulates a second isolated workload that needs private communication with VPC A without any public internet exposure.
- **AWS Console Navigation:**
  1. **Your VPCs** -> **Create VPC** -> **VPC only**: Name `ewb-vpc-b`, CIDR `10.20.0.0/16`, No IPv6, Default tenancy, tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E`.
  2. **Subnets** -> **Create subnet**: VPC `ewb-vpc-b`, Name `ewb-b-private`, AZ `ap-south-1a`, CIDR `10.20.1.0/24`, required tags. Verify `Auto-assign public IPv4` is **No**.
  3. **Route tables** -> **Create route table**: Name `ewb-rt-b-private`, VPC `ewb-vpc-b`, required tags. Associate `ewb-b-private`. Keep only `10.20.0.0/16 -> local`.
- **Screenshot to capture:** Save VPC list (`ewb-vpc-a` + `ewb-vpc-b`) in `evidence/vpc/` and all 3 subnets in `evidence/subnets/`.

---

## Step 6: Create Security Groups (`ewb-sg-bastion`, `ewb-sg-app-a`, `ewb-sg-app-b`)

- **What we are creating:** Stateful virtual firewalls scoped strictly to `/32` single-host IPs.
- **Why it is required:** Prevents unauthorized SSH or ICMP access. Never use `0.0.0.0/0` in inbound rules.
- **First, find your current public IPv4:** Open `https://checkip.amazonaws.com` in your browser (or run `curl -s https://checkip.amazonaws.com` in WSL). Append `/32` (for example, `203.0.113.25/32`).
- **AWS Console Navigation (**VPC** -> **Security groups** -> **Create security group**):**
  1. **`ewb-sg-bastion`** (VPC: `ewb-vpc-a`):
     - Inbound: Type **SSH** (TCP `22`), Source **My IP** (or Custom `<YOUR_PUBLIC_IP>/32`).
  2. **`ewb-sg-app-a`** (VPC: `ewb-vpc-a`):
     - Inbound Rule 1: Type **SSH** (TCP `22`), Source Custom `10.10.1.10/32`.
     - Inbound Rule 2: Type **Custom ICMP - IPv4**, Protocol **Echo Request** (Type `8`, Code `0`), Source Custom `10.20.1.10/32`.
  3. **`ewb-sg-app-b`** (VPC: `ewb-vpc-b`):
     - Inbound Rule 1: Type **SSH** (TCP `22`), Source Custom `10.10.1.10/32`.
     - Inbound Rule 2: Type **Custom ICMP - IPv4**, Protocol **Echo Request** (Type `8`, Code `0`), Source Custom `10.10.2.10/32`.
  - Keep default **Allow all outbound** rules and default **Allow all Network ACLs**.
- **AWS CLI Equivalent:** `export MY_PUBLIC_IP="<your_ip>" && bash aws-cli/05-create-security-groups.sh`.
- **Screenshot to capture:** Save inbound rules of all three SGs in `evidence/security-groups/`.

---

## Step 7: Create Key Pair (`ewb-lab`) & Launch Three EC2 Instances — Checkpoint 02

- **What we are creating:** One RSA `.pem` key pair (`ewb-lab`) and three Amazon Linux 2023 `t3.micro` instances (`ewb-bastion`, `ewb-app-a`, `ewb-app-b`).
- **AWS Console Navigation:**
  1. Go to **EC2** -> **Key pairs** -> **Create key pair**: Name `ewb-lab`, Type `RSA`, Format `.pem`, tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E`. Save `ewb-lab.pem` safely on your local laptop.
  2. Go to **EC2** -> **Instances** -> **Launch instances** and launch each instance carefully:
     - **AMI:** Amazon Linux 2023 AMI (64-bit x86)
     - **Instance type:** `t3.micro`
     - **Key pair:** `ewb-lab`
     - **Storage:** Default 8 GiB `gp3`, confirm **Delete on termination = Yes**
     - **Network settings -> Edit:**
       - For **`ewb-bastion`**: VPC `ewb-vpc-a`, Subnet `ewb-a-public`, Auto-assign public IP **Enable**, Security group `ewb-sg-bastion`, Advanced network configuration -> Primary IP `10.10.1.10`.
       - For **`ewb-app-a`**: VPC `ewb-vpc-a`, Subnet `ewb-a-private`, Auto-assign public IP **Disable**, Security group `ewb-sg-app-a`, Advanced network configuration -> Primary IP `10.10.2.10`.
       - For **`ewb-app-b`**: VPC `ewb-vpc-b`, Subnet `ewb-b-private`, Auto-assign public IP **Disable**, Security group `ewb-sg-app-b`, Advanced network configuration -> Primary IP `10.20.1.10`.
     - Add tags `Name`, `Project = EWB-VPC-Peering`, `Student = Mayavathi E` on instances and volumes.
- **AWS CLI Equivalent:** `bash aws-cli/06-launch-ec2.sh`.
- **Checkpoint 02 Screenshot:** Wait until all 3 instances show **Running** and **2/2 checks passed**. Capture the EC2 Instances summary and details showing `ewb-bastion` has a Public IPv4 while `ewb-app-a` and `ewb-app-b` have **empty (`-`)** Public IPv4 fields. Save to `evidence/ec2/`.

---

## Step 8: Configure Local SSH ProxyJump & Capture Baseline Failure

### Option A: Windows Users Using WSL (Ubuntu)
1. Open **Ubuntu (WSL)**.
2. Copy the downloaded PEM key from Windows Downloads into `~/.ssh/`:
   ```bash
   mkdir -p ~/.ssh
   cp "/mnt/c/Users/HP/Downloads/ewb-lab.pem" ~/.ssh/ewb-lab.pem
   chmod 400 ~/.ssh/ewb-lab.pem
   ```
   *(Why WSL? Windows NTFS permissions do not obey `chmod 400` directly in `/mnt/c/...`, so copying into `~/.ssh/` inside WSL ensures OpenSSH accepts the `400` file mode.)*
3. Create `~/.ssh/config` using `ssh/ssh-config-example`, replacing `BASTION_PUBLIC_IP` with your actual `ewb-bastion` public IPv4, and set `chmod 600 ~/.ssh/config`.

### Option B: Linux / macOS Users
1. Move the downloaded key:
   ```bash
   mkdir -p ~/.ssh
   mv ~/Downloads/ewb-lab.pem ~/.ssh/ewb-lab.pem
   chmod 400 ~/.ssh/ewb-lab.pem
   ```
2. Create `~/.ssh/config` from `ssh/ssh-config-example` with your actual `BASTION_PUBLIC_IP` and run `chmod 600 ~/.ssh/config`.

### How ProxyJump Works
When you run `ssh ewb-app-a`, your local OpenSSH client first opens an encrypted tunnel to `ewb-bastion` (authenticating with `~/.ssh/ewb-lab.pem` locally) and forwards the second SSH authentication directly from your laptop through that tunnel to `10.10.2.10`. **The private key never leaves your laptop.**

### Baseline Test (Before VPC Peering!)
1. From your local terminal:
   ```bash
   ssh ewb-bastion
   exit
   ssh ewb-app-a
   ```
2. Inside `ewb-app-a`, run:
   ```bash
   hostname
   hostname -I
   ping -c 4 10.20.1.10
   ```
3. **Expected result:** `0 received, 100% packet loss` (no replies), because peering and peer routes do not exist yet.
4. **Screenshot to capture:** Save terminal output in `evidence/connectivity-tests/`.

---

## Step 9: Create & Accept VPC Peering (`ewb-a-b-peer`) — Checkpoint 03

- **AWS Console Navigation:**
  1. **VPC** -> **Peering connections** -> **Create peering connection**.
  2. **Name:** `ewb-a-b-peer`
  3. **VPC ID (Requester):** `ewb-vpc-a` (`10.10.0.0/16`)
  4. **Account:** `My account` | **Region:** `This Region (ap-south-1)`
  5. **VPC ID (Accepter):** `ewb-vpc-b` (`10.20.0.0/16`)
  6. Add tags `Project = EWB-VPC-Peering`, `Student = Mayavathi E` -> **Create peering connection**.
  7. Select `ewb-a-b-peer` -> **Actions** -> **Accept request** -> **Accept request**. *(Mandatory even within the same AWS account!)*
- **AWS CLI Equivalent:** `bash aws-cli/07-create-vpc-peering.sh`.
- **Checkpoint 03 Screenshot:** Capture `ewb-a-b-peer` showing Status **`Active`**, Peering ID (`pcx-...`), Requester VPC ID, and Accepter VPC ID -> save to `evidence/peering/`.

---

## Step 10: Update All Three Route Tables — Checkpoint 04

In **VPC** -> **Route tables**, edit each table (**Routes** -> **Edit routes** -> **Add route**) using your actual `pcx-xxxxxxxxxxxxxxxxx`:

1. **`ewb-rt-a-private`:** Add Destination `10.20.0.0/16` -> Target **Peering Connection** (`ewb-a-b-peer`).
2. **`ewb-rt-b-private`:** Add Destination `10.10.0.0/16` -> Target **Peering Connection** (`ewb-a-b-peer`).
3. **`ewb-rt-a-public`:** Add Destination `10.20.0.0/16` -> Target **Peering Connection** (`ewb-a-b-peer`). *(Keep `0.0.0.0/0 -> ewb-igw-a` and `10.10.0.0/16 -> local`.)*

- **AWS CLI Equivalent:** `bash aws-cli/08-configure-peering-routes.sh`.
- **Checkpoint 04 Screenshot:** Capture all 3 route tables showing both their **Routes** and **Subnet associations** -> save to `evidence/route-tables/`.

---

## Step 11: Connectivity Validation & Controlled Failure Test

1. **Test 02 (Forward Ping):** From local laptop -> `ssh ewb-app-a` -> run `hostname`, `hostname -I`, `ping -c 4 10.20.1.10`. Expected: `4 received, 0% packet loss`.
2. **Test 04 (Private SSH to App-B):** From local laptop -> `ssh ewb-app-b`. Expected: Shell opens on `10.20.1.10` via bastion.
3. **Test 03 (Reverse Ping):** Inside `ewb-app-b` -> run `hostname`, `hostname -I`, `ping -c 4 10.10.2.10`. Expected: `4 received, 0% packet loss`.
4. **Test 05 (Public IP Isolation):** Confirm EC2 console shows empty Public IPv4 for `ewb-app-a` and `ewb-app-b`, and a Public IPv4 only for `ewb-bastion`.
5. **Mandatory Controlled Failure Test:**
   - Open `ewb-sg-app-b` -> **Edit inbound rules**.
   - **Delete ONLY** the `Custom ICMP - IPv4 (Echo Request)` rule from `10.10.2.10/32`. **Keep the SSH TCP 22 rule intact.** Save rules.
   - Capture screenshot of `ewb-sg-app-b` with ICMP removed.
   - Inside `ewb-app-a`, run `ping -c 4 10.20.1.10` -> expected: `0 received, 100% packet loss`. Capture terminal screenshot.
   - Restore the exact `Custom ICMP - IPv4 (Echo Request, Type 8, Code 0)` rule from `10.10.2.10/32` on `ewb-sg-app-b`. Capture screenshot.
   - Re-run `ping -c 4 10.20.1.10` inside `ewb-app-a` -> expected: `4 received, 0% packet loss`. Capture terminal screenshot.

---

## Step 12: Safe Cleanup (ONLY After All Evidence Is Saved)

Follow **PDF Page 14** in exact order (or run `bash aws-cli/10-cleanup.sh --confirm-delete` after saving everything):
1. Terminate `ewb-bastion`, `ewb-app-a`, `ewb-app-b`; confirm EBS volumes delete; delete any leftover lab volumes/snapshots; release any lab Elastic IPs; delete `ewb-lab` key pair.
2. Remove peering routes, delete `ewb-a-b-peer`, wait for ENIs to clear, delete all 3 lab SGs, disassociate/delete subnets and custom route tables, detach and delete `ewb-igw-a`, delete `ewb-vpc-a` and `ewb-vpc-b`.
3. Filter by `Project = EWB-VPC-Peering` in EC2, EBS, EIP, VPC, and check **AWS Billing** to verify zero remaining chargeable lab resources. Save cleanup screenshots in `evidence/cleanup/`.
