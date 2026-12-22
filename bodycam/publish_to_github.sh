#!/usr/bin/env bash
set -euo pipefail

REPO_NAME="${1:-bodycam-10-31-realism}"

if ! command -v git >/dev/null 2>&1 || ! command -v gh >/dev/null 2>&1; then
  echo "Install git and GitHub CLI first: pkg install git gh" >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  gh auth login --web
fi

LOGIN="$(gh api user --jq .login)"
git init -b main >/dev/null 2>&1 || git branch -M main
git config user.name "$LOGIN"
git config user.email "${LOGIN}@users.noreply.github.com"
git add -A
if ! git diff --cached --quiet; then
  git commit -m "Bodycam 10-31 realism pass"
fi

if git remote get-url origin >/dev/null 2>&1; then
  git push -u origin main
else
  gh repo create "$REPO_NAME" --public --source=. --remote=origin --push
fi

echo "Published: https://github.com/${LOGIN}/${REPO_NAME}"
echo "Open Actions and run 'Android APK' to build the debug APK."
