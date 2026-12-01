# Meridian

Meridian is a dense, dark-first interface system for operational analytics: maps, object tables, link graphs and timelines that analysts keep open all day. It is an original system and is not affiliated with any vendor.

## Principles

Each principle has a concrete rule so it can be checked, not just admired.

| Principle | Meridian rule |
| --- | --- |
| Hierarchy | One `display` or `heading` per region. Object names use `title`. Status sits before metadata in tables and inspectors. The most decision-relevant facts are visible without scrolling. |
| Progressive disclosure | Inspectors show 3 to 7 key properties, then group the rest in `Disclosure` rows with counts. Long tasks use `Steps` with "Step N of M". |
| Consistency | Components reference semantic tokens only. One button style per role across the product. Any deviation needs a written reason in the component README. |
| Contrast | One primary action per region gets the strongest fill. Secondary actions are softer. Destructive actions are red and visually apart. |
| Accessibility | Text 4.5:1, control edges and focus rings 3:1, in both themes (audit below). Every control is keyboard reachable with a visible focus ring. Color never carries meaning alone. |
| Proximity | Label, field and helper sit together. `space-4` separates groups. Danger actions are pushed away from safe ones with `mer-actions__spacer`. |
| Alignment | Everything sits on the 4px grid. Numbers right-align in mono so digits line up. Panels share edges on an 8px gutter. |

## Palette

Built on the Blooming romance palette: wine `#660033` (`wine-700`), pink `#E673AC` (`pink-400`), green `#469110` (`green-500`) and forest `#00520A` (`forest-700`).

- Wine is the frame: `surface-chrome` in both themes.
- Green and forest carry action and selection through `action-primary`. In dark mode the fill is a deeper green (`green-600`) and hover darkens (`green-700`), because white text on `#469110` only reaches 3.9:1.
- Pink is `accent` and the dark-theme `focus-ring`. Never put white text on pink.
- Status colors are separate from the brand: success is teal, warning amber, danger red.

## Tokens: two layers

1. **Primitives** hold raw values and are named by what they are: `gray-900`, `wine-700`, `green-600`. Components never use them directly.
2. **Semantic tokens** are named by the job they do and point to a primitive per theme: `surface-panel`, `text-secondary`, `action-primary-hover`, `status-danger-text`, `focus-ring`. Change a primitive and every role that uses it follows.

Families of semantic tokens:

- `surface-*`: ground, panel, raised, pressed, field, chrome, disabled, tooltip
- `text-*`: primary, secondary, disabled, link, on-chrome, on-action, on-tooltip
- `border-*`: default, subtle, control, disabled
- `action-*`: primary, primary-hover, primary-active, danger, danger-hover
- `status-*`: success, warning, danger, each with `-text` and `-bg`
- `selection-bg`, `focus-ring`, `accent`, `chrome-hover`, `viz-1` to `viz-6`

Rule for anyone building with Meridian, people or AI agents alike: pick a token by role. If no role fits, ask for a new semantic token rather than reaching for a primitive or a raw hex.

## Content fundamentals

Write like an operator's log: short, factual, sentence case.

- Buttons are verbs: "Add to investigation", not "OK".
- Name objects by type, then name: "Vessel · MV Corran Bay".
- Numbers, IDs, coordinates and timestamps use `data` (mono) with units: `12,480 t`, `2026-11-30 08:42Z`.
- Errors say what went wrong and what to do next. Disabled actions say why.
- Empty states say what is missing and offer the next step.
- No exclamation marks. No emoji.

## Typography

Inter for interface text, JetBrains Mono for data.

```html
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600&family=JetBrains+Mono:wght@400;500&display=swap">
```

- Body is 13px on an 18px line. That is a deliberate deviation from the usual 16px web default. Analysts need dense tables, so read-heavy surfaces (help pages, reports) switch to 15px.
- Headings step down clearly: `display` 28, `heading` 18, `title` 14, `body` 13, `small` 12, `label` 11.
- Running text is capped near 60 characters per line (`mer-prose`, `mer-callout__body`, `mer-help`).
- All-caps only for short `label` text, and always tracked at 0.06em.

## Layout and spacing

A 4px grid: `space-1` 4, `space-2` 8, `space-3` 12, `space-4` 16, `space-6` 24, `space-8` 32. Rows are 28px. Controls are 32px, or 24px in dense areas. Panels are separated by an 8px gutter with a 1px `border-default` edge, not by shadows. Shadows (`elevation-1`, `elevation-2`) are only for things that float.

## Iconography

16px line glyphs on a 16px grid, 1.5px stroke, square caps, drawn in `currentColor`. 20px in the rail. Meridian ships no icon set, so the consumer provides one that matches these rules. Every icon-only button has an `aria-label` and a tooltip.

## Motion

80ms linear for hover and state color changes. Spinners slow down under `prefers-reduced-motion`. Nothing else moves.

## Components

`Button` (all nine states), `Tag`, `Input`, `Table` (with empty state), `Navbar`, `Tabs`, `Steps`, `Callout`, `Tooltip`, `Disclosure`. Styling is in `components/bundle.css` as plain classes. Load `tokens.css`, then `bundle.css`, and set `data-theme="dark"` or `"light"` on `<html>`. State is expressed with ARIA attributes (`aria-pressed`, `aria-selected`, `aria-invalid`, `aria-disabled`, `aria-busy`) so the styling and the accessibility tree can't drift apart. Each component README covers when to use it, when not to, its states and accessibility. The Workspace card shows them assembled into a full analyst console.

## Contrast audit

Measured for every role pair in both themes. Tints are measured blended over `surface-panel`.

| Pair | Dark | Light | Needs |
| --- | --- | --- | --- |
| `text-primary` on `surface-ground` | 17.5 | 16.8 | 4.5:1 |
| `text-primary` on `surface-panel` | 16.1 | 18.2 | 4.5:1 |
| `text-primary` on `surface-pressed` | 12.4 | 14.5 | 4.5:1 |
| `text-secondary` on `surface-panel` | 7.0 | 6.2 | 4.5:1 |
| `text-secondary` on `surface-raised` | 6.4 | 5.4 | 4.5:1 |
| `text-on-chrome` on `surface-chrome` | 11.6 | 11.6 | 4.5:1 |
| `text-on-action` on `action-primary` | 5.3 | 9.5 | 4.5:1 |
| `text-on-action` on `action-primary-hover` | 7.0 | 6.7 | 4.5:1 |
| `text-on-action` on `action-primary-active` | 9.4 | 12.6 | 4.5:1 |
| `text-on-action` on `action-danger` | 5.1 | 5.6 | 4.5:1 |
| `text-link` on `surface-panel` | 9.9 | 9.5 | 4.5:1 |
| `text-link` on `selection-bg` | 7.3 | 8.0 | 4.5:1 |
| `text-on-tooltip` on `surface-tooltip` | 16.8 | 16.8 | 4.5:1 |
| `status-success-text` on `status-success-bg` | 7.3 | 5.5 | 4.5:1 |
| `status-warning-text` on `status-warning-bg` | 6.7 | 5.4 | 4.5:1 |
| `status-danger-text` on `status-danger-bg` | 6.4 | 5.9 | 4.5:1 |
| `focus-ring` on `surface-ground` | 6.7 | 12.0 | 3:1 |
| `focus-ring` on `surface-panel` | 6.2 | 13.0 | 3:1 |
| `border-control` on `surface-field` | 4.3 | 4.5 | 3:1 |
| `border-control` on `surface-panel` | 3.9 | 4.5 | 3:1 |
| `accent` on `surface-panel` | 6.2 | 13.0 | 3:1 |

## Review checklist

Run this on every new screen, whether a person or an AI made it.

1. Every color, space and radius maps to a semantic token. No raw hex, no primitives.
2. One primary action per region. Danger actions are separated from safe ones.
3. Every interactive element has hover, focus, active and disabled treatments, and disabled ones explain why.
4. Tab through the screen. Focus is always visible and the order follows the layout.
5. Check both themes. Nothing readable falls below the audit ratios.
6. Remove the color. Status and meaning still read from words and icons.
7. The key facts are visible without scrolling. Everything else is one disclosure away.
