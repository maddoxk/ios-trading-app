Steps show where someone is in a short multi-step flow and how much is left.

## Use when
- A task is split into 3 to 5 stages so it doesn't overwhelm: exports, imports, sharing setup.

## Don't use when
- The views can be visited in any order. Use `mer-tabs`.
- More than 5 steps. Rethink the flow.

## Rules
- Put "Step N of M" in the header as well as the step row.
- Done steps show a check on `action-primary`. The current step uses `aria-current="step"`.
- Footer: Back on the left, Cancel and the primary Continue on the right.

## Accessibility
Use an `<ol>` so order is announced. Step names are nouns or short verbs.
