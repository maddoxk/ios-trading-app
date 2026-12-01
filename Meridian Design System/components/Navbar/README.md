The navbar is the fixed 40px top frame on `surface-chrome`, identical in both themes so the workspace never shifts.

## Use when
- Every workspace screen. It is the one place for global search, location and save.

## Don't use when
- You need view-level actions. Put those in the panel header where they apply.

## Layout rules
- Left: mark and product name, divider, breadcrumbs to the current item. People should always know where they are.
- Right: search, then at most two actions. Save is the only primary.
- The mark is a placeholder. The consumer provides their own.

## Accessibility
Use `<nav aria-label>`. The search field needs an `aria-label` because it has no visible label.
