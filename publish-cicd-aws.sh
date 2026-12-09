#!/usr/bin/env bash
# Publishes cloudforge-cicd-aws to your PERSONAL GitHub account (Gowtham07070).
# Run from the folder that contains cloudforge-cicd-aws/.
set -euo pipefail
USER_NAME="Gowtham07070"
REPO="cloudforge-cicd-aws"
NOREPLY="157710020+Gowtham07070@users.noreply.github.com"   # keeps your office email out of the commits
cd "$(dirname "$0")/${REPO}"

[[ -d .git ]] || git init -q -b main
git config user.name  "${USER_NAME}"
git config user.email "${NOREPLY}"
git add -A
git diff --cached --quiet || git commit -q -m "Initial commit: CloudForge CI/CD on AWS"

if [[ "$(gh api user --jq .login 2>/dev/null || true)" == "${USER_NAME}" ]]; then
  gh repo create "${USER_NAME}/${REPO}" --public --source . --remote origin --push
else
  echo "gh is not logged in as ${USER_NAME}."
  echo "Create an EMPTY public repo named ${REPO} on github.com, then press Enter to push."
  read -r _
  git remote remove origin 2>/dev/null || true
  git remote add origin "git@github-personal:${USER_NAME}/${REPO}.git"   # your personal SSH alias
  git push -u origin main
fi
echo "Pushed. Open https://github.com/${USER_NAME}/${REPO}/actions to watch the first run."
