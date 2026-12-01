Callouts explain the state of a view in a tinted block with an icon, a bold title and one or two sentences.

## Use when
- Something about the current view needs attention: filters on, stale data, a failure.

## Don't use when
- The message is about one field. Use helper text under the field.
- The message is a brief confirmation of an action. Use the button's success state.
- Never show more than one callout per panel. If a warning and an error both apply, show only the error. The more severe state wins.

## Writing
Title says what happened. Body says what to do next. Keep body text under 60 characters per line (`mer-callout__body`).

## Accessibility
Info, success and warning use `role="status"`. Danger uses `role="alert"`. The icon is decorative (`aria-hidden`). The title carries the meaning. No side borders. The tint is the signal.
