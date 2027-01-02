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
   version, ship, poll Elastic Beanstalk until the environment is Ready, on the new
   version and Green three times in a row, and redeploy the previous version on failure
   (as merged, 1 Jan: the health comes from the AWS API, not from a request to the site).
7. **The container fails loudly** (30 Dec, #12, #13). The entrypoint exits non-zero if
   java or nginx dies, so Elastic Beanstalk restarts it; java runs as an unprivileged
   user, and the nginx master stays root only to bind port 80.
8. **Pin what the pipeline runs** (30 Dec, #15): actions by commit SHA, npm tools by
   version, the base image by digest, with Dependabot proposing updates.
9. **The public game repo is checked out without a token** (30 Dec, #28, by the owner).
   The personal token had expired, and `ruhrohgue` is public, so no credential is
   needed. A deploy key (PR #25, walkthrough #29) was prepared first and closed as
   unnecessary; it is only worth reviving if `ruhrohgue` becomes private.
10. **app2 is removed** (30 Dec, #17; merged 1 Jan as #26): it was a CI
    placeholder that served nothing.

11. **Dependency bumps are grouped, and runtime majors are deliberate** (31 Dec, #41): every merge to `main` runs the whole pipeline and deploys, so action
    updates arrive as one pull request, and the Java base image never jumps a major
    version through a bot.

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
- **#10** (#21): see decision 6. Merged later in a changed form; see 1 January 2027.
- **#11 to #14** (#23): health polling instead of `sleep 12`; supervision and a
  `HEALTHCHECK`; java as user `app` through `su-exec`; teardown steps only for steps
  that ran. Tested in Docker with a stand-in for java: java ran as `app`, a bad jar
  exits 1, killing nginx exits 1. The first nginx check did not work (`pgrep -x`
  does not match under busybox, and `kill -0 ""` succeeds), so it reads the pidfile
  instead.
- **Low items:** #15 pins (#24), #16 deploy key support (#25, issue stays open until
  the key exists), #17 app2 removed (#26, stacked on #18; merged 1 Jan), the e2e-proxy README with
  its port-8080 default (#27).
- Merged on request: #18, then #20. Another pull request, #22 (a manual trigger for
  the deploy workflow), had been merged by the owner shortly before.
- **Found: the pipeline was blocked.** The run after #22 failed at the checkout of
  `ruhrohgue` with "Bad credentials": `DEPENDENCY_GITHUB_TOKEN` (set 20 September) had
  expired, so every run stopped in the build job and nothing reached acceptance or
  production. The runs of #18 and #20 failed the same way. I prepared a deploy key
  (#25) and a walkthrough (`docs/deploy.md`, #29); before they were used the owner
  merged #28, which checks the public repo out without a token. Both were closed.
- **The new proxy suite earned its place at once.** After #28 the build failed in the
  step added by #20: `greenlet` has no wheel for the runner's Python 3.14, so #30 pins
  Python 3.12. The next run then ran the suite for the first time: 3 of 4 scenarios
  passed and *`/app1/` serves the same game* failed with a 404. `proxy_pass` had no
  trailing slash, so nginx forwarded `/app1/` unchanged and the game has no such route.
  Probably broken since the alias was added, and no test had looked. Fixed by the owner
  in #32. Production was untouched by all of these failures: the gate stopped them in
  the build job.
- Prep for merging: #26 retargeted to `main`; #24 brought up to date with `main` and
  every action pinned, including the new `setup-python` and the keepalive job's
  checkout; the merge order below worked out.
- This log (`docs/log.md`).

### 31 December 2026
- The run for #32 (the `/app1/` prefix fix) went green: build, acceptance and deploy
  all succeeded in 9 minutes (00:14 to 00:23 UTC). The first complete pass since
  14 November, and the first to run the proxy suite from #20 and reach production with
  it in place. Production had no post-deploy smoke test yet (#21 is not merged).
- Merged #23 on request: #11 health polling, #12 nginx and java supervision with a
  `HEALTHCHECK`, #13 java as an unprivileged user, #14 teardown guards. Issues
  #11 to #14 closed; #9 had closed with #20. I had advised waiting for the run of
  #32 first; it was still going when #23 was merged, and the concurrency setting
  queued the new run behind it, so they did not overlap.
- The run for #23, the first with the non-root container, went green: build,
  acceptance and deploy all passed in 20 minutes (00:19 to 00:39 UTC). The game starts
  and serves under the unprivileged user on Elastic Beanstalk, and production runs
  that version.
- Merged #24 on request, once that run was green: actions pinned by commit SHA, newman
  and its reporter by version, the base image by digest, plus Dependabot. Issue #15
  closed. Its run was green too (00:39 to 00:50 UTC). Because of the pins, a bump to
  an action or the base image is now a visible pull request.
- Dependabot opened eight pull requests within minutes, as designed (#33 to #40):
  `setup-python`, `setup-java`, `checkout`, `upload-artifact`, `download-artifact`,
  `playwright`, `behave` and the base image. Two to look at carefully: #40 moves the
  base image from Corretto 17 to 27, a jump of several Java versions for a game built
  and tested on 17; and #37 moves Playwright 1.47 to 1.66, which was pinned on
  purpose and drags in `greenlet` (the reason #30 pinned Python 3.12). None of them
  has been reviewed or merged; each deploys on merge.
- Dependabot tamed (#41): all action bumps grouped into one weekly pull request; the pip
  dependencies of the proxy suite grouped into one monthly one; major `amazoncorretto`
  updates ignored, so the Java runtime stays on 17 until someone chooses otherwise
  (decision 11). Closed by hand on request: #40 (Java 17 to 27) and #37 (Playwright
  1.47 to 1.66, pinned together with `greenlet`, see #30).
- **A slip on my side:** #41 was branched from a local `main` I had not pulled since the
  earlier merges. It did not have the `dependabot.yml` that #24 added, so the two files
  collided (add/add) and the merge was refused. Fixed by merging `origin/main` into the
  branch and keeping the grouped version; then merged. The other open branches (#21,
  #19, #26, #27, #31) were created from the same stale `main`; #31 only touches the
  log, the others may need the same treatment if they conflict. Always pull `main`
  before branching.
- The run for #41 went green (build, acceptance, deploy, 11 minutes, 15:34 to 15:44 UTC).
  Four green runs in a row now: #32, #23, #24, #41.
- Dependabot then replaced the six separate pull requests with two grouped ones: #43
  (six GitHub Actions bumps, several of them majors, for example checkout 4 to 7) and
  #42 (Playwright and behave). #42 brings back the Playwright 1.47 to 1.66 jump that
  was closed as #37: the Java image was the only major update excluded. Neither is
  reviewed or merged.
- Production health check for #21: tried to look at it and could not. The public site
  `https://ruhrohgue.dev` answers scripted requests with a Cloudflare challenge (403,
  `Cf-Mitigated: challenge`), which is why #21 tests the Elastic Beanstalk address
  instead. That address is not in the repository and the local AWS credentials are
  invalid, so whether production answers plain HTTP on `/actuator/health` is still
  unknown. Left to the owner (command in the open list).
- Pull requests of mine still open: #21, #19, #26, #27, #31.

### 1 January 2027
- Merged #31 on request: this log, and with it the `docs/` folder, is now on `main`.
- **#21 was merged by someone else, in a different form from mine.** A later commit
  (`dc6e4c9`) replaced my `curl` against the Elastic Beanstalk address. The deploy job
  now records the version production runs, ships the bundle, and polls
  `aws elasticbeanstalk describe-environments` until the environment is Ready, on the
  new version label and Green, three polls in a row (up to 80 polls of 15 seconds).
  If that fails, and only if the update actually started, it rolls back to the recorded
  version, and refuses to do so when that label is empty, `None` or the same as the new
  one. Its run was green (23:09 to 23:19 UTC): the wait passed and the rollback step
  was skipped. Issue #10 is done. I have read the merged workflow but not reviewed it
  line by line.
- That makes the open question from 31 December moot: nothing needs the Elastic
  Beanstalk address or plain HTTP on `/actuator/health`. The Cloudflare challenge on
  `ruhrohgue.dev` no longer matters for the pipeline.
- Five green runs in a row now: #32, #23, #24, #41, #21.
- Merged #44 (the log update above), then #27 (the e2e-proxy README) on request.
- **#26 conflicted with `main`** (found by merging `main` into a scratch copy of each
  branch; GitHub still showed "unknown"): the Dockerfile, because #23 had rewritten the
  same area. Resolved by merging `main` into the branch, keeping #23's Dockerfile and
  dropping only the `COPY app2.jar` line. #19 merged cleanly. Docker Desktop was not
  running, so I could not build the image locally; the pipeline's build job was the
  test.
- Merged #26 on request: app2 is gone (placeholder jar, COPY, `/app2/` route,
  README section, 502 test). Issue #17 closed. Its run was green (17:46 to 17:55 UTC),
  including the proxy suite against the rebuilt image. The runs for #31, #44 and #27 were
  green as well: eight in a row at that point.
- The run for #45 (this log's previous update) was green too: build, acceptance and
  deploy in 11 minutes (18:45 to 18:56 UTC). Nine green runs in a row.
- The run for #47 was green (19:57 to 20:09 UTC); ten in a row.
- **#46, not written by this session** (opened and merged from the owner's account,
  20:25 UTC): a deploy run on an unchanged commit, for example a manual run after a
  game-code change, failed at `create-application-version` because the label
  `release-<sha>` already existed, and the upload before it had overwritten the bundle
  of that existing version. The label is now `release-<sha>-<run id>-<attempt>`, used
  by the S3 path, the ship step, the wait step and the rollback, so every run registers
  a fresh version. It also masks the Elastic Beanstalk storage bucket name (it contains
  the AWS account number) with `::add-mask::` in the production and acceptance steps,
  and updates the README. It touches the same steps #21 added; I read the diff, and the
  label is consistent across all four places. Its run was green (20:25 to 20:36 UTC),
  including the wait and the skipped rollback: eleven in a row. Side effect: the
  "release-<sha>" labels mentioned above for #21 are now longer, and the rollback
  compares against the new label.
- Pull requests of mine still open: #19 (waits for the owner's AWS setup). Dependabot's
  #42 and #43 are open as well. Open issues: #8, #3.

## Open

- **For the owner, most blocking first:**
  1. Test #43 (the grouped action bumps; the pipeline does that) and #42 (Playwright
     1.47 to 1.66 and behave) on their own, one at a time: #42 especially, because of
     `greenlet` and Python 3.12 (#30).
  2. #8: create the acceptance IAM role and profile, set the variable, check
     `iam:PassRole` for the deploy role; then merge #19.
  3. Then merge #19 and watch its run (every merge to `main` runs the whole pipeline,
     including a production deploy).
  4. Housekeeping from #16 (the issue is closed): delete the unused
     `DEPENDENCY_GITHUB_TOKEN` secret and revoke the token, if not done yet.
  5. #3: close it or rewrite it; `tests/e2e-proxy` is already a working version of it.
- **To watch:** the rollback in #21 has never fired for real; the first failed deploy is
  its test. Also whether the `keepalive` branch keeps the scheduled cleanup alive
  past mid-January.
- **Ideas:** skip the pipeline for documentation-only merges (`paths-ignore`); both jobs
  check out the game repo's default branch separately, so acceptance can run on
  different sources than the build (ruhrohgue RUHR-WSH-32: pin to a tag); the Docker
  digest pin needs Dependabot updates merged to keep getting base-image fixes; major
  bumps for pip dependencies could be excluded like the Java image.
