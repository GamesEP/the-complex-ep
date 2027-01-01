# Localization

Every sentence a player reads is in `src/shared/core/Strings/es.luau` (Spanish, the source) and
`Strings/en.luau` (English), under the same id. [`Text`](../src/shared/core/Text.luau) is the one
lookup. Which languages there are, and what is a proper name, is design:
[technical.md](../plans/gdd/technical.md#idiomas).

## Adding a string

1. Add the key to `Strings/es.luau` and to `Strings/en.luau`, in the same section. Keep the English
   close to the length of the Spanish: the screens are laid out for it.
2. Read it with `Text.t("hub.squad.leave")`, or `Text.t("result.kills", { n = kills })` when it takes
   arguments.
3. `make test ONLY=text`.

**A new ability, enemy, card, feat, node, protocol or room has its texts named after its own id**:
`ability.<id>.name`, `feat.<id>.ask`, `node.<id>.effect`. `Config` holds no words. The suite lists what
every kind of def needs (`families` in `scripts/lib/text-suite.luau`), so a def without its text fails there.

A key says where the text is or what it is about, never what it says: `result.leave`, not
`result.backToLobby`.

## The lookup

| | |
|---|---|
| `Text.t(key, args?)` | The text in this player's language |
| `Text.msg(key, args?)` | The same, not written yet: `{ key, args }`, which a remote or an attribute can carry |
| `Text.render(message)` | Writes one that arrived; `""` for anything that is not one |
| `Text.number(value, decimals?)` | `2.000` and `1,6` in Spanish, `2,000` and `1.6` in English |
| `Text.upper(text)` | Capitals, accents included: `string.upper` leaves `ó` as it is |
| `Text.has(key)` | For an id that may have no text |

- **Arguments are `{name}`.** A number is written the way the language writes it. An argument can be
  another `Text.msg`, which is looked up in the same language. A player's name goes in as it is.
- **A plural is `{ one = …, other = … }`**, picked by the argument called `n`.
- **A number that comes from `Config` stays there** and goes in as an argument, so a balance change
  never edits a text.
- **A missing key** is reported once through `Diagnostics` (`ui/missing-text`) and drawn as the Spanish,
  or as the key. In `make test` it is an error.

## Which language

`Bootstrap.client` calls `Text.setLocale(Player.LocaleId)` **before it requires the place**, because many
modules read their words while they load. The language does not change after that. A locale that starts
with `es` reads Spanish and every other one reads English.

Roblox's own text matching is off (`AutoLocalize = false`) on every ScreenGui from `UI.mount`, on the
curtain, on the billboards built in code and on the prompts. The text is already translated, and a second
pass could change it.

## The server sends an id

The server serves players of both languages at once, so it never writes a sentence. It sends
`Text.msg("party.invite.sent", { name = … })` through a remote, and the client renders it.
`World.ProtocolNotice` is an attribute, which cannot hold a table, so it carries the message as JSON.
`BossName` and `RoomName` are ids, and the client looks up the name.

`Text.t`, `Text.number` and `Text.render` do not appear under `src/server/`; the suite fails if they do.
The reason Roblox gives for a failed teleport is passed on as it comes: it is Roblox's sentence, not ours.

## The two exceptions

- **The curtain** (`src/first/Curtain.luau`) has its own few words in both languages. It is drawn before
  ReplicatedStorage has arrived, so the tables are not there to read. Its colours and fonts come from
  `src/first/Tokens.luau` for the same reason.
- **Text in a place file** is replaced when the client meets it. Today that is only the Lobby's prompts:
  `HubZones` writes `prompt.<stand>.action` and `.object` over what Studio saved. No sign or label in
  `places/`, `assets/kits/` or `assets/models/` has words.

The DevPanel, the build stamp, logs and telemetry are for the team and are not translated.

## What the suite checks

`make test ONLY=text` fails on:

- a key in one language only, or whose `{arguments}` differ between the two;
- an id in `Config` without its texts, or a text for an id that is gone;
- a key nothing in `src/` reads;
- a literal in a field that is drawn (`Text`, `title`, `label`, `reason`…), and any literal with an accent
  or with words in capitals;
- a sentence written on the server.

It cannot see a plain English or lower-case literal passed as a bare function argument, or whether a text
fits. That needs both languages on a screen at 667×375.
