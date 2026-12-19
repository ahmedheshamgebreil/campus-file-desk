# Security path evidence

| Path | Expected | Actual command/output | Status |
|---|---|---|---|
| HTTP 8000 from approved client | Allowed | `http://127.0.0.1:8000/health` returned HTTP 200 with `{"status":"ok","service":"campusdesk"}`; the public EC2 root at `http://54.87.134.137:8000/` returned HTTP 200. | Measured allowed |
| PostgreSQL 5432 from external client | Blocked | AWS Console showed one inbound permission entry for the security group and the group description says no PostgreSQL ingress. Sandbox `connect_ex=0` was invalidated by the identical result on control port 65000 and read timeouts. | Configuration supports blocked; independent external probe required |
| SSH 22 from unauthorized source | Blocked | AWS Console showed one inbound permission entry; sandbox `connect_ex=0` was invalidated by the identical result on control port 65000 and read timeout/no SSH banner. | Configuration supports restricted access; independent external probe required |

The sandbox network path appears to intercept TCP connections. See `security_probe_actual.txt`; do not convert the raw `connect_ex=0` results into an OPEN-port claim.
