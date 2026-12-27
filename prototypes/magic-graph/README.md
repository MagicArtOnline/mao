# Magic Graph (prototype design, documents only)

## תקציר בעברית

מסמכי תכנון בלבד (אין קוד) להחלפת המתכון הקשיח (חמם + דחוף) בגרף טיפוסי אחד לפי D47, עם צמתי תנאי (`כאשר`, `השווה`)
ותזמון (`המתן`) על שעון פעימות, ותגובה בפעימה הבאה (D49). ההצעה כוללת: סוגי צמתים ופורטים עם יחידות, כללי קשתות,
אימות (מעגלים, אי־התאמת טיפוס, גודל חסום, גרסאות לא מוכרות), חיוב מאנה ויישום אטומי כמו במודל הנוכחי, סדר לפי סדר
הצמתים השמור (D81), וסריאליזציה בגרסאות ושמירה/טעינה (D76-D77). 20 תרחישי נייר הניתנים להרצה
(`SCENARIOS.json`) יהיו נתוני הקבלה של מימוש ה-C#. כל מה שהתוכנית משאירה פתוח (G01-G06) מסומן OPEN עם אפשרויות
והמלצה זמנית, לא כהחלטה. מחוץ להיקף: מתזמן למקורות מקבילים, עורך, מספרי איזון. הכול **מוצע**, לא מאושר.

## Files

| File | Content |
|---|---|
| [DESIGN.md](DESIGN.md) | node kinds, port types, edge rules, validation, beat semantics, mana/atomicity, JSON, snapshots, OPEN items, plan contradictions |
| [SCENARIOS.md](SCENARIOS.md) / [SCENARIOS.json](SCENARIOS.json) | 20 language-neutral executable paper scenarios |
| [IMPLEMENTATION-PLAN.md](IMPLEMENTATION-PLAN.md) | ordered C# steps, compatibility path, tests first, parallelism |

Status: proposal. No prototype code was changed; no decision was recorded; no results were run on a real implementation.
