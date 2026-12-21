#!/bin/sh
# Xcode Cloud: po stiahnutí repa vygeneruje Xcode projekt z project.yml.
set -e
cd "$CI_PRIMARY_REPOSITORY_PATH"

# Číslo buildu z Xcode Cloud (s odstupom, aby nekolidovalo s ručne nahratými buildmi).
if [ -n "$CI_BUILD_NUMBER" ]; then
  NUM=$((100 + CI_BUILD_NUMBER))
  sed -i '' "s/CURRENT_PROJECT_VERSION: \"[0-9]*\"/CURRENT_PROJECT_VERSION: \"$NUM\"/" project.yml
fi

brew install xcodegen
xcodegen generate
