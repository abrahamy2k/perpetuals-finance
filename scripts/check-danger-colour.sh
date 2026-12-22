#!/bin/sh
# Danger has one colour, risk/danger (heat/500, heat/400 under Increase Contrast), resolved for the current
# contrast in the dangerColor environment value. Fails when a view draws the raw token, the heat hex values or a
# system red instead, anywhere outside the token file and the one place that resolves it.
set -eu
cd "$(dirname "$0")/.."
status=0
matches=$(grep -rnE 'Color\.riskDanger|\.riskDangerIncreasedContrast|0xFF6A2B|0xFF8457|FF6A2B|FF8457|Color\.red\b|\.foregroundStyle\(\.red\)|systemRed' \
    App Packages/PerpetualsKit/Sources \
    --include='*.swift' \
    | grep -v 'Packages/PerpetualsKit/Sources/DesignSystem/Tokens/Color+Tokens.swift' \
    | grep -v 'App/Shell/DisplayPreferences.swift' \
    | grep -v 'App/Shell/RootView.swift:.*riskDangerIncreasedContrast : .riskDanger' || true)
if [ -n "$matches" ]; then
    echo "Danger colour drawn outside the dangerColor environment value:" >&2
    echo "$matches" >&2
    status=1
fi
exit "$status"
