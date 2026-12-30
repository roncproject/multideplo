# Development log

How the multideplo deployment came about, the decisions that shaped it, and what was
done, session by session. A new entry is added after each working session, at the
bottom of *Sessions*.

Entries up to 15 November 2026 are reconstructed from the Git history; the entry of
30 December was written from the working session itself.

## Start

multideplo holds the deployment configuration for the RuhRohgue game app on AWS
Elastic Beanstalk: a Dockerfile (Nginx reverse proxy in front of the Java app),
`nginx.conf`, `entrypoint.sh`, the Elastic Beanstalk port mapping, and the GitHub
Actions pipeline that builds, tests and ships it. The game's own source lives in
`roncproject/ruhrohgue` and is pulled in during CI; this repository has no
application code.

Its history, from the commits: a sample placeholder replaced by the real app
(September), an e2e suite for the Nginx routing (WISH-03), a fix for `/api/` pointing
at a dead port, and in November the acceptance gate (WISH-05, #7), which took five
failed runs on 14 November (OIDC trust policy, environment readiness, service role)
before it went green.

## Design decisions

Each decision has a number, the date it was made and the reason. A later decision that
changes an earlier one says so.

1. **Every push to `main` goes build, acceptance, deploy** (14 Nov 2026, WISH-05).
   Acceptance stands up a throwaway single-instance environment from the exact bundle
   the build produced and runs the same suites against it over plain HTTP, never
   through Cloudflare. Production ships that same zip, never a rebuild.
2. **AWS access through OIDC, no stored keys** (14 Nov). The deploy role's trust policy
   is scoped to this repository and `main`.
3. **Stale acceptance environments are swept** (14 Nov). A scheduled workflow
   terminates any `ruhrohgue-acc-*` environment older than two hours.
4. **Changes go through pull requests, not straight to `main`** (30 Dec). A push to
   `main` runs the whole pipeline including the production deploy, so work is put on a
   branch and merged by the owner.
5. **Acceptance must not run with production's IAM instance profile** (30 Dec, #8). It
   used to copy production's, so a bug under test could write to production's scores.
   The workflow takes a dedicated profile from `ACCEPTANCE_IAM_INSTANCE_PROFILE` and
   falls back, with a warning, until it is set.
6. **A failed production deploy rolls itself back** (30 Dec, #10). Record the running
   version, ship, poll for Ready, smoke-test the environment's own address (not
   Cloudflare), redeploy the previous version on any failure.
7. **The container fails loudly** (30 Dec, #12, #13). The entrypoint exits non-zero if
   java or nginx dies, so Elastic Beanstalk restarts it; java runs as an unprivileged
   user, and the nginx master stays root only to bind port 80.
8. **Pin what the pipeline runs** (30 Dec, #15): actions by commit SHA, npm tools by
   version, the base image by digest, with Dependabot proposing updates.
9. **The game repo is read with a read-only deploy key, not a personal token**
   (30 Dec, #16): preferred when the secret exists, the token as fallback until then.
10. **app2 is removed** (30 Dec, #17, proposed in PR #26, not merged): it was a CI
    placeholder that served nothing.

## Sessions

### 14 November 2026
- Acceptance gate debugged over five failed runs: the OIDC debug step, a trust policy
  mismatch (the account uses GitHub's immutable-ID subject), a manual readiness poll
  instead of the built-in waiter, the environment's event log dumped on termination,
  and the service role set explicitly. The sixth run was green (8 m 53 s).

### 30 December 2026
- Question: when was the repo last worked on? The last commit was 15 November, seven
  weeks earlier, and the working tree was clean.
- A review of the workflows, nginx, Docker and test files, plus the open GitHub issues,
  gave a prioritised list of 17 items, each with an estimate of my time and the
  owner's (critical C1, C2; high H1 to H3; medium M1 to M4; low L1 to L6).
- **C2 and H1 fixed** in #18: the scheduled cleanup would have been disabled by GitHub
  after 60 days without activity (the repository is public), so a `keepalive` job
  pushes an empty commit to a separate `keepalive` branch when `main` is quiet for 30
  days, never to `main`. And the e2e-proxy scenario expected `/api/` to return 502
  although nginx had proxied it to the game for weeks; it now asserts not-502, and
  the README no longer says `/api/` hits a dead app. Whether GitHub counts a commit on
  a side branch as activity is unconfirmed.
- Issues opened for the rest: #8 acceptance shares production's IAM profile, #9 run
  the e2e-proxy suite in CI, #10 no post-deploy smoke test or rollback, #11 fixed
  sleep, #12 nginx unsupervised, #13 root, #14 teardown with empty outputs, #15
  unpinned dependencies, #16 long-lived token, #17 app2 placeholder.
- **#8** (#19): the workflow uses a dedicated acceptance instance profile when
  `ACCEPTANCE_IAM_INSTANCE_PROFILE` is set; the role, its policies and the commands to
  create them are in `docs/acceptance-iam.md` and two JSON files. The local AWS
  credentials were invalid, so nothing could be inspected or created in AWS; the
  owner has to create the role and the variable, and check `iam:PassRole`.
- **#9** (#20): the build job builds the container, starts it on port 8080 and runs
  the behave suite against it before the bundle is uploaded.
- **#10** (#21): see decision 6. The owner has to confirm that production answers
  plain HTTP on `/actuator/health`.
- **#11 to #14** (#23): health polling instead of `sleep 12`; supervision and a
  `HEALTHCHECK`; java as user `app` through `su-exec`; teardown steps only for steps
  that ran. Tested in Docker with a stand-in for java: java ran as `app`, a bad jar
  exits 1, killing nginx exits 1. The first nginx check did not work (`pgrep -x`
  does not match under busybox, and `kill -0 ""` succeeds), so it reads the pidfile
  instead.
- **Low items:** #15 pins (#24), #16 deploy key support (#25, issue stays open until
  the key exists), #17 app2 removed (#26, stacked on #18), the e2e-proxy README with
  its port-8080 default (#27).
- Merged on request: #18, then #20. Another pull request, #22 (a manual trigger for
  the deploy workflow), had been merged by the owner shortly before.
- **Found: the pipeline is blocked.** The run after #22 failed at the checkout of
  `ruhrohgue` with "Bad credentials": `DEPENDENCY_GITHUB_TOKEN` (set 20 September) is
  expired or revoked, so every run stops in the build job and nothing reaches
  acceptance or production. The runs of #18 and #20 were expected to fail the same
  way. `ruhrohgue` is a public repository, so the checkout does not strictly need a
  token at all.
- `docs/deploy.md` (#29): a step-by-step walkthrough of the deploy key (generate,
  register read-only on `ruhrohgue`, store as `RUHROHGUE_DEPLOY_KEY`, run by hand,
  retire the token), with the "public repo, drop the token" shortcut up front. Not
  done for the owner: the steps create credentials.
- This log (`docs/log.md`).

## Open

- **For the owner, most blocking first:**
  1. The pipeline: replace the expired token. Either follow `docs/deploy.md` and
     merge #25, or delete the two `token:` lines because `ruhrohgue` is public.
     Then start a run by hand and watch the two checkout steps.
  2. #8: create the acceptance IAM role and profile, set the variable, check
     `iam:PassRole` for the deploy role; then merge #19.
  3. #10 (#21): confirm production answers plain HTTP on `/actuator/health` before
     merging.
  4. Merge, one at a time and watching each first run on `main`: #23, #24, #25, #26
     (retarget to `main` now that #18 is in), #27, #29, and this log. Several edit
     `deploy.yml`.
  5. #17: remove app2 (#26) or build it.
  6. #3: close it or rewrite it; `tests/e2e-proxy` is already a working version of it.
- **To watch:** the first runs of the new e2e-proxy step (#20) and of the container
  changes (#23): the real game now runs as a non-root user, so a failed write outside
  `/app` or `/tmp` would show up on acceptance first. Whether the `keepalive` branch
  keeps the scheduled cleanup alive past mid-January.
- **Later:** drop the personal token for good once the deploy key works (#16); the
  Docker digest pin needs Dependabot updates to be merged to keep getting base-image
  fixes.
