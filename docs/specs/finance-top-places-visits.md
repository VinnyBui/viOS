# Finance: Top places by visits

## What the owner asked for (24 Dec 2026)
- "Biggest categories" on Analytics becomes **Top spending**. Wording only.
- "Top places should be multiple visits", "and not about the amount of money spent."

## Rules
- Last 6 months of spending, as now. A visit is one entry with that place; spellings still match through `placeKey`.
- Only places with 2 or more visits, most visits first, at most five.
- Ties: the higher amount first, then the name.
- The "entries have no place" line keeps its meaning. Single-visit places are not counted in it.
- Nothing with 2 visits, but some places logged: say so, instead of "No places yet".
- No place logged at all: today's "No places yet" message stays.
- Tapping a place still opens its entries.

## Not changing
- Top spending's figures, order, budget lines and drill-in.
- Ask viOS on the server ranks places in its own queries. In the app, the sample question "When did I last go to …?" uses the first top place, so it will name the most visited one, or be left out when no place has 2 visits.
- No database change.

## Row (owner picked A, 24 Dec 2026)
"12 visits" bold on the right, the six-month total in small soft text under the name. Approved mock: canvas page "Top places by visits".
