# IAM permission matrix (R3)

**Constraint (pre-approved alternative):** the AWS Academy Learner Lab does not allow creating IAM users, roles or policies.
The EC2 instance therefore uses the pre-provisioned **LabInstanceProfile / `LabRole`**. This matrix is built on the actions
the project actually needs, then compared with what `LabRole` allows/denies using `scripts/iam_denial_test.sh`
(raw output: `evidence/iam_denial_test_<UTC>.txt`).

## Who needs what

| # | Actor | Action | Resource | Why it is needed | Observed with `LabRole` |
|---|---|---|---|---|---|
| 1 | Deployed app (EC2 workload) | `s3:PutObject` | `arn:aws:s3:::<bucket>/campusdesk/*` | store request attachments (S3 mode) | ⟦FILL: ALLOWED/DENIED from iam_denial_test A-2⟧ |
| 2 | Deployed app | `s3:GetObject` | `arn:aws:s3:::<bucket>/campusdesk/*` | sign short-lived download URLs; read objects | ⟦FILL: A-3⟧ |
| 3 | Deployed app | `s3:ListBucket` (prefix `campusdesk/`) | `arn:aws:s3:::<bucket>` | diagnostics / bucket existence | ⟦FILL: A-1, A-4⟧ |
| 4 | Team (operators on the instance/CloudShell) | `s3:GetBucketVersioning`, `s3:GetBucketPublicAccessBlock`, `s3:ListBucketVersions` | bucket | prove versioning + Block Public Access | ⟦FILL: cli_evidence S3-1..S3-4⟧ |
| 5 | Team | `ec2:Describe*` | `*` | CLI evidence, status checks | ⟦FILL: A-5⟧ |
| 6 | Team | `ec2:CreateSnapshot`, `CreateVolume`, `AttachVolume`, `DetachVolume`, `DeleteVolume` | project volumes | EBS backup/restore demonstration | ⟦FILL: ebs_restore_verify result⟧ |
| 7 | Nobody (must be denied) | `iam:CreateUser`, `iam:CreateRole` | `*` | privilege escalation; not needed by the project | ⟦FILL: D-1, D-2 expected AccessDenied⟧ |
| 8 | Nobody (must be denied) | `organizations:DescribeOrganization` | `*` | outside project scope | ⟦FILL: D-3⟧ |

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

`LabRole` is broader than the table above (it is shared lab plumbing). Record its actual policy in `evidence/iam_labrole_policy.txt`
(either `iam_denial_test.sh` P-1/P-2 output or a console screenshot of *IAM > Roles > LabRole*). ⟦FILL: one-paragraph summary of what LabRole allows beyond the project's needs⟧

## Why an instance role instead of access keys

1. Credentials are **temporary and rotated automatically** by the instance profile; a leaked container image or repository contains nothing reusable.
2. **Nothing to commit or distribute**: the app calls `boto3.client("s3")` and the SDK finds credentials via the instance metadata service (IMDSv2).
3. Permissions can be scoped and audited per role rather than per person.
Source: AWS, *IAM roles for Amazon EC2* - https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html

## Demonstrated allowed / denied actions (copy from the evidence file)

| Test | Command | Expected | Actual | Result |
|---|---|---|---|---|
| Allowed | `aws s3 cp - s3://<bucket>/evidence/iam-test.txt` | success | ⟦FILL⟧ | ⟦FILL⟧ |
| Denied | `aws iam create-user --user-name cfd-denied-test` | AccessDenied | ⟦FILL⟧ | ⟦FILL⟧ |
