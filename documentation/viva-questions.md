# Viva Questions & Core Concepts (EWB Workbook Page 12)

Use these concise, accurate answers during project evaluation and viva.

---

## Core Architecture Principle: One-to-One & Non-Transitive Peering

- **One-to-One:** A VPC Peering connection links exactly two VPCs (one Requester and one Accepter). Changing either paired VPC requires creating a new peering connection.
- **Non-Transitive:** VPC Peering does **not** allow transitive routing. If VPC A is peered with VPC B (`A-B`), and VPC A is also peered with VPC C (`A-C`), VPC B **cannot** communicate with VPC C through VPC A—you would need a direct `B-C` peering connection (or an AWS Transit Gateway for hub-and-spoke topologies).
- **Edge-to-Edge Restriction:** Neither peered VPC can route internet traffic through the other VPC's Internet Gateway, NAT Gateway, or VPN/Direct Connect gateway.

---

## Mandatory Viva Questions (PDF Page 12)

### 1. Why is the return route required?
**Answer:**  
Network communication such as `ping` (ICMP Echo Request + Echo Reply) and `ssh` (TCP three-way handshake + encrypted session) is **bidirectional**. Adding `10.20.0.0/16 -> pcx-ID` in `ewb-rt-a-private` only tells VPC A how to deliver packets **to** VPC B. AWS route tables are independent per VPC/subnet—VPC B will not automatically send replies back over the peering connection unless `ewb-rt-b-private` also has the explicit return route `10.10.0.0/16 -> pcx-ID`. Without the return route, Echo Requests arrive at App-B, or fail to return, resulting in `100% packet loss`.

### 2. Why is the App-B SSH source the bastion private IP (`10.10.1.10/32`)?
**Answer:**  
When we run `ssh ewb-app-b` with `ProxyJump ewb-bastion`, our laptop connects over the internet to `ewb-bastion`, and then **`ewb-bastion` opens a new internal TCP/22 connection** across VPC Peering to `ewb-app-b` (`10.20.1.10`). Therefore, from `ewb-app-b`'s perspective, the packet's source IP address is `ewb-bastion`'s private IP (`10.10.1.10`), not our laptop's public IP. Meanwhile, the private key (`ewb-lab.pem`) stays strictly on our local laptop because `ProxyJump` forwards the SSH authentication stream through the bastion tunnel.

### 3. Why does Active peering not guarantee a successful ping?
**Answer:**  
An `Active` VPC Peering connection only establishes the underlying private network link between VPC A and VPC B—it does **not** modify route tables or security groups. For `ping` to succeed, all four layers must align:
1. Both EC2 instances must be `running` and healthy.
2. `ewb-rt-a-private` must have the forward route `10.20.0.0/16 -> pcx-ID`.
3. `ewb-rt-b-private` must have the return route `10.10.0.0/16 -> pcx-ID`.
4. The destination Security Group (`ewb-sg-app-b` or `ewb-sg-app-a`) must explicitly allow inbound **Custom ICMP - IPv4 Echo Request (Type 8, Code 0)** from the peer instance's `/32` private IP (and NACLs must allow the traffic).  
*(This is directly proven by our Controlled Failure Test, where peering stays `Active` and routes remain intact, yet removing the ICMP rule immediately stops ping replies.)*

### 4. Can VPC B use VPC A's Internet Gateway over peering?
**Answer:**  
**No.** AWS VPC Peering does not support edge-to-edge routing through a peered VPC's Internet Gateway (nor through a NAT Gateway or Virtual Private Gateway). Furthermore, `ewb-vpc-b` has no Internet Gateway and `ewb-rt-b-private` has no `0.0.0.0/0` route. Even if someone added a route to VPC A's IGW, AWS blocks internet transit across a VPC Peering connection. That is why `ewb-app-b` remains strictly private and isolated from the internet.

---

## Additional Quick-Check Viva Questions

- **Why did we add `10.20.0.0/16 -> pcx-ID` to `ewb-rt-a-public`?**  
  Because `ewb-bastion` resides in `ewb-a-public`. When `ProxyJump` connects from `ewb-bastion` (`10.10.1.10`) to `ewb-app-b` (`10.20.1.10`), `ewb-rt-a-public` uses longest-prefix match (`/16` beats `0.0.0.0/0`) to send that SSH traffic through `ewb-a-b-peer` instead of out to the Internet Gateway.
- **Why can't two VPCs with CIDR `10.10.0.0/16` be peered even if their subnets don't overlap?**  
  AWS VPC Peering checks **entire VPC CIDR blocks** (including secondary CIDRs) for overlap, not just subnet CIDRs, because VPC-level `local` routes cover the entire VPC `/16` and would create ambiguous routing.
- **Why are private application servers safer without public IPv4 addresses?**  
  Even if a security group were misconfigured, an instance without a public IPv4 address in a private subnet (no IGW route) cannot be reached directly from the public internet—reducing attack surface and avoiding unnecessary public IPv4 charges.
