# Magic Graph (prototype design, documents only)

## תקציר בעברית

מסמכי תכנון להחלפת המתכון הקשיח (חמם + דחוף) בגרף טיפוסי אחד לפי D47, עם צמתי תנאי (`כאשר`, `השווה`)
ותזמון (`המתן`) על שעון פעימות, ותגובה בפעימה הבאה (D49). ההצעה כוללת: סוגי צמתים ופורטים עם יחידות, כללי קשתות,
אימות (מעגלים, אי־התאמת טיפוס, גודל חסום, גרסאות לא מוכרות), חיוב מאנה ויישום אטומי כמו במודל הנוכחי, סדר לפי סדר
הצמתים השמור (D81), וסריאליזציה בגרסאות ושמירה/טעינה (D76-D77). 20 תרחישי נייר הניתנים להרצה
(`contracts/spell-graph/SCENARIOS.json`) יהיו נתוני הקבלה של מימוש ה-C#. כל מה שהתוכנית משאירה פתוח (G01-G06) מסומן OPEN עם אפשרויות
והמלצה זמנית, לא כהחלטה. מחוץ להיקף: מתזמן למקורות מקבילים, עורך, מספרי איזון. הכול **מוצע**, לא מאושר.

## Files

| File | Content |
|---|---|
| [DESIGN.md](DESIGN.md) | node kinds, port types, edge rules, validation, beat semantics, mana/atomicity, JSON, snapshots, OPEN items, plan contradictions |
| [SCENARIOS.md](../../contracts/spell-graph/SCENARIOS.md) / [SCENARIOS.json](../../contracts/spell-graph/SCENARIOS.json) | 30 language-neutral executable paper scenarios |
| [IMPLEMENTATION-PLAN.md](IMPLEMENTATION-PLAN.md) | ordered C# steps, compatibility path, tests first, parallelism |

Status: **prototype implemented (2026-12-27), still a proposal, not an approved decision.** Steps 1-8 of
[IMPLEMENTATION-PLAN.md](IMPLEMENTATION-PLAN.md) are built in `core/MAO.Core` (`MAO.Core/Graph/`,
runner in `MAO.Core.Checks`). Executed locally with .NET SDK 10.0.405: **27/27 scenarios pass** against the C# code, 24/24 original
checks, 4480/4480 legacy `Cast` rows, 57/57 validator checks, 45/45 runtime/snapshot checks, 58/58 repeat/memory checks. GS01-GS20
are unchanged; GS21-GS27 (repeating wait and remembered cells, plan step 9) were added later and one of them, GS25, had a wrong
expectation that was fixed (the restore step must not carry rows; see the commit message). Temporary prototype choices (not product decisions): JSON only
in the checks project (no NuGet in `MAO.Core`), every OPEN item at its recommended temporary choice, OPEN-3 and OPEN-6 in isolated functions.
Since then an in-game editor model was added on top (`core/MAO.Core/Graph/GraphEditor.cs`, 52 checks, nothing in the graph rules changed). Still unverified: the CI run of the new steps, Windows, performance, and the rest of plan step 9 (typed amount ports, a restore that validates the rest of a graph after a dormant reason).
