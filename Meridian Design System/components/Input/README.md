Inputs collect short values on `surface-field` with a `border-control` edge that meets 3:1.

## Use when
- Someone types a single value: a name, an ID, a search.

## Don't use when
- The choice comes from a fixed list of five or fewer. Use a segmented `mer-btn-group`.
- The value is long text. Use a textarea with the same tokens.

## Anatomy
Label above (`mer-label`, linked with `for`). Field. Helper text below (`mer-help`, linked with `aria-describedby`). Keep label, field and helper close together and leave `space-4` between separate fields so each group reads as one unit.

## States
| State | How | Rule |
| --- | --- | --- |
| Default | base class | `border-control` edge. |
| Hover | `:hover` | Border shifts to `text-secondary`. |
| Focus | `:focus` | `action-primary` border plus the shared focus ring. |
| Disabled | `disabled` | Muted fill. The helper says why it's locked. |
| Invalid | `aria-invalid="true"` | Danger border and tint. The message says what's wrong and how to fix it. |

## Accessibility
Placeholders are hints, never labels. Error text never relies on red alone. It states the problem in words.
