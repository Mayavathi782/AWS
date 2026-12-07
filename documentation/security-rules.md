# Security Group & Network ACL Rules

This architecture applies **least-privilege `/32` host-scoped rules** so only the exact required lab hosts can communicate over the exact required ports/protocols.

---

## 1. Exact Inbound Security Group Rules

| Security Group | VPC | Type | Protocol / Port | Source | Purpose |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`ewb-sg-bastion`** | `ewb-vpc-a` | SSH | TCP `22` | `<MY_PUBLIC_IP>/32` | Allows SSH **only** from your local machine's current public IPv4. Never `0.0.0.0/0`. |
| **`ewb-sg-app-a`** | `ewb-vpc-a` | SSH | TCP `22` | `10.10.1.10/32` | Allows SSH **only** from `ewb-bastion` private IP (`ProxyJump`). |
| | | Custom ICMP - IPv4 | Echo Request (Type `8`, Code `0`) | `10.20.1.10/32` | Allows reverse `ping` **only** from `ewb-app-b` private IP. |
| **`ewb-sg-app-b`** | `ewb-vpc-b` | SSH | TCP `22` | `10.10.1.10/32` | Allows SSH **only** from `ewb-bastion` private IP (`ProxyJump`). |
| | | Custom ICMP - IPv4 | Echo Request (Type `8`, Code `0`) | `10.10.2.10/32` | Allows forward `ping` **only** from `ewb-app-a` private IP. |

---

## 2. Outbound Rules & Stateful Behavior

- **Outbound rules:** Keep the default **Allow All (`0.0.0.0/0`)** outbound rule on all three security groups for this lab.
- **Why no inbound rule is needed for Echo Reply or SSH return packets:** AWS Security Groups are **stateful**. When an inbound SSH (`TCP 22`) or ICMP Echo Request (`Type 8, Code 0`) packet is permitted, the return traffic (SSH response packets / ICMP Echo Reply) is automatically allowed back out regardless of outbound rules, and replies to allowed outbound pings are automatically allowed back in.

---

## 3. Why `ewb-sg-app-b` Uses `10.10.1.10/32` (Bastion Private IP) for SSH

- When you connect with `ssh ewb-app-b` using `ProxyJump ewb-bastion`, your laptop opens an SSH session to `ewb-bastion`, and `ewb-bastion` initiates the TCP/22 connection across VPC Peering to `10.20.1.10`.
- From `ewb-app-b`'s point of view, the source IP of the incoming TCP/22 packet is `ewb-bastion`'s private IP (`10.10.1.10`), **not** your laptop's public IP!
- Therefore, `ewb-sg-app-b` must allow TCP `22` from `10.10.1.10/32`.

---

## 4. Network ACLs (Stateless)

- This lab uses the **default allow-all Network ACLs** (`Inbound: Allow All`, `Outbound: Allow All`) on VPC A and VPC B.
- Unlike security groups, NACLs are **stateless**: if you ever replace the default NACL with a custom NACL, you would have to explicitly permit both inbound/outbound ICMP (`Type 8` and `Type 0`) and TCP ephemeral return ports (`1024–65535`).

---

## 5. Controlled Failure Test Rule Reference

During the mandatory controlled failure test (PDF Page 11):
1. Remove **only** the `Custom ICMP - IPv4 Echo Request (Type 8, Code 0)` rule from `10.10.2.10/32` in **`ewb-sg-app-b`**.
2. Keep the `SSH TCP 22` rule (`10.10.1.10/32`) in place so you can still administer `ewb-app-b` if needed.
3. Confirm `ping -c 4 10.20.1.10` from `ewb-app-a` fails (`100% packet loss`)—proving the security group rule is actively enforcing isolation.
4. Restore the exact `Custom ICMP - IPv4 Echo Request (Type 8, Code 0)` rule from `10.10.2.10/32` and verify `ping -c 4 10.20.1.10` returns `4 received, 0% packet loss`.
