# Quiz Arena — Question Bank Roadmap (1,000)

## Editorial and publication policy

- Target: 1,000 factually reliable, source-backed questions across 13 categories.
- Every question must have four options and exactly one correct answer.
- Each question must have at least one source record with a direct URL, a short supporting excerpt, and `checked_at`.
- New imports remain `draft`. They must not enter ranked matchmaking until human editorial review and publication.
- Prefer scholarly reference works, university presses, peer-reviewed research, primary documents, museums, and national archives. Do not use quiz sites, blogs, or Wikipedia as primary evidence.
- Use approximate dates where chronology is disputed; explain uncertainty instead of forcing false precision.

## Category targets and current database counts

Counts below were read from Supabase after batch 10, on 2026-12-12.

| Category | Target | Current | Remaining |
|---|---:|---:|---:|
| Ancient Iranian history | 250 | 119 | 131 |
| Iranian history after Islam and modern era | 120 | 0 | 120 |
| World history | 80 | 0 | 80 |
| World War I | 100 | 4 | 96 |
| World War II | 150 | 4 | 146 |
| History of industry and industrial revolution | 80 | 6 | 74 |
| History of science and technology | 70 | 5 | 65 |
| Knowledge and space | 40 | 16 | 24 |
| Geography | 25 | 0 | 25 |
| Economics | 15 | 0 | 15 |
| Politics and government | 20 | 0 | 20 |
| Arts and literature | 25 | 0 | 25 |
| Sports | 25 | 0 | 25 |
| **Total** | **1,000** | **154** | **846** |

## Current database status

- Total questions: **154**
- Published: **16**
- Draft: **138**
- Source evidence records: **159**
- Malformed option sets (not exactly four options or not exactly one correct answer): **0**
- Completion: **15.4%**

## Batch history

| Batch | Subject | Questions | Migration |
|---|---|---:|---|
| 01 | Initial history and industry seed | 21 | `20261212022907` / `expand_history_and_industry_question_bank` |
| 02 | Sourced history and industry | 14 | `20261212023146` / `add_sourced_history_industry_batch_02` |
| 03 | Elam, Medes and early ancient Iran | 14 | `20261212023318` / `add_ancient_iran_elam_medes_batch_03` |
| 04 | Achaemenid Empire | 15 | `20261212023424` / `add_achaemenid_empire_batch_04` |
| 05 | Greco-Persian Wars | 12 | `20261212023525` / `add_greco_persian_wars_and_sources_batch_05` |
| 06 | Alexander and the Achaemenid conquest | 12 | `20261212023637` / `add_alexander_achaemenid_conquest_batch_06` |
| 07 | Iranian resistance and early Seleucids | 12 | `20261212023818` / `add_iranian_resistance_and_early_seleucids_batch_07` |
| 08 | Arsacid origins and Parthian expansion | 12 | `20261212024005` / `add_arsacid_origins_and_parthian_expansion_batch_08` |
| 09 | Parthian imperial peak, Mithridates I and II | 13 | `20261212024229` / `add_parthian_imperial_peak_mithridates_ii_batch_09` |
| 10 | Parthian military system, Surena and the Battle of Carrhae | 13 | `20261212024503` / `add_parthian_military_and_carrhae_batch_10` |

*Batch 01 and batch 02 are historical import labels; use the live Supabase migration history as the source of truth for exact applied versions.*

## Batch 09 scope

- Mithridates I's conquest of Media and conflict with Demetrius II.
- Antiochus VII's temporary recovery of Babylonia and Media, the revolt of Seleucid garrison towns, and the Parthian victory.
- Mithridates II's vassal kingdoms in northern Mesopotamia and Armenian policy.
- The title King of Kings, Chinese diplomatic contact and the trade route later called the Silk Road.
- The Euphrates meeting with Rome and the influence of major Parthian noble families.
- Arsacid silver coinage.

Primary reference pages used for batch 09:
- Encyclopaedia Iranica, [ARSACIDS ii. The Arsacid dynasty](https://www.iranicaonline.org/articles/arsacids-ii/)
- Encyclopaedia Iranica, [ARSACIDS iii. Arsacid Coinage](https://www.iranicaonline.org/articles/arsacids-iii/)

## Batch 10 scope

- Decentralized Parthian military mobilization and the absence of a standing army.
- Cavalry as the principal mobile force; mounted archers, cataphracts, feigned retreat, and the Parthian shot.
- The Battle of Carrhae in 53 BCE, Surena's command, and camel-borne arrow logistics.
- Orodes II's Armenian front, the Suren family's hereditary coronation role, Surena's execution, and the strategic consequences of Carrhae.

Primary reference pages used for batch 10:
- Encyclopaedia Iranica, [ARMY i. Pre-Islamic Iran](https://www.iranicaonline.org/articles/army-i/)
- Encyclopaedia Iranica, [CARRHAE](https://www.iranicaonline.org/articles/carrhae-harran-town-in-mesopotamia-where-in-may-53-b/)
- Encyclopaedia Iranica, [CORONATION](https://www.iranicaonline.org/articles/coronation-pers/)

## Next planned work

Continue with the later Roman-Parthian wars, especially Mark Antony's eastern campaign, the Armenian question, and the diplomacy and military operations of the late first century BCE. Keep every question source-verified and in draft until human review. In parallel, start filling underrepresented categories, especially World War I, World War II, post-Islamic Iranian history, and world history.


## Published question revision workflow

Migration `20261212024720` / `allow_admin_question_revisions` adds administrator-only versioned editing for published questions.

- Editing a published question creates a new published version after validating four non-empty options, exactly one correct answer, an explanation of at least 20 characters, and an active primary evidence source.
- The previous published row is retired but remains immutable. Existing match and async-challenge references continue pointing to the exact original question version.
- Private revision history stores before/after snapshots, the editor account, version number, and timestamp. It is not exposed to regular players.
- The admin editor now offers a dedicated action for published questions and explains that a new version will be published while the old version is retained.
