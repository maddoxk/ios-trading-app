Buttons trigger an action and are labelled with the verb that says what happens.

## Use when
- Someone needs to do something now: save, add, export, remove.
- Use `mer-btn--primary` for the one main action in a region. Only one per panel, dialog or toolbar.
- Use the default (secondary) button for the other actions. It has softer contrast so the primary action stays the obvious one.
- Use `mer-btn--minimal` for tertiary actions and map toolbars.
- Use `mer-btn--danger` only for destructive actions, and confirm before acting.

## Don't use when
- The action navigates to another place. Use a `mer-link`.
- You are switching views inside one panel. Use `mer-tabs`.
- Never put two primary buttons side by side. Never stack a danger button next to the safe choice: separate them with `mer-actions__spacer` so a slip of the mouse can't destroy work.

## States
| State | How | Rule |
| --- | --- | --- |
| Default | base class | Reads as clickable from fill, border and label alone. |
| Hover | `:hover` | Small shift in the same hue (`action-primary-hover`). No new colors. |
| Active | `:active` | Darker fill (`action-primary-active`) and a 1px nudge, like a press. |
| Focus | `:focus-visible` | 1px gap plus 2px `focus-ring`. Never remove it. |
| Disabled | `aria-disabled="true"` | Muted but visible. Always explain why with a `mer-tip` or helper text. Prefer `aria-disabled` so the reason stays reachable by keyboard. |
| Loading | `is-loading`, `aria-busy="true"` | Spinner replaces the label. Button ignores clicks so nothing submits twice. |
| Success | `is-success` | Check icon and a past-tense label ("Saved"). Return to default after about 2 seconds. |
| Error | `is-error` | Warning icon, a retry label, and an inline message nearby. Stays clickable. |
| Selected | `aria-pressed="true"` | Only for toggles and segmented groups. Stays on until turned off. |

## Sizes
32px default. 24px `mer-btn--sm` inside tables, toolbars and dense panels. Icon-only buttons (`mer-btn--icon`) need an `aria-label` and a tooltip.

## Accessibility
Use a real `<button>`. Labels are 1 to 3 words, sentence case. White text on `action-primary` passes 4.5:1 in every state in both themes.
