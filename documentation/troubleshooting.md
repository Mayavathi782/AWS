# Troubleshooting Guide

Follow the exact **4-step diagnostic order** from the EWB Workbook (PDF Page 12) whenever connectivity fails:

1. **Instance state** — Confirm the EC2 instance is `running` and passed `2/2` status checks.
2. **Destination IP** — Confirm you are targeting the exact private IPv4 (`10.10.1.10`, `10.10.2.10`, `10.20.1.10`) or current Bastion public IPv4.
3. **Subnet route table** — Confirm the subnet is explicitly associated with the right route table and contains the required `igw-ID` or `pcx-ID` route.
4. **Security group rule** — Confirm the exact protocol/port/ICMP type and `/32` source IP (and confirm default allow-all NACLs).

---

## Common Failure Scenarios & Fixes

| Symptom / Error | Likely Cause | What to Inspect & How to Fix |
| :--- | :--- | :--- |
| **1. Bastion SSH times out** | Unreachable over public internet | Check: (a) `ewb-bastion` is `running` and check its current Public IPv4 in `~/.ssh/config`; (b) your laptop's current public IPv4 may have changed—update `ewb-sg-bastion` to `<CURRENT_MY_IP>/32`; (c) `ewb-a-public` is explicitly associated with `ewb-rt-a-public`; (d) `ewb-rt-a-public` has `0.0.0.0/0 -> ewb-igw-a` and `ewb-igw-a` is `Attached` to `ewb-vpc-a`. |
| **2. App-A SSH fails** | Blocked or wrong local route/SG | Check: (a) `ewb-app-a` is `running`; (b) `~/.ssh/config` `HostName` matches `10.10.2.10` and `ProxyJump ewb-bastion`; (c) `ewb-sg-app-a` allows TCP `22` from `10.10.1.10/32`; (d) `ewb-rt-a-public` and `ewb-rt-a-private` retain `10.10.0.0/16 -> local`; (e) key pair is `ewb-lab` and user is `ec2-user`. |
| **3. App-B SSH fails** | Missing peering route on Bastion or VPC B | Check: (a) `ewb-a-b-peer` is `Active`; (b) `ewb-rt-a-public` has `10.20.0.0/16 -> pcx-ID` (critical for `ProxyJump`!); (c) `ewb-rt-b-private` has return route `10.10.0.0/16 -> pcx-ID`; (d) `ewb-sg-app-b` allows TCP `22` from `10.10.1.10/32` (bastion private IP, not your laptop IP!). |
| **4. Ping fails after peering acceptance** | Missing route or ICMP rule | Peering `Active` only creates the link. Check: (a) `ewb-rt-a-private` has `10.20.0.0/16 -> pcx-ID`; (b) `ewb-rt-b-private` has `10.10.0.0/16 -> pcx-ID`; (c) both point to the **actual active `pcx-ID`**; (d) destination SG allows `Custom ICMP - IPv4 Echo Request (Type 8, Code 0)` from the peer instance's `/32` private IP; (e) verify actual IPs with `hostname -I`. |
| **5. Peering connection creation fails** | Overlapping CIDR blocks | Inspect primary and any secondary IPv4 CIDRs on both `ewb-vpc-a` (`10.10.0.0/16`) and `ewb-vpc-b` (`10.20.0.0/16`). Even if subnets do not overlap, overlapping VPC CIDRs prevent peering creation. |
| **6. `Permission denied (publickey)`** | SSH authentication mismatch | Note: If you reached `Permission denied (publickey)`, **your VPC routing and Security Group port 22 are already working!** Check: (a) local key path `~/.ssh/ewb-lab.pem`; (b) permissions `chmod 400 ~/.ssh/ewb-lab.pem` (in WSL native filesystem, not `/mnt/c/...`); (c) `User ec2-user` (Amazon Linux 2023); (d) instance was launched with key pair `ewb-lab`. |
| **7. Incorrect route table associations** | Subnet still uses VPC Main Route Table | Open **VPC -> Route tables -> Subnet associations** and ensure `ewb-a-public`, `ewb-a-private`, and `ewb-b-private` are **explicitly** associated with `ewb-rt-a-public`, `ewb-rt-a-private`, and `ewb-rt-b-private`. |
| **8. Incorrect security group sources** | Wrong `/32` or put IP in Port field | Verify port is `22` (or ICMP `Type 8 / Code 0`) and the IP/CIDR (`10.10.1.10/32`, `10.10.2.10/32`, `10.20.1.10/32`, `<MY_IP>/32`) is in the **Source** column—never in Port. |
| **9. Incorrect private IP addresses** | AWS auto-assigned a different private IP | Run `hostname -I` on each instance. If an instance received a different IP (e.g., `10.10.2.57`), either relaunch with the planned IP or update `~/.ssh/config` and every `/32` SG rule to match the actual IP. |
| **10. Missing return route** | One-way route configured | Forward ping reaches App-B, but App-B cannot reply to App-A. Ensure `ewb-rt-b-private` includes `10.10.0.0/16 -> pcx-ID`. |
| **11. Incorrect peering connection target** | Route points to deleted/old `pcx-ID` or shows `Blackhole` | Open the route table and check the `Status` column. If a route says `Blackhole`, replace the target with the current `Active` `pcx-ID`. |
| **12. Network ACL problems** | Custom NACL blocks return traffic | NACLs are **stateless**. If someone modified a NACL, restore default Allow All (`Rule 100: All Traffic / Allow / 0.0.0.0/0`) inbound & outbound, or explicitly allow ICMP Echo Request (`Type 8`), ICMP Echo Reply (`Type 0`), TCP `22`, and ephemeral return ports `1024–65535`. |
