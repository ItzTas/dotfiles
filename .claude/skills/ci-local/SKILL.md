---
name: ci-local
description: Run this repo's GitHub Actions workflows locally with act (no GitHub minutes spent), skipping jobs with outside side effects, and explain any failure; --fix applies the fix and re-runs; --stand-in does the publish/deploy jobs by hand when GitHub can't run them (Actions minutes or spending limit exhausted)
argument-hint: [event] [-j job] [-W workflow] [--matrix k:v] [--all] [--fix] [--stand-in]
allowed-tools: Bash(act*), Bash(docker info*), Bash(podman*), Bash(git*), Bash(gh auth token), Read, Edit, Glob, Grep
---

Run the repo's GitHub Actions workflows on my machine with `act` (nektos/act), which executes each
job in a container that mimics the GitHub runner. The point is to validate a change **without
spending GitHub Actions minutes**. This is the local twin of `/ci`, which reads the remote CI.

Argument (`$ARGUMENTS`), all optional and combinable:
- **event** (`push`, `pull_request`, `workflow_dispatch`, …) → the event to simulate. Default:
  `push`.
- **`-j <job>`** → only that job. **`-W <file>`** → only that workflow file.
- **`--matrix k:v`** (repeatable) → only that matrix combination, passed straight to `act`.
- **`--all`** → also run jobs I classified as *unsafe* (step 2), still after confirming with me.
- **`--fix`** (= `-fix` = `-f` = bare `fix`) → after a real failure, fix it locally and re-run the
  failing job until green. Never commits or pushes.
- **`--stand-in`** → GitHub won't run the workflow (minutes or spending limit exhausted) and I need
  what its **unsafe** jobs do (publish images, deploy). Do those by hand, following step 7.

Separately, I may include **other requests** in the same message; do those first, then run.

## 0. Preconditions

- `command -v act` must succeed. If not, stop and tell me to run `! paru -S act` (it's already in
  my yadm bootstrap list, `~/.config/yadm/bootstrap.x.d/install_packages.sh`).
- The container engine must answer: `docker info >/dev/null` (on my machine `docker` is the
  podman shim and `DOCKER_HOST` points at the rootless podman socket; `act` picks that up on its
  own). If it fails, tell me `systemctl --user start podman.socket` and stop.
- Must be inside a git repo that has `.github/workflows/`. Otherwise stop and say so.
- Check whether GitHub can run Actions at all: `gh run list --limit 5`. A recent run that failed
  with no steps executed, whose job annotation (`gh api
  repos/<owner>/<repo>/check-runs/<job id>/annotations`) says "The job was not started because
  recent account payments have failed or your spending limit needs to be increased", means a push
  or merge won't build or deploy anything. Tell me, and point to `--stand-in` if I'm about to
  merge or release. `act` itself doesn't need GitHub, so steps 1-6 still work.

## 1. See what the event would trigger

```
act <event> -l [-W <file>]          # jobs that this event triggers, with stage and workflow file
```

`-l` filters by event name, so a job missing from the list doesn't run on that event. Don't rely
on it for the trigger's `branches:` / `tags:` / `paths:` filters: check those against the current
branch and diff yourself. Then **read each listed job in its workflow file** and note:
- `runs-on` labels, `if:` conditions, `needs:`, `strategy.matrix` size, `services:`,
  `environment:`.
- every `secrets.X` and `vars.X` it references (`grep -on 'secrets\.[A-Za-z0-9_]*'` etc.).
- whether it uses `actions/upload-artifact` / `download-artifact`.

## 2. Classify every job before running anything

| Class | Rule | What happens |
|---|---|---|
| **run** | Linux runner, no side effects outside the container | Runs. |
| **unsafe** | Touches the outside world: deploy, publish, release, push images/tags/commits, ssh/scp/rsync to servers, `environment:` set (usually prod/staging), cloud CLIs with real credentials, notifications to Slack/email, `gh release`/`npm publish`/`docker push`/`cargo publish`/`twine upload` and the like | **Skipped.** Only with `--all` **and** my explicit OK for that specific job in this conversation. With `--stand-in`, replaced by the host-side steps of step 7, never run inside `act`. |
| **can't** | `runs-on` is `macos-*` / `windows-*`, or a self-hosted label I have no image for | Skipped, reported as "only runs on GitHub". **Never** map these to `-self-hosted`: that runs the steps straight on my host. |
| **needs input** | References secrets other than `GITHUB_TOKEN`, or vars | Ask me for the values (step 3), or skip if I decline. |

`if:` conditions that can't hold for the simulated event (e.g. `startsWith(github.ref,
'refs/tags/')` on `push` to a branch) mean the job would be skipped on GitHub too; say so and
skip it. A **run** job that `needs:` an **unsafe** one can't run without it: report that.

Show me the plan as a short table (job → class → reason), then go on with the **run** jobs
without waiting, unless something is in **needs input**.

## 3. Secrets, vars and env

- **Always pass `--env-file /dev/null`.** `act` loads the repo's `.env` into the containers by
  default, which GitHub never does: it makes the local run differ from CI and copies my local
  config into containers.
- If the repo has `.secrets` / `.vars` / `.input` files that are git-ignored, they were set up for
  `act` on purpose: let `act` use them. Otherwise pass `--secret-file /dev/null --var-file
  /dev/null`.
- **`GITHUB_TOKEN`**: don't pass it by default; my `gh` token has far broader scope than the
  workflow's. Only if a step fails on GitHub API rate limits or private-repo access, offer
  `-s GITHUB_TOKEN="$(gh auth token)"` and pass it after I agree.
- **Other secrets**: ask me for each value. Write them to a `.secrets`-format file in the
  scratchpad (never inside the repo), pass it with `--secret-file`, and delete it after the run.
  Never echo secret values in a reply or a log excerpt.

## 4. Run

Base command (one `act` call per job, so unsafe jobs never sneak in):

```
act <event> -j <job> [-W <file>] [--matrix k:v ...] \
  -P ubuntu-latest=catthehacker/ubuntu:act-latest \
  -P ubuntu-24.04=catthehacker/ubuntu:act-24.04 \
  -P ubuntu-22.04=catthehacker/ubuntu:act-22.04 \
  --env-file /dev/null [secrets/vars flags from step 3] --rm
```

- The `-P` flags avoid `act`'s interactive first-run image prompt. Skip them if
  `~/.config/act/actrc` exists: I configured the images myself.
- Add `--artifact-server-path <scratchpad>/act-artifacts` if the job uses upload/download-artifact
  (it fails without it).
- **Matrix**: run every combination when there are up to 4; above that, run one representative
  (newest versions) unless I passed `--matrix`, and say which ones were left out.
- Run it **in the background** (`run_in_background`), logging to a file in the scratchpad: the
  first image pull alone can take minutes. Independent jobs can run in parallel; jobs linked by
  `needs:` run in order.

## 5. Diagnose and report

For each failed job, read the log around the first error and decide which kind of failure it is:
- **Real failure**: the same thing would fail on GitHub (test, lint, build, type error). Pin it to
  `file:line` and state the root cause, like `/ci` does.
- **act/local artifact**: a tool that GitHub's runner has but the `act-*` image lacks
  (`command not found`), a podman/rootless quirk, a service container that didn't come up, a step
  that talks to GitHub's own services. Say it's local-only and suggest the workaround (e.g. the
  `catthehacker/ubuntu:full-latest` image, which is ~20 GB, so ask before pulling it).

Report as a table: job (and matrix combination) → ✅ passed / ❌ failed / ⏭️ skipped (with the
class from step 2). Then the diagnosis of each ❌. End with one line saying whether this change is
likely to be green on GitHub, counting what couldn't be run locally.

## 6. `--fix`

Only for **real** failures: fix the code, then re-run **that job** (same matrix combination) with
the same command until it passes. Don't commit or push; mention `/commit` or `/pr` as the next
step. For act/local artifacts, don't change the project: report them and stop.

## 7. `--stand-in`: do the unsafe jobs by hand when GitHub can't

This is a deploy done from my machine, so everything that gates a deploy still applies.

**Gates, before anything is published:**
- The repo's own rules for merge/deploy (`CLAUDE.md` questions, PR checklists, "never push to the
  production branch") apply exactly as if CI ran it. The merge still goes through a PR; the PR
  checklist boxes are mine to tick.
- My explicit OK for the stand-in as a whole, then I see each step's commands before they run.
- Read the unsafe jobs in the workflow and list what each one produces (image + tag, release,
  webhook/API call + target) and which secrets it uses. That list is the plan; show it as a table.

**Images: promote what CI already built, rebuild only as a last resort.**
1. Find an image CI built from the same code. The workflow's tag scheme (e.g.
   `docker/metadata-action` `type=ref,event=branch`) tells which tag the source branch got. The
   code matches when the target commit's tree equals the built commit's tree:
   `git diff --stat <built-sha> <target-ref>` is empty, or only touches files the Dockerfiles
   never copy (check the `COPY` lines and `.dockerignore`; say which files differ).
2. Confirm the image really is that commit: its `org.opencontainers.image.revision` label must be
   the built SHA.
3. **Destination tags = every tag CI would push for the target branch**, not just the branch-name
   one: read all of the metadata-action `tags:` rules (`type=raw,value=latest,enable=...`,
   `{{is_default_branch}}` → check `gh repo view --json defaultBranchRef`, `type=sha`, semver).
   Then check which tag **each deploy target actually pulls** (e.g. Coolify's
   `docker_registry_image_tag`, a compose file, a k8s manifest). A target on `latest` while you
   only copied `master` gets redeployed with the old image and the deploy still says "finished".
4. **Record the destination tags' current digests to a file in the scratchpad** before
   overwriting them. That file is the rollback.
5. Copy the tag with `skopeo copy --all`, which keeps manifests and digests byte-identical
   (`pull`/`tag`/`push` may recompress layers and change the digest). Without `skopeo` on the
   host, run it from a pinned container with podman's credentials:
   ```
   podman run --rm -v "$XDG_RUNTIME_DIR/containers/auth.json:/auth.json:ro,Z" \
     quay.io/skopeo/stable:<pinned version> copy --all --authfile /auth.json \
     docker://<image>:<src tag> docker://<image>:<dst tag>
   ```
   Registry write access: for GHCR, `! gh auth refresh -h github.com -s write:packages` and then
   `! gh auth token | podman login ghcr.io -u <user> --password-stdin`.
6. Verify every destination digest now equals its source digest.
7. No matching image? Build and push locally only with my OK, and say clearly that this image was
   never tested anywhere.

**Deploy calls (webhooks, platform APIs):**
- Take the URL, method and payload from the workflow step itself; don't invent another API.
- **Secrets never go through the chat** (not pasted, not in a `!` command line). Read them from the
  keyring (`secret-tool lookup <attr> <value> ...`); if one is missing, give me the exact
  `! secret-tool store --label=... <attr> <value> ...` to run (it prompts for the value). Print
  only status codes, never headers or tokens.
- If the public host sits behind an access proxy (e.g. Cloudflare Access answers 302 to a login
  page), check for a VPN or internal route before asking for proxy credentials: `ip -brief addr`,
  `ip route`, then probe the service's health endpoint on the internal address.
- Read-only MCP or API tokens can't deploy; check what the token can do before planning around it.

**Watch and verify:**
- Poll the deploy target in the background until nothing is in progress, then check each target's
  final status one by one, and that the service actually restarted (start time in its logs) and
  isn't listed as unhealthy. A deploy that finishes suspiciously fast gets this check first.

**Report:** a table per stand-in step (what, target, result), the path of the rollback file, and
the rollback recipe: copy each recorded digest back to the destination tag
(`skopeo copy --all docker://<image>@<old digest> docker://<image>:<dst tag>`), then redeploy that
target.
