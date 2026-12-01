Tabs switch between views of the same data, marked by a 2px `action-primary` underline.

## Use when
- Two to six views of the same data set: map, graph, table, timeline.

## Don't use when
- The views are steps in a sequence. Use `mer-steps`.
- You are changing a display mode inside one view. Use a `mer-btn-group`.

## States
Default `text-secondary`. Hover `text-primary`. Selected `aria-selected="true"` with the underline. Focus uses the shared ring.

## Accessibility
`role="tablist"` on the row and `role="tab"` on each tab. Arrow keys move between tabs. Labels are nouns. Add a mono count when it helps triage.
