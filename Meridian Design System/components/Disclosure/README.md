Disclosures tuck secondary detail behind a labelled row so the most important facts stay visible first.

## Use when
- An inspector or panel has more properties than fit without scrolling. Show the 3 to 7 that drive decisions, and group the rest into disclosures.
- Advanced settings that most people never touch.

## Don't use when
- The hidden content is needed to finish the task. Show it.
- Only one item would be hidden. Just show it.

## Rules
- The summary is a `mer-label` plus a mono count of what's inside, so people know what they'd get by opening it.
- Remember open and closed state per user.
- Start closed, except the group the current task needs.

## Accessibility
Built on native `<details>` and `<summary>`, so keyboard and screen reader behavior come for free. Focus uses the shared ring.
