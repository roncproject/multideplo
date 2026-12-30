# Deploy pipeline: fixing the ruhrohgue checkout (deploy key walkthrough)

## Why this is needed

`deploy.yml` checks out the game source from `roncproject/ruhrohgue` using the
`DEPENDENCY_GITHUB_TOKEN` secret (a personal access token, last set
2026-09-20). Runs on 2026-12-30 failed at that step with `Bad credentials`, so
the token is expired or revoked. Until it is replaced, every run stops in the
`build` job and nothing reaches acceptance or production.

The workflow can also use a read-only **deploy key** (PR #25 /
issue #16). A deploy key is an SSH key that works for one repository only, is
read-only, and does not expire with a person's account. That is what this
guide sets up.

> **Shortcut worth knowing:** at the time of writing `ruhrohgue` is a *public*
> repository, and public repos can be checked out without any credentials.
> If it stays public, the simplest fix is to delete the two `token:` lines in
> `deploy.yml` and skip this guide. Use the deploy key if `ruhrohgue` is, or
> will become, private.

## Before you start

- PR #25 ("Deploy key support for the ruhrohgue checkout") must be merged, or the
  workflow will ignore the key.
- You need admin on both `roncproject/ruhrohgue` (to add the key) and
  `roncproject/multideplo` (to set the secret).
- The GitHub CLI is logged in: `gh auth status` (needs the `repo` scope).
- `ssh-keygen` is available (it ships with Git for Windows; use Git Bash).

## Step 1: generate the key pair

Do this in a scratch folder **outside** the repo so the private key can never
be committed.

```sh
mkdir ~/deploykey && cd ~/deploykey
ssh-keygen -t ed25519 -N "" -C "multideplo-ci" -f multideplo_ci_key
```

This creates `multideplo_ci_key` (private) and `multideplo_ci_key.pub`
(public). No passphrase, because CI cannot type one.

PowerShell users: write the empty passphrase as `-N '""'`.

## Step 2: register the public key on ruhrohgue

```sh
gh repo deploy-key add multideplo_ci_key.pub --repo roncproject/ruhrohgue --title multideplo-ci
```

Do **not** pass `--allow-write`. Read-only is what we want.

Check it: `gh repo deploy-key list --repo roncproject/ruhrohgue`.

## Step 3: store the private key as a secret on multideplo

```sh
gh secret set RUHROHGUE_DEPLOY_KEY --repo roncproject/multideplo < multideplo_ci_key
```

PowerShell equivalent:

```powershell
Get-Content -Raw multideplo_ci_key | gh secret set RUHROHGUE_DEPLOY_KEY --repo roncproject/multideplo
```

Check it: `gh secret list --repo roncproject/multideplo` should show
`RUHROHGUE_DEPLOY_KEY`.

## Step 4: delete the local key files

```sh
cd ~ && rm -r ~/deploykey
```

GitHub holds the only copies that matter now. Never paste the private key into
chat, an issue, or a commit.

## Step 5: run the pipeline and confirm the checkout works

`deploy.yml` can be started by hand (`workflow_dispatch`), from `main` only:

```sh
gh workflow run deploy.yml --repo roncproject/multideplo --ref main
gh run watch --repo roncproject/multideplo
```

Warning: a successful run goes on to deploy to **production**. That is the
normal pipeline, but be aware.

In the run, the steps **Checkout Hardened RuhRohgue Game Code** (in the `build`
job) and **Checkout RuhRohgue Test Sources** (in `acceptance`) must pass. In
the step's log, `Fetching the repository` over SSH confirms the key is in use.

## Step 6: retire the old token

Only after step 5 is green:

1. Delete the secret: `gh secret delete DEPENDENCY_GITHUB_TOKEN --repo roncproject/multideplo`
2. Revoke the PAT at GitHub > Settings > Developer settings > Personal access tokens.
3. Remove the two `token: ${{ secrets.DEPENDENCY_GITHUB_TOKEN }}` lines from
   the checkout steps in `deploy.yml` (and the "falls back to the PAT" comment).

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Still `Bad credentials` | PR #25 not merged, so the workflow still only uses the PAT. |
| `Permission denied (publickey)` | Public key not added to `ruhrohgue`, or the secret holds the wrong or a truncated key. Re-run steps 2 and 3. |
| `Host key verification failed` | Rare; re-run. The checkout action handles GitHub's host keys. |
| Secret set but ignored | The secret name must be exactly `RUHROHGUE_DEPLOY_KEY`. |
| Rotating the key later | Repeat steps 1 to 4; then delete the old deploy key with `gh repo deploy-key delete <id> --repo roncproject/ruhrohgue`. |
