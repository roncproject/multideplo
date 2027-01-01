# Acceptance environment IAM profile (multideplo#8)

The acceptance Elastic Beanstalk environment used to reuse production's EC2
instance profile, so a bug in the app under test could write to production's
score data. It now takes a dedicated profile from the repo variable
`ACCEPTANCE_IAM_INSTANCE_PROFILE`.

## One-time setup (AWS console or CLI, account owner)

Replace `<BUCKET>` with the Elastic Beanstalk storage bucket
(`elasticbeanstalk-eu-west-3-<account id>`, the value `create-storage-location`
returns) and run in `eu-west-3`.

```sh
aws iam create-role --role-name ruhrohgue-acceptance-ec2 \
  --assume-role-policy-document file://docs/acceptance-ec2-trust.json
aws iam attach-role-policy --role-name ruhrohgue-acceptance-ec2 \
  --policy-arn arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier
aws iam put-role-policy --role-name ruhrohgue-acceptance-ec2 \
  --policy-name acceptance-scores --policy-document file://docs/acceptance-scores-policy.json
aws iam create-instance-profile --instance-profile-name ruhrohgue-acceptance-ec2
aws iam add-role-to-instance-profile \
  --instance-profile-name ruhrohgue-acceptance-ec2 --role-name ruhrohgue-acceptance-ec2
gh variable set ACCEPTANCE_IAM_INSTANCE_PROFILE --body ruhrohgue-acceptance-ec2
```

Edit `<BUCKET>` in `acceptance-scores-policy.json` first.

## Checks

- Compare what production's role is allowed to do with the app's real needs
  (`aws iam list-attached-role-policies` / `list-role-policies` on prod's role)
  and mirror only what acceptance needs. The `AWSElasticBeanstalkWebTier`
  managed policy covers the instance basics, but verify it does not grant
  write access to the whole bucket in your account.
- The `AWS_DEPLOY_ROLE_ARN` role needs `iam:PassRole` on the new role/profile.
- After setting the variable, the next run should no longer print the
  "using PRODUCTION's instance profile" warning, and the acceptance suite
  must still pass.
- Optionally also add an explicit Deny for the production score key in the
  new role's policy.
