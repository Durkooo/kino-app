#!/bin/bash
# build.sh <sha> – počká na oba archívy Xcode Cloud a vypíše výsledok
for i in $(seq 1 ${2:-60}); do
  R=$(gh api repos/Durkooo/kino-app/commits/$1/check-runs --jq '.check_runs[] | "\(.name)|\(.status)|\(.conclusion)|\(.output.title // "")"' 2>/dev/null)
  if [ -n "$R" ] && ! echo "$R" | grep -qE "\|(queued|in_progress)\|"; then echo "$R"; exit 0; fi
  sleep 20
done
echo "čas vypršal"; echo "$R"
