#!/bin/bash
# build.sh <sha> – počká na oba archívy Xcode Cloud a vypíše výsledok
SHA=$(git -C /home/user/kino-app rev-parse $1) || exit 1; echo "commit $SHA"
for i in $(seq 1 ${2:-60}); do
  R=$(gh api repos/BimboDurko/kino-app/commits/$SHA/check-runs --jq '.check_runs[] | "\(.name)|\(.status)|\(.conclusion)|\(.output.title // "")"' 2>/dev/null | grep "|")
  if [ -n "$R" ] && ! echo "$R" | grep -qE "\|(queued|in_progress)\|"; then echo "$R"; exit 0; fi
  sleep 20
done
echo "čas vypršal"; echo "$R"
