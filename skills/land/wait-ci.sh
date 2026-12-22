#!/usr/bin/env bash
# Wait for the CI runs on one commit, then report. Every wait has a budget, so a
# hung run ends the wait with a report instead of an open-ended watch.
# Usage: wait-ci.sh <pr> [sha]        a PR's pushed commit (sha defaults to the PR branch's tip)
#        wait-ci.sh --commit <sha>    any commit, such as a merge commit on main
# Run it as one Bash call with a 600000 ms timeout, or with run_in_background
# when CI usually takes longer than 10 minutes.
# Exit: 0 green, 1 red (failing checks listed), 2 bad usage, 3 nothing to judge the
# commit by (no run started, no checks listed, or the PR's head is another commit), 4 stalled (a run passed its budget; what is still running is listed).
# WAIT_CI_POLL (seconds, default 15), WAIT_CI_SETTLE_POLL (seconds, default 5, between
# tries while GitHub catches up with a push) and WAIT_CI_MIN_BUDGET (seconds, default 600)
# tune the loops; the tests set them low.
set -uo pipefail

poll="${WAIT_CI_POLL:-15}"
settle_poll="${WAIT_CI_SETTLE_POLL:-5}"
min_budget="${WAIT_CI_MIN_BUDGET:-600}"

if [ "${1:-}" = "--commit" ]; then
    pr=""
    ref="${2:?usage: wait-ci.sh --commit <sha>}"
else
    pr="${1:?usage: wait-ci.sh <pr> [sha] | wait-ci.sh --commit <sha>}"
    ref="${2:-}"
    if [ -z "$ref" ]; then
        # The PR's own head, not local HEAD: run from another repo, HEAD is that repo's commit
        # and the wait would end in "no run started" for the wrong commit.
        IFS=$'\t' read -r ref repo branch < <(gh pr view "$pr" \
            --json headRefOid,headRefName,headRepository,headRepositoryOwner \
            -q '[.headRefOid, "\(.headRepositoryOwner.login)/\(.headRepository.name)", .headRefName] | join("\t")' 2>/dev/null)
        # Right after a push the PR still names the previous commit; its branch doesn't.
        # A deleted branch leaves the PR's own answer.
        if [ -n "$ref" ] && tip="$(gh api "repos/$repo/git/ref/heads/$branch" -q .object.sha 2>/dev/null)"; then
            ref="${tip:-$ref}"
        fi
    fi
    if [ -z "$ref" ]; then
        echo "wait-ci: no PR #$pr in this repo ($(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || pwd))." >&2
        echo "Run it from the PR's repo." >&2
        exit 2
    fi
fi

# gh run list --commit matches only a full sha: a short one finds no runs and the
# wait never ends. Resolve it, and refuse anything that isn't a full sha.
sha="$(git rev-parse --verify --quiet "$ref^{commit}" 2>/dev/null || printf '%s' "$ref")"
if ! printf '%s' "$sha" | grep -Eq '^[0-9a-f]{40}$'; then
    echo "wait-ci: '$ref' is not a full commit sha, and git can't resolve it here." >&2
    echo "Pass the 40-character sha (git rev-parse <ref>)." >&2
    exit 2
fi

runs() { gh run list --commit "$sha" --json databaseId,workflowName,workflowDatabaseId,status,conclusion,createdAt "$@" 2>/dev/null; }

# Right after a push, gh still shows the previous commit's jobs, so first wait up
# to two minutes for a run on this commit.
started=0
for _ in $(seq 24); do
    if [ "$(runs -q length || echo 0)" -gt 0 ]; then
        started=1
        break
    fi
    sleep "$settle_poll"
done
if [ "$started" = 0 ]; then
    echo "No CI run started for $sha in two minutes. Read the workflows' on: triggers:"
    echo "a path filter that skips this commit counts as no CI."
    exit 3
fi

# A run's budget: twice the median of its workflow's last ten successful runs,
# and never less than min_budget. Cached as " <workflow>=<seconds>" pairs: macOS
# bash 3.2 has no associative arrays.
cache=" "
# Sets limit; called outside a subshell so the cache survives.
budget() {
    local wf="$1" median hit
    hit="${cache##* "$wf"=}"
    if [ "$hit" = "$cache" ]; then
        median="$(gh run list --workflow "$wf" --status success -L 10 --json createdAt,updatedAt \
            -q '[.[] | ((.updatedAt | fromdate) - (.createdAt | fromdate))] | sort | if length == 0 then 0 else .[length / 2 | floor] end' 2>/dev/null || echo 0)"
        median="${median%%.*}"
        hit=$(( 2 * ${median:-0} > min_budget ? 2 * ${median:-0} : min_budget ))
        cache+="$wf=$hit "
    fi
    limit="${hit%% *}"
}

while :; do
    open="$(runs -q '.[] | select(.status != "completed") | "\(.databaseId)\t\(.workflowDatabaseId)\t\(.workflowName)\t\(.createdAt | fromdate)"')"
    [ -z "$open" ] && break
    now="$(date +%s)"
    stalled=""
    while IFS=$'\t' read -r id wf name created; do
        [ -z "$id" ] && continue
        elapsed=$(( now - created ))
        budget "$wf"
        if [ "$elapsed" -gt "$limit" ]; then
            stalled+="$name (run $id): $(( elapsed / 60 )) min, budget $(( limit / 60 )) min"$'\n'
            # A job whose steps have all finished but still shows in progress is stuck
            # on GitHub's side; anything else is still working.
            stalled+="$(gh run view "$id" --json jobs -q '.jobs[] | select(.status != "completed") |
                "  job \(.name) (\(.databaseId)): \(.status), " +
                (if ([.steps[] | select(.status != "completed")] | length) == 0 and (.steps | length) > 0
                 then "every step finished: stuck"
                 else "on step: \([.steps[] | select(.status != "completed")][0].name // "not started")" end)' 2>/dev/null)"$'\n'
        fi
    done <<< "$open"
    if [ -n "$stalled" ]; then
        echo "Stalled on $sha:"
        printf '%s' "$stalled"
        exit 4
    fi
    sleep "$poll"
done

if [ -n "$pr" ]; then
    # The PR's checks can include ones that aren't Actions runs; read them once all runs are done.
    # gh lists the checks of whatever commit it takes for the PR's head, so they count only when
    # that is this commit both before and after. Up to two minutes for GitHub to catch up.
    pr_head() { gh pr view "$pr" --json headRefOid -q .headRefOid 2>/dev/null; }
    out=""
    for _ in $(seq 24); do
        head="$(pr_head)"
        if [ "$head" = "$sha" ]; then
            gh pr checks "$pr" --watch --interval "$poll" >/dev/null 2>&1
            out="$(gh pr checks "$pr" 2>/dev/null | awk -F'\t' '{ print $1 "\t" $2 }')"
            head="$(pr_head)"
            [ -n "$out" ] && [ "$head" = "$sha" ] && break
        fi
        out=""
        sleep "$settle_poll"
    done
    if [ "$head" != "$sha" ]; then
        echo "PR #$pr's head is ${head:-unknown}, not $sha, so its checks say nothing about this commit."
        echo "If something newer was pushed, wait on that instead."
        exit 3
    fi
else
    out="$(runs -q '.[] | "\(.workflowName)\t\(if .conclusion == "success" or .conclusion == "skipped" then "pass" elif .conclusion == "cancelled" then "cancel" else "fail" end)"')"
fi
if [ -z "$out" ]; then
    echo "No checks listed for $sha, though its runs finished. Not green: look at the PR's checks."
    exit 3
fi
if printf '%s\n' "$out" | awk -F'\t' '$2 == "fail" || $2 == "cancel" { bad = 1 } END { exit !bad }'; then
    echo "Red:"
    printf '%s\n' "$out" | awk -F'\t' '$2 == "fail" || $2 == "cancel"'
    exit 1
fi
if printf '%s\n' "$out" | awk -F'\t' '$2 == "pending" { p = 1 } END { exit !p }'; then
    if [ -n "$pr" ]; then exec "$0" "$pr" "$sha"; fi
    exec "$0" --commit "$sha"
fi
echo "Green: $(printf '%s\n' "$out" | grep -c .) check(s) passed or skipped on $sha."
