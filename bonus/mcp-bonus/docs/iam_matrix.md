# IAM permission matrix (R3)

**Constraint (pre-approved alternative):** the AWS Academy Learner Lab does not allow creating IAM users, roles or policies.
The EC2 instance therefore uses the pre-provisioned **LabInstanceProfile / `LabRole`**. This matrix is built on the actions
the project actually needs, then compared with what `LabRole` allows/denies using `scripts/iam_denial_test.sh`
(raw output: `evidence/iam_denial_test_<UTC>.txt`).

## Who needs what

| # | Actor | Action | Resource | Why it is needed | Observed with `LabRole` |
|---|---|---|---|---|---|
| 1 | Deployed app (EC2 workload) | `s3:PutObject` | `arn:aws:s3:::<bucket>/campusdesk/*` | store request attachments (S3 mode) | **ALLOWED** - A-2 `aws s3 cp` exit 0 (`evidence/iam_denial_test_20261219T171130Z.txt`) |
| 2 | Deployed app | `s3:GetObject` | `arn:aws:s3:::<bucket>/campusdesk/*` | sign short-lived download URLs; read objects | **ALLOWED** - A-3 returned the stored text, exit 0 |
| 3 | Deployed app | `s3:ListBucket` (prefix `campusdesk/`) | `arn:aws:s3:::<bucket>` | diagnostics / bucket existence | **ALLOWED** - A-1 `head-bucket` and A-4 `list-object-versions`, exit 0 |
| 4 | Team (operators on the instance/CloudShell) | `s3:GetBucketVersioning`, `s3:GetBucketPublicAccessBlock`, `s3:ListBucketVersions` | bucket | prove versioning + Block Public Access | **ALLOWED** - versioning, Block Public Access, encryption and object versions all returned, exit 0 (`evidence/cli_evidence_20261219T171112Z.txt`) |
| 5 | Team | `ec2:Describe*` | `*` | CLI evidence, status checks | **ALLOWED** - A-5 `describe-instances`, exit 0; EC2-1/EBS-1/NET-1..7 also exit 0 |
| 6 | Team | `ec2:CreateSnapshot`, `CreateVolume`, `AttachVolume`, `DetachVolume`, `DeleteVolume` | project volumes | EBS backup/restore demonstration | **ALLOWED** - snapshot, volume creation, attach and delete all succeeded (`evidence/ebs_restore_verify_20261219T171214Z.txt`) |
| 7 | Nobody (must be denied) | `iam:CreateUser`, `iam:CreateRole` | `*` | privilege escalation; not needed by the project | **DENIED** - D-1 and D-2 `AccessDenied`, exit 254 (as expected) |
| 8 | Nobody (must be denied) | `organizations:DescribeOrganization` | `*` | outside project scope | **DENIED** - D-3 `AccessDeniedException`, exit 254 (as expected) |

## Least-privilege policy we would attach if IAM creation were permitted (documentation only - not applied in the lab)

```json
{
  "Version": "2012-10-17",
  "Statement": [
    { "Sid": "AppObjects", "Effect": "Allow",
      "Action": ["s3:PutObject", "s3:GetObject"],
      "Resource": "arn:aws:s3:::<bucket>/campusdesk/*" },
    { "Sid": "AppList", "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::<bucket>",
      "Condition": { "StringLike": { "s3:prefix": "campusdesk/*" } } }
  ]
}
```

## LabRole analysis

`LabRole` is broader than the table above (it is shared lab plumbing). Its attached policies were read with `iam_denial_test.sh` (P-1/P-2, `evidence/iam_denial_test_20261219T171130Z.txt`): three lab-provided policies (`VocLabPolicy1`-`3`; their JSON was not read), `AmazonSSMManagedInstanceCore`, `AmazonEKSClusterPolicy`, `AmazonEC2ContainerRegistryReadOnly` and `AmazonEKSWorkerNodePolicy`; no inline policies. The project needs only a few S3 actions on its own bucket and read-only EC2 calls, so the EKS, ECR and SSM permissions are **unused privileges** that we cannot remove in the lab. Observed limits: creating IAM users/roles and reading AWS Organizations are denied (D-1..D-3), so the role cannot be used to escalate privileges. Because the lab role is broader than needed, the least-privilege policy above is what we would attach outside the lab.

## Why an instance role instead of access keys

1. Credentials are **temporary and rotated automatically** by the instance profile; a leaked container image or repository contains nothing reusable.
2. **Nothing to commit or distribute**: the app calls `boto3.client("s3")` and the SDK finds credentials via the instance metadata service (IMDSv2).
3. Permissions can be scoped and audited per role rather than per person.
Source: AWS, *IAM roles for Amazon EC2* - https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html

## Demonstrated allowed / denied actions (copy from the evidence file)

| Test | Command | Expected | Actual | Result |
|---|---|---|---|---|
| Allowed | `aws s3 cp - s3://<bucket>/evidence/iam-test.txt` | success | exit 0; read back `iam-allowed-test-1797700291`; version `3dHwFAFe...` | **PASS** |
| Denied | `aws iam create-user --user-name cfd-denied-test` | AccessDenied | `AccessDenied ... no identity-based policy allows the iam:CreateUser action`, exit 254 | **PASS** |
