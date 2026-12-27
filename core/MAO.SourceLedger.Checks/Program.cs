using System.Text.Json;
using MAO.SourceLedger;

if (args.Length != 1) throw new ArgumentException("Provide scenario JSON path.");
using var doc = JsonDocument.Parse(File.ReadAllText(args[0]));
var root = doc.RootElement;
Equal("mao.source-queue-scenarios/1", root.GetProperty("format").GetString(), "format");
int cases = 0, windows = 0, negative = 0;
foreach (var scenario in root.GetProperty("cases").EnumerateArray())
{
    var initial = scenario.GetProperty("initial");
    var ledger = new Ledger(new CommittedState(1, Long(initial, "balance"), Long(initial, "rate"),
        Strings(initial, "connections"), Int(initial, "cursor"), Long(initial, "lastWindow"),
        initial.GetProperty("alive").GetBoolean()));
    string name = scenario.GetProperty("name").GetString()!;
    foreach (var step in scenario.GetProperty("windows").EnumerateArray())
    {
        if (step.TryGetProperty("restore", out var restore) && restore.GetBoolean())
            ledger = new Ledger(ledger.Snapshot());
        if (step.TryGetProperty("append", out var append))
            foreach (var id in append.EnumerateArray()) ledger.Register(id.GetString()!);
        var opening = ledger.Snapshot();
        var batch = ledger.Begin(Long(step, "id"), step.GetProperty("requests").EnumerateArray()
            .Select(row => new Request(row[0].GetString()!, row[1].GetInt64())));
        Equal(Long(step, "reserved"), batch.Reserved, name + ": reservation");
        Equal(opening.Balance, ledger.Balance, name + ": no debit before commit");
        Equal(opening.Balance - batch.Reserved, ledger.Available, name + ": availability");
        Equal(opening.Cursor, ledger.Cursor, name + ": staged cursor");
        Sequence(Strings(step, "order"), batch.Rows.Select(row => row.ConnectionId), name + ": order");
        Sequence(Strings(step, "results"), batch.Rows.Select(row => row.Status.ToString()), name + ": statuses");
        var fate = Enum.Parse<SourceFate>(step.GetProperty("fate").GetString()!);
        var result = ledger.Commit(batch, Strings(step, "accept"), fate);
        Equal(Long(step, "spent"), result.Spent, name + ": spent");
        Equal(Long(step, "remainderToWorld"), result.RemainderToWorld, name + ": world remainder");
        Equal(Long(step, "balance"), ledger.Balance, name + ": balance");
        Equal(Int(step, "cursor"), ledger.Cursor, name + ": cursor");
        Equal(Long(step, "id"), ledger.LastWindow, name + ": committed window");
        Equal(fate == SourceFate.Survives, ledger.Alive, name + ": alive");
        Equal(ledger.Balance, ledger.Available, name + ": released claims");
        Equal(opening.Balance, ledger.Balance + result.Spent + result.RemainderToWorld, name + ": conservation");
        windows++;
    }
    Console.WriteLine($"PASS {name}");
    cases++;
}

// Malformed calls must leave the committed state and any valid pending batch intact.
var l = new Ledger(new CommittedState(1, 10, 6, new[]{"A","B"}, 0, -1, true));
void Reject<T>(Action action) where T : Exception
{
    try { action(); }
    catch (T) { negative++; return; }
    throw new Exception("Expected " + typeof(T).Name);
}
Reject<ArgumentException>(() => l.Begin(0, new[]{new Request("A",2), new Request("A",2)}));
Reject<ArgumentException>(() => l.Begin(0, new[]{new Request("X",2)}));
Reject<ArgumentException>(() => l.Begin(0, new[]{new Request("A",0)}));
Reject<ArgumentException>(() => l.Begin(0, new[]{new Request("A",-1)}));
Reject<ArgumentOutOfRangeException>(() => l.Begin(-1, Array.Empty<Request>()));
Reject<ArgumentException>(() => l.Register("A"));
Equal(10L, l.Balance, "invalid requests don't debit");
Equal(-1L, l.LastWindow, "invalid requests don't advance");
var b = l.Begin(0, new[]{new Request("A",6),new Request("B",3)});
Reject<InvalidOperationException>(() => l.Snapshot());
Reject<InvalidOperationException>(() => l.Register("C"));
Reject<InvalidOperationException>(() => l.Begin(1, Array.Empty<Request>()));
Reject<ArgumentException>(() => l.Commit(b, new[]{"B"}, SourceFate.Survives));
Reject<ArgumentException>(() => l.Commit(b, new[]{"A","A"}, SourceFate.Survives));
Reject<ArgumentException>(() => l.Commit(b, new[]{"A"}, SourceFate.LostBeforeApply));
Reject<ArgumentOutOfRangeException>(() => l.Commit(b, Array.Empty<string>(), (SourceFate)99));
var other = new Ledger(new CommittedState(1,10,6,new[]{"A"},0,-1,true));
var foreign = other.Begin(0,new[]{new Request("A",6)});
Reject<InvalidOperationException>(() => l.Commit(foreign, new[]{"A"}, SourceFate.Survives));
Equal(4L, l.Available, "failed commits preserve pending reservation");
Equal(0, l.Cursor, "failed commits preserve cursor");
var first = l.Commit(b, new[]{"A"}, SourceFate.Survives);
Equal(6L, first.Spent, "commit after invalid calls");
Equal(1, l.Cursor, "cursor after commit");
Reject<InvalidOperationException>(() => l.Commit(b, new[]{"A"}, SourceFate.Survives));
Reject<ArgumentOutOfRangeException>(() => l.Begin(0, Array.Empty<Request>()));
var saved = l.Snapshot();
var restored = new Ledger(saved);
Reject<ArgumentOutOfRangeException>(() => restored.Begin(0, Array.Empty<Request>()));
l.Register("C");
Equal(2, saved.Connections.Count, "snapshot does not alias configuration");
var deadBatch = l.Begin(1, Array.Empty<Request>());
l.Commit(deadBatch, Array.Empty<string>(), SourceFate.LostBeforeApply);
Reject<InvalidOperationException>(() => l.Begin(2, Array.Empty<Request>()));
Reject<InvalidOperationException>(() => l.Register("D"));
Reject<ArgumentException>(() => new Ledger(new CommittedState(2,10,6,new[]{"A"},0,-1,true)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,-1,6,new[]{"A"},0,-1,true)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,1,-1,new[]{"A"},0,-1,true)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,1,6,new[]{"A"},1,-1,true)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,1,6,new[]{"A","A"},0,-1,true)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,1,6,new[]{"A"},0,-1,false)));
Reject<ArgumentException>(() => new Ledger(new CommittedState(1,1,6,new[]{"A"},0,-2,true)));
Console.WriteLine($"PASS {cases} scenarios, {windows} windows, {negative} rejection checks");

static long Long(JsonElement e, string key) => e.GetProperty(key).GetInt64();
static int Int(JsonElement e, string key) => e.GetProperty(key).GetInt32();
static string[] Strings(JsonElement e, string key) => e.GetProperty(key).EnumerateArray()
    .Select(item => item.GetString()!).ToArray();
static void Equal<T>(T expected, T actual, string context)
{
    if (!EqualityComparer<T>.Default.Equals(expected, actual))
        throw new Exception($"{context}: expected {expected}; got {actual}");
}
static void Sequence(IEnumerable<string> expected, IEnumerable<string> actual, string context)
{
    if (!expected.SequenceEqual(actual, StringComparer.Ordinal))
        throw new Exception($"{context}: expected [{string.Join(",",expected)}]; got [{string.Join(",",actual)}]");
}
