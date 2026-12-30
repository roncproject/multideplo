# Replace the PAT with a read-only deploy key (multideplo#16)

`deploy.yml` checks out `roncproject/ruhrohgue` with `DEPENDENCY_GITHUB_TOKEN`,
a long-lived personal access token. The workflow now also accepts a deploy key
and prefers it when the `RUHROHGUE_DEPLOY_KEY` secret is set.

## One-time setup

```sh
ssh-keygen -t ed25519 -N "" -C "multideplo-ci" -f multideplo_ci_key
gh repo deploy-key add multideplo_ci_key.pub --repo roncproject/ruhrohgue --title multideplo-ci
gh secret set RUHROHGUE_DEPLOY_KEY --repo roncproject/multideplo < multideplo_ci_key
rm multideplo_ci_key multideplo_ci_key.pub
```

The deploy key is read-only by default and only works for that one repo.

## Then

1. Merge, and confirm a run checks out ruhrohgue successfully (both the
   `build` and `acceptance` jobs).
2. Delete the `DEPENDENCY_GITHUB_TOKEN` secret, revoke the PAT, and remove the
   `token:` lines from the two checkout steps.
