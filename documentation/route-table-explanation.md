# Route Table Explanation

This project uses **three custom route tables** with explicit subnet associations so every packet follows a predictable, least-privilege path.

---

## 1. Summary of All Three Route Tables

| Route Table | Associated Subnet | Destination | Target | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **`ewb-rt-a-public`** | `ewb-a-public` (`10.10.1.0/24`) | `10.10.0.0/16` | `local` | Bastion <-> App-A inside VPC A |
| | | `0.0.0.0/0` | `ewb-igw-a` (`igw-ID`) | Bastion internet access (for student SSH) |
| | | `10.20.0.0/16` | `ewb-a-b-peer` (`pcx-ID`) | Bastion `ProxyJump` SSH to App-B (`10.20.1.10`) |
| **`ewb-rt-a-private`** | `ewb-a-private` (`10.10.2.0/24`) | `10.10.0.0/16` | `local` | App-A <-> Bastion inside VPC A |
| | | `10.20.0.0/16` | `ewb-a-b-peer` (`pcx-ID`) | Forward path: App-A (`10.10.2.10`) -> App-B (`10.20.1.10`) |
| **`ewb-rt-b-private`** | `ewb-b-private` (`10.20.1.0/24`) | `10.20.0.0/16` | `local` | Internal VPC B routing |
| | | `10.10.0.0/16` | `ewb-a-b-peer` (`pcx-ID`) | Return path: App-B (`10.20.1.10`) -> App-A & Bastion |

---

## 2. Why Both Forward and Return Routes Are Required

Network communication (both **ICMP Echo Request / Echo Reply** and **TCP SSH three-way handshake**) is **bidirectional**:
1. **Forward path (`ewb-rt-a-private`):** When `ewb-app-a` (`10.10.2.10`) sends an ICMP Echo Request to `10.20.1.10`, VPC A checks `ewb-rt-a-private`. Without `10.20.0.0/16 -> pcx-ID`, the packet has no matching route and is dropped immediately inside VPC A.
2. **Return path (`ewb-rt-b-private`):** When `ewb-app-b` (`10.20.1.10`) receives the packet and sends an ICMP Echo Reply back to `10.10.2.10`, VPC B checks `ewb-rt-b-private`. Even though the VPC Peering connection is `Active`, AWS route tables are **not** automatically symmetric—if `10.10.0.0/16 -> pcx-ID` is missing from `ewb-rt-b-private`, the reply packet is dropped inside VPC B and `ping` reports `100% packet loss`.

---

## 3. Why `ewb-rt-a-public` Also Needs `10.20.0.0/16 -> pcx-ID`

- When you run `ssh ewb-app-b` from your laptop, SSH `ProxyJump` makes the bastion host (`10.10.1.10`, sitting in `ewb-a-public`) open a TCP/22 connection to `10.20.1.10`.
- Without `10.20.0.0/16 -> pcx-ID` in `ewb-rt-a-public`, `ewb-rt-a-public` would match `10.20.1.10` against the default route `0.0.0.0/0 -> ewb-igw-a` and try to send private RFC 1918 traffic out to the public Internet Gateway—where it is dropped!
- With `10.20.0.0/16 -> pcx-ID` added, AWS applies **Longest Prefix Match**: `/16` (`10.20.0.0/16`) is more specific than `/0` (`0.0.0.0/0`), so Bastion-to-App-B SSH traffic takes the VPC Peering connection privately.

---

## 4. Why Private Route Tables Have No `0.0.0.0/0` or NAT Gateway

- Both `ewb-app-a` and `ewb-app-b` are intentionally isolated private application servers.
- No package installations are required for this lab, so removing `0.0.0.0/0` and omitting a NAT Gateway proves true private isolation and prevents unnecessary NAT Gateway hourly/data charges.
- Note: VPC B cannot reach the internet through VPC A's Internet Gateway even with peering active, because VPC Peering is **non-transitive** and edge-to-edge routing through another VPC's IGW is not permitted.
