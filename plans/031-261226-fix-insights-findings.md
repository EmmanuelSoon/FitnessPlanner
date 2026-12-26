# Plan 031: Fix the insights review findings

## Context
The reviews of #82 and #83 found five older bugs on the Insights screen. Each one is reproduced by a test that fails on `main` at `283be7f`.

## Changes

### 1. The "All" window includes the earliest session
`resolveWeeks` counted days, but the window starts on a Monday. A first session on Wed 10 Sep 2025, seen on Wed 7 Jan 2026, was before the window's start on 15 Sep.
Count Monday weeks from the earliest session's week to this week, including both. The limits of 8 and 156 weeks stay.

### 2. The summary names lifts that are getting worse
When no lift was progressing, the text always said "Nothing has moved in six weeks. Your last few sessions repeated the same weights."
If any lift is regressing, say "Nothing is moving up. Deadlift is trending down." The old text stays when every lift is holding, as in plan 022.

### 3. A new user's first weeks are not "heavy"
The weeks before the first session were averaged in as zeros. Leave them out, and show no label or average mark until there are two completed weeks since the first session.
A week skipped after the first session still counts as zero.

### 4. The distance change says "vs 7w ago"
The chart has 8 weeks including this one, so its first week is 7 weeks ago.

### 5. The pace trend names the selected run type
With a type selected: `No "Tempo" runs logged in the last 8 weeks.` The quotes keep the "Other" type readable.

### Tests and comments
Small corrections from the same reviews in the insights tests and in the `InsightsCache` comments.

## Verification
- `flutter test` and `flutter analyze` are green.
- Phone: open Insights and check Strength with "All" selected, and Running with each run type.
