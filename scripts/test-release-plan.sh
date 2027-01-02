#!/usr/bin/env bash
# Test di release-plan.yml: estrae lo script dal workflow e lo esegue su un repository di prova, con `gh` finto.
# Uso: scripts/test-release-plan.sh
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; FAILED=0
python3 - "$ROOT/.github/workflows/release-plan.yml" >"$T/plan.sh" <<'P'
import sys,re
s=open(sys.argv[1]).read(); b=re.search(r"- name: Test da eseguire\n.*?run: \|\n(.*)",s,re.S).group(1)
print("\n".join(l[10:] for l in b.split("\n")))
P
mkdir "$T/bin" "$T/api"
# gh finto: la risposta di ogni chiamata e' in un file col nome dell'indirizzo; senza file, errore
cat >"$T/bin/gh" <<'G'
#!/usr/bin/env bash
case "$2" in
  *release.yml/runs*) f=releases ;;
  */commits/*/pulls) f=pr-$(sed -E 's#.*/commits/(.*)/pulls#\1#' <<<"$2") ;;
  *head_sha=*) f=ci-$(sed -E 's#.*workflows/(.*)/runs.*head_sha=([^&]*).*#\1-\2#' <<<"$2") ;;
esac
[ -f "$API/$f" ] && cat "$API/$f"
G
chmod +x "$T/bin/gh"
new_repo() {
  rm -rf "$T/repo" "$T/api"; mkdir -p "$T/repo/app-be" "$T/repo/app-fe" "$T/api"; cd "$T/repo"
  git init -q -b main; git config user.name t; git config user.email t@example.test; git config commit.gpgsign false
  printf 'version 0\ncode\n' >app-be/pom.xml; echo 0 >app-fe/a; commit "start"; commit_version v1.0.0; release
}
commit() { git add -A; git commit -q --allow-empty -m "$1"; SHA=$(git rev-parse HEAD); }
commit_version() { sed -i "1s/.*/version $1/" app-be/pom.xml; commit "$1"; }
release() { git rev-parse HEAD >>"$T/api/releases"; }
pr() { echo "head-$SHA" >"$T/api/pr-$SHA"; [ -z "$2" ] || echo "$2" >"$T/api/ci-$1-ci.yml-head-$SHA"; }   # $1 = componente, $2 = esito della CI
run() {
  : >"$T/out"; : >"$T/summary"
  env PATH="$T/bin:$PATH" API="$T/api" GITHUB_OUTPUT="$T/out" GITHUB_STEP_SUMMARY="$T/summary" GITHUB_REPOSITORY=o/r \
    WORKFLOW_REF="o/r/.github/workflows/release.yml@refs/tags/v" COMPONENTS=$'be app-be-ci.yml app-be\nfe app-fe-ci.yml app-fe' \
    bash -eo pipefail "$T/plan.sh" >"$T/log" 2>&1; RC=$?
}
check() { if [ "$RC" = 0 ] && grep -qxF "tests=$2" "$T/out"; then echo "ok   $1"; else echo "FAIL $1: atteso $2"; cat "$T/out" "$T/log"; FAILED=1; fi; }

new_repo; echo 1 >app-be/a; commit "be"; pr app-be success; commit_version v1.0.1; run
check "given a change from a green pull request then no test is needed" '[]'
new_repo; echo 1 >app-be/a; commit "be"; pr app-be failure; commit_version v1.0.1; run
check "given a pull request merged with a red CI then its component is tested" '["be"]'
new_repo; echo 1 >app-fe/a; commit "fe"; commit_version v1.0.1; run
check "given a commit without a pull request then its component is tested" '["fe"]'
new_repo; echo 1 >app-be/a; commit "be"; pr app-be ""; commit_version v1.0.1; run
check "given a pull request whose CI never started then its component is tested" '["be"]'
new_repo; echo 1 >app-be/a; commit "be"; pr app-be failure; echo 2 >app-be/a; commit "be 2"; pr app-be success; commit_version v1.0.1; run
check "given a red pull request followed by a green one then the component is tested" '["be"]'
new_repo; echo 1 >app-be/a; commit "be"; commit_version v1.0.1; echo 2 >app-be/b; commit "be 2"; pr app-be success; commit_version v1.0.2; run
check "given a previous version that was never released then its changes are checked too" '["be"]'
new_repo; echo x >README.md; commit "docs"; commit_version v1.0.1; run
check "given changes outside the components then no test is needed" '[]'
new_repo; printf 'version 9\nother\n' >app-be/pom.xml; commit "v1.0.1"; run
check "given a version commit that changes something else then the component is tested" '["be"]'
new_repo; rm "$T/api/releases"; commit_version v1.0.1; run
check "given no successful release before then everything is tested" '["be","fe"]'
new_repo; git rev-parse --short=40 HEAD >/dev/null; echo 0123456789012345678901234567890123456789 >"$T/api/releases"; run
check "given a last release outside the history then everything is tested" '["be","fe"]'
new_repo; echo 1 >app-be/a; commit "be"; pr app-be failure; commit_version v1.0.1; run
check "given a red CI then the summary gives the reason once" '["be"]'
[ "$(grep -c "CI della PR failure" "$T/summary")" = 1 ] && grep -qx -- "- fe: test già verdi sulle PR, non si ripetono" "$T/summary" || { echo "FAIL riepilogo"; cat "$T/summary"; FAILED=1; }
exit $FAILED
