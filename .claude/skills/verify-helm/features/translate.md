# Translate

Typing `<text> in <language>` in root search shows a 124-high Translate card above Results: the text and its detected language chip on the left, an arrow, and the translation with the target language chip on the right. Return copies the translation with the HUD "Copied to Clipboard".

## Sub-features

- `translate-card` shows the Translate section for `salam necəsən in english`, with chips "Azerbaijani" and "English".
- `translate-apple` translates an installed pair, such as `hello in turkish`, with Apple Translation; the log line `translate.landed engine=apple` names the pair.
- `translate-ai` translates any other pair with the Translate model (`translate.landed engine=ai`).
- `translate-pending` reads "Translating…" until the outcome lands; Return on it shakes the panel.
- `translate-hidden` shows no card for `in`, `hello in tu`, `find in files`, `5 km in miles`, `time in japan`, or text already in the target language (`hello there in english`).
- `translate-source` lets the user correct the source: a click on `helm.translate.source` (an AXButton), or ⌘K and Change Source Language, opens the action panel on every language but the target's, the detected one titled "<name> (Detected)". Typing filters by name or code (`aze`, `az`); Return translates again from that source, logs `translate.source picked=<code>`, and the chip shows it at once. Editing the text goes back to detection.
- `translate-full-name` shows no card until the whole language name is typed: `hello in turki` and `hello world in java` have no Translate section in `ax panel`, and `hello in turkish` has it first and selected.

## How to get to it (user POV)

- Open the launcher with the hotkey and type a text, ` in `, and a language name.

## Driving it with helmctl

Preconditions:

- The baseline in [index.md](./index.md) holds.
- For the AI path: `scripts/verify/ai-stub.sh start --reply "Hello, how are you?"`, launch with `--env HELM_AI_BASE_URL=http://127.0.0.1:8765`, quit, add the stub provider as in [ai-chat.md](./ai-chat.md) (without `ai_default_model`; the Translate model defaults to the first HTTP provider's first model), and launch again.

- **Card.** `helmctl hotkey`, then `helmctl type 'salam necəsən in english'`. `ax panel` has `"sections":[["Translate"],…]`; `helm.translate.text`, `helm.translate.translation`, `helm.translate.source`, and `helm.translate.target` carry the halves and the chips, and `helm.footer.primary` reads "Copy Translation".
- **Copy.** `helmctl key return`, then `helmctl pb get` reads the translation.
- **Pending.** `ai-stub.sh start --reply x --delay-ms 60000 --chunks 1`, type a new query, and read "Translating…" in `helm.translate.translation`.

## Gotchas

- Check the guest's language packs first: the test VMs had none installed, so every pair there goes to the AI. `LanguageAvailability(preferredStrategy: .highFidelity)` lists 47 languages on a Mac with Apple Intelligence and 21 in the VMs. Prove the Apple path on `m1-desk`, whose packs are installed; its desktop test build refuses Copy Translation.
- `ai-stub.sh start --reply` mangles non-ASCII text on its way into the guest, so give the stub an ASCII reply.
- Detection leans toward the guest's Language & Region list (`defaults read -g AppleLanguages`) only for mixed text the recognizer is unsure of, where a word reads as one of those languages: with `en-US` listed, `turkish salam` reads as English, while a lone `salam` stays Indonesian. A lean that lands on the target is dropped, so `salam in english` still shows a card.
- Picking the detected language clears the pick and shows the cached translation with no new request. The pick holds while the target is retyped (`salam in turk…`), and a card with other text drops it.
- The cache keeps each outcome by text, target, and picked source, so retype a query that already landed and its card shows at once, with no new request.
