# Translate

Typing `<text> in <language>` in root search shows a 124-high Translate card above Results: the text and its detected language chip on the left, an arrow, and the translation with the target language chip on the right, plus a speaker at the top right when macOS has a voice for the target. Return copies the translation with the HUD "Copied to Clipboard".

## Sub-features

- `translate-card` shows the Translate section for `salam necəsən in english`, with chips "Azerbaijani" and "English".
- `translate-apple` translates an installed pair, such as `hello in turkish`, with Apple Translation; the log line `translate.landed engine=apple` names the pair.
- `translate-ai` translates any other pair with the Translate model (`translate.landed engine=ai`).
- `translate-pending` reads "Translating…" until the outcome lands; Return on it shakes the panel.
- `translate-speak` reads the translation aloud (`translate.spoken language=<code>`); the speaker is hidden for an Azerbaijani target.
- `translate-hidden` shows no card for `in`, `hello in tu`, `find in files`, `5 km in miles`, `time in japan`, or text already in the target language (`hello there in english`).
- `translate-full-name` shows no card until the whole language name is typed: `hello in turki` and `hello world in java` have no Translate section in `ax panel`, and `hello in turkish` has it first and selected.

## How to get to it (user POV)

- Open the launcher with the hotkey and type a text, ` in `, and a language name.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- For the AI path: `scripts/verify/ai-stub.sh start --reply "Hello, how are you?"`, launch with `--env HELM_AI_BASE_URL=http://127.0.0.1:8765`, quit, add the stub provider as in [ai-chat.md](./ai-chat.md) (without `ai_default_model`; the Translate model defaults to the first HTTP provider's first model), and launch again.

- **Card.** `helmctl hotkey`, then `helmctl type 'salam necəsən in english'`. `ax panel` has `"sections":[["Translate"],…]`; `helm.translate.text`, `helm.translate.translation`, `helm.translate.source`, `helm.translate.target`, and `helm.translate.speak` carry the halves, the chips, and the speaker, and `helm.footer.primary` reads "Copy Translation".
- **Copy.** `helmctl key return`, then `helmctl pb get` reads the translation.
- **Speak.** `helmctl click` the center of `helm.translate.speak`, then read the log for `translate.spoken`.
- **Pending.** `ai-stub.sh start --reply x --delay-ms 60000 --chunks 1`, type a new query, and read "Translating…" in `helm.translate.translation`.

## Gotchas

- Check the guest's language packs first: the test VMs had none installed, so every pair there goes to the AI. `LanguageAvailability(preferredStrategy: .highFidelity)` lists 47 languages on a Mac with Apple Intelligence and 21 in the VMs. Prove the Apple path on `m1-desk`, whose packs are installed; its desktop test build refuses Copy Translation.
- `ai-stub.sh start --reply` mangles non-ASCII text on its way into the guest, so give the stub an ASCII reply.
- The cache keeps each outcome by text and target, so retype a query that already landed and its card shows at once, with no new request.
