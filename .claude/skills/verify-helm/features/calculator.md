# Calculator

Typing an arithmetic expression or a unit conversion in root search shows a 124-high Calculator row above Results, with the expression on the left and the answer on the right. Return copies the answer and ⇧⌘C copies the expression, each with the HUD "Copied to Clipboard".

## Sub-features

- `calc-row` shows the Calculator section for an expression such as `2+2*3` (answer `8`).
- `calc-units` converts `10 km in mi` (`6.21371192237 mi`) and `100 f to c` (`37.7777777778 °C`).
- `calc-copy` copies the answer with Return and the expression with ⇧⌘C, then hides the panel.
- `calc-hidden` shows no row for a lone number (`1`), incomplete input (`(2+3`), or when a Results title or alias starts with the query (a quicklink named `3*3 grid` hides the row for `3*3`).
- `calc-error` shows the row with "Division by zero" for `1/0`. Return on it shakes the panel and copies nothing.
- `calc-currency` converts `100 usd in azn` with the note "Rates by ExchangeRate-API", prefixed by "rates from <date> · " for rates a day old. With no cached rates, there is no row.

## How to get to it (user POV)

- Open the launcher with the hotkey and type an expression.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.

- **Row.** Run `helmctl hotkey`, then `helmctl type '2+2*3'`. `ax panel` has `"sections":[["Calculator"],["Use \"2+2*3\" with…"]]`, and the first entry in `rows` has height 124 and `texts` `["2+2*3","8"]`. The labels carry `helm.calculator.expression` and `helm.calculator.answer`.
- **Copy Answer.** Run `helmctl key return`. `ax panel` shows `"hud":"Copied to Clipboard"`, and `helmctl pb get` reads `8`.
- **Copy Expression.** Reopen, type the expression, and run `helmctl key shift+cmd+c`. `pb get` reads the expression.
- **Actions.** `helmctl key cmd+k` on the row lists Copy Answer and Copy Expression only.
- **Hidden by a title.** Create a quicklink named `3*3 grid` (see [quicklinks.md](./quicklinks.md)), then type `3*3`. `sections` is `[["Results"],…]` with the quicklink first. `3*4` still shows the Calculator row.
- **Perf.** `helmctl perf keystroke --script /abs/path/scripts/verify/calc-queries.txt` types four expressions of about 60 characters.

## Gotchas

- The panel keeps the query after a hide. Clear it with `helmctl key cmd+a` and `helmctl key delete` before the next query, because `esc` on an empty field hides the panel.
- `helmctl type` posts `*`, `^`, `(`, `)`, `+`, and `%` with shift since PR #17. Older drivers type them wrong.
- Currency rows need rates in the lane's database. Helm fetches them at launch, so the VM needs network on the first launch; with no cache and no network, `100 usd in azn` shows no row. The note label carries `helm.calculator.note`.
- An `/etc/hosts` entry alone does not take the VM offline for Helm: the endpoint's DNS HTTPS record carries IP hints that URLSession uses. Block outbound 443 too: `echo 'block drop out quick proto { tcp udp } to any port 443' | sudo pfctl -a com.apple/helmblock -f -`, then `sudo pfctl -E` and keep the token it prints. Restore with `sudo pfctl -a com.apple/helmblock -F all` and `sudo pfctl -X <token>`.
- Seed old rates with `sqlite3 <data>/helm.sqlite "UPDATE currency_rates SET fetched_at = '2026-11-01 00:00:00.000', updated_at = '2026-11-01 00:00:00.000'"` while Helm is quit.
