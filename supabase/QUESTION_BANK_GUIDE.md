# Quiz Arena question-bank editorial standard

This document is the acceptance standard for every factual question added to the live bank. A question is not publishable merely because it appears in a quiz website, search result, generated answer, or social post.

## Source hierarchy

Prefer sources that directly own or measure the fact:

- Space and astronomy: NASA, ESA, IAU and observatories or mission teams responsible for the data.
- Earth science and geography: USGS, NOAA, national mapping agencies and official statistical offices.
- International indicators: World Bank, IMF, UN agencies and their original datasets.
- Health and biology: WHO, CDC, NIH, peer-reviewed journals and official research institutions.
- History: primary documents, national archives, official museums, university presses and carefully cited scholarly publications.
- Sports: FIFA, IOC, confederations, leagues and official competition records.
- Iran-specific facts: Iranian government statistical agencies, universities, museums and primary institutional records.

General encyclopedias can help discover a topic, but should not be the only evidence for a question when a primary source is available. Do not use Wikipedia, answer farms, anonymous blogs, social posts or unsourced quiz collections as publication evidence.

## Question acceptance checklist

Every item must pass all of these checks:

1. The prompt asks one clear, objectively answerable question.
2. The cited source directly supports the exact fact and the correct option.
3. The canonical HTTPS URL is stored, along with publisher, a short supporting excerpt and the check timestamp.
4. The fact is stable, or the prompt includes a clear date/period and the source is checked for that period.
5. Four distinct answer options exist and exactly one is correct.
6. Distractors are plausible but demonstrably wrong in the stated context.
7. The explanation states why the answer is correct and adds useful context without introducing unsupported claims.
8. Names, units, dates, transliterations and numeric precision match the source.
9. Ambiguous superlatives ("first", "largest", "oldest", "most") are excluded unless the source defines the scope and measurement.
10. Conflicting authoritative sources are resolved before publication. If the conflict cannot be resolved, reject or rewrite the question.

For important, contested or fast-changing claims, add a second independent authoritative source. Repeated copies of the same press release do not count as independent corroboration.

## Lifecycle

- `draft`: question is being authored; it is not eligible for matches.
- `review`: wording, answer, options and source evidence are being checked.
- `published`: the database publication guard has validated review metadata, explanation, four options, one correct answer and at least one active approved primary source.
- `retired`: no longer eligible for new matches.

Once a question has ever been published, its wording, explanation, options and attached evidence are immutable. Never edit the old row to correct a factual issue. Retire it and create a new record/version, preserving the history of completed matches.

## Automation and AI

Automation may suggest topics, draft wording, translate source material or identify candidate sources. It must not publish questions by itself. A source excerpt is evidence metadata, not a substitute for checking the complete source page. Every generated candidate must pass the same editorial checklist as manually written content.

## Initial bank

The first live batch contains 16 Persian questions on astronomy and spaceflight. The source pages are official NASA material:

- https://science.nasa.gov/solar-system/solar-system-facts/
- https://science.nasa.gov/earth/facts/
- https://www.nasa.gov/international-space-station/space-station-facts-and-figures/
- https://science.nasa.gov/moon/facts/
- https://science.nasa.gov/mars/facts/
- https://science.nasa.gov/jupiter/jupiter-facts/

The initial batch intentionally avoids current counts such as changing moon totals, rankings, live statistics and other facts that can become stale quickly.
