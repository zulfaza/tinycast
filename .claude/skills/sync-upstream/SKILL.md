---
name: sync-upstream
description: Merge abue-ammar/tinycast (upstream/main) into the zulfaza/tinycast fork, open the sync PR, and optionally release a beta. Use when the user says "sync upstream", "resync with upstream", "sync the fork", or "release beta" after a sync.
---

# Sync upstream

Follow AGENTS.md "Repository sync". Sync is additive. Never reset, force-checkout or overwrite
fork-only work. Never auto-resolve a conflict by taking ours or theirs.

## 1. Preflight

```sh
git status --short                      # must be clean; stop if not
git fetch origin --tags && git fetch upstream --tags
git log --oneline origin/main..upstream/main          # nothing new: tell the user and stop
gh pr list --repo zulfaza/tinycast --state open       # open fork work must merge into main first
```

If an open fork PR or an unmerged local fork branch exists, tell the user. Fork feature work must
merge into `main` before a sync.

## 2. Branch and merge

`D` is today's date (`YYYY-MM-DD`). Always start from `origin/main`, never from upstream or a tag.

```sh
D=$(date +%F)
git checkout -b chore/sync-upstream-$D origin/main
git branch safety/pre-sync-$D origin/main
U=$(git rev-parse --short upstream/main)
git merge --no-ff --no-commit upstream/main
git diff --name-only --diff-filter=U
```

If rerere reports "Resolved … using previous resolution", read that hunk again. Do not trust it.

## 3. Map conflicts

```sh
B=$(git merge-base origin/main upstream/main)
git log --oneline $B..origin/main -- <conflicted paths>   # fork side
git log --oneline $B..upstream/main --stat                # upstream side
```

For each conflicted file, read both sides and the upstream commit that caused it. Sort them:

- **Mechanical** (both sides add separate items: keys, rows, list entries, renames): keep both.
  Tell the user what you kept. No question needed.
- **Overlap** (both sides changed the same behaviour): stop and ask the user with
  `AskUserQuestion`, one question per decision, with the fork and upstream behaviour in each option.

Also check for upstream-wide renames (for example test suite names) that fork-only files must
follow. Rename the fork files to match, port fork-only tests into the `TinycastTests` suites, and
update `docs/testing.md`.

## 4. Resolve and verify

Apply the decisions. Fix any doc that the merge made wrong (often `docs/features/<feature>.md`).
Then run the AGENTS.md "Before you finish" list:

```sh
rg -n '^(<<<<<<<|=======|>>>>>>>)' -- Tinycast Tests Scripts docs   # must be empty
git add -A
xcodegen generate                      # commit project.pbxproj if it changed
xcodebuild -project Tinycast.xcodeproj -scheme Tinycast -configuration Debug build 2>&1 \
  | grep -E 'error:|warning:|BUILD (SUCCEEDED|FAILED)' | sort -u
xcodebuild test -project Tinycast.xcodeproj -scheme Tinycast \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/DerivedData -quiet
./Scripts/lint.sh
grep -rln 'import AppKit\|import SwiftUI\|import Cocoa' Tinycast/Features/*/Model/   # must be empty
```

Run each fork-only or renamed suite by name too (`-only-testing:TinycastTests/<Name>`). If strings
changed, run `./Scripts/sync-strings.sh`.

## 5. Commit, push, PR

Never write `#123`, `abue-ammar/tinycast#123` or an upstream PR or issue URL in any text we write.
Describe upstream changes by commit title, with the `(#…)` suffix removed. Pin by SHA.

```sh
git commit -F - <<EOF
Sync upstream/main through $U

Merge upstream/main at $U into the fork. Upstream adds:
- <upstream commit titles, without (#…)>

Conflict decisions:
- <one line per decision>
EOF
git merge-base --is-ancestor safety/pre-sync-$D HEAD && echo ancestor-ok   # must print
git push -u origin chore/sync-upstream-$D
gh pr create --repo zulfaza/tinycast --base main --head chore/sync-upstream-$D \
  --title "Sync upstream/main through $U" --body "<see below>"
```

PR body: first line "Merges upstream/main at `$U` into the fork. Pre-sync `main` (`<sha>`) is an
ancestor of the head. Safety ref: `safety/pre-sync-$D`." Then `## Upstream changes` and
`## Conflict decisions`. No test plan. Never open the PR on `abue-ammar/tinycast`.

Link the PR (`link_pull_request`). Report the checks and what you did not test in the app. Ask the
user to merge, and ask if they want a beta.

## 6. Beta release (only when the user asks)

Releases run from `main` only, after the sync PR merges.

```sh
gh pr view <n> --repo zulfaza/tinycast --json state,mergeCommit -q '{state, sha: .mergeCommit.oid}'
git fetch -q origin && git log --oneline -1 origin/main
git tag --merged upstream/main --sort=-v:refname | grep -v beta | head -1   # base version, e.g. v0.12.11
gh workflow run release.yml --repo zulfaza/tinycast --ref main -f channel=beta -f version=<x.y.z>
gh run list --repo zulfaza/tinycast --workflow release.yml --limit 1 --json databaseId,headSha,url
```

Version is the newest upstream stable tag without the `v`. CI appends `-beta.N`. Wait for the run
in the background (`gh run watch <id> --exit-status` with `run_in_background`, then
`t3_background_wait`). Then check the exact tag, because `gh release view` with no tag skips
prereleases:

```sh
gh release view v<x.y.z>-beta.<N> --repo zulfaza/tinycast --json assets,url
git fetch -q origin --tags && git rev-parse --short 'v<x.y.z>-beta.<N>^{commit}'   # must equal merge SHA
```

The `universal` job is skipped for beta. That is expected.
