Tooltips give a short label or reason on hover and keyboard focus, inverted from the theme on `surface-tooltip`.

## Use when
- An icon-only button needs its name and shortcut.
- A disabled action needs to say what's blocking it.

## Don't use when
- The text is needed to complete the task. Put it on screen as helper text.
- The content is interactive (links, buttons). Use a popover.
- More than one sentence. Keep it under 80 characters.

## Accessibility
Wrap the trigger in `mer-tip`. Link the bubble with `aria-describedby` and give it `role="tooltip"`. It shows on `:focus-within` as well as hover, so keyboard users get it too. A disabled trigger uses `aria-disabled` so it can still take focus.
