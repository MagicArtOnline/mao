using System;
using System.Collections.Generic;
using MAO.SourceLedger;

namespace MAO.Core;

/// <summary>
/// MAO.SourceLedger behind <see cref="IManaSource"/> (#36, #47; docs/magic-graph/SOURCE-SEAM.md). A thin adapter: the ledger keeps
/// its own semantics (D143 single pass, per-window rate, cursor after the last allocation, remainder to the world) and this class
/// only maps the model's world onto it.
/// <list type="bullet">
/// <item>Units: one mana unit is one ledger unit; the balance is a whole number of the model's integer mana.</item>
/// <item>Connections: "world" for stand-alone debits, then "i{instance}:{node}" for every heat or push node, in the order the
/// instances were cast and then in node order. The ledger has no disconnection, so an id stays registered after its instance ends.</item>
/// <item>Windows: window = beat times <see cref="Tunables.SourceWindowsPerBeat"/> plus a sequence. The boundary application is the first
/// of its beat; each cast evaluated in that beat is a further application. A boundary with no claim opens no window.</item>
/// <item>Rate: the budget of a boundary is shared by all its applications. A later application of the same beat runs on a ledger copy whose rate
/// is the full rate less what earlier applications reserved, then the committed state is carried back (only public ledger calls).</item>
/// </list>
/// </summary>
internal sealed class LedgerManaSource : IManaSource
{
    public const string World = "world";

    private readonly long _stride = Tunables.SourceWindowsPerBeat;
    private readonly int _rate;
    private Ledger _ledger;
    private readonly List<string> _connections;
    private readonly HashSet<string> _known;
    private long _released;
    private int _usedBeat;
    private long _usedRate;

    public LedgerManaSource(int rate, int balance)
        : this(rate, balance, new List<string> { World }, 0, -1, true, 0, -1, 0) { }

    private LedgerManaSource(int rate, int balance, List<string> connections, int cursor, long lastWindow, bool alive,
        long released, int usedBeat, long usedRate)
    {
        _rate = rate;
        _connections = connections;
        _known = new HashSet<string>(connections, StringComparer.Ordinal);
        _ledger = new Ledger(new CommittedState(CommittedState.CurrentVersion, balance, rate, connections, cursor, lastWindow, alive));
        _released = released; _usedBeat = usedBeat; _usedRate = usedRate;
    }

    public int Available => (int)_ledger.Balance;
    public bool Batched => true;
    public bool Alive => _ledger.Alive;
    public long Released => _released;

    public static string ConsumerId(int instance, string node) => "i" + instance.ToString(System.Globalization.CultureInfo.InvariantCulture) + ":" + node;

    /// <summary>Heat and push nodes of a graph in node-array order: the configuration order that decides who is served first (D143, DESIGN 8.3).</summary>
    public static List<string> ConsumersOf(int instance, SpellGraph graph)
    {
        var list = new List<string>();
        foreach (var n in graph.Nodes ?? (IReadOnlyList<GraphNode?>)Array.Empty<GraphNode?>())
        {
            if (n?.Id is null || n.Kind is null) continue;
            NodeRegistry.SplitKind(n.Kind, out var name, out _);
            if (name == "heat" || name == "push") list.Add(ConsumerId(instance, n.Id));
        }
        return list;
    }

    public bool CanRegister(int count) => !_ledger.Alive || _connections.Count + count <= Tunables.MaxSourceConnections;

    public void Register(IReadOnlyList<string> consumers)
    {
        if (!_ledger.Alive) return; // no source, nothing to be served by
        foreach (var id in consumers)
        {
            _ledger.Register(id);
            _connections.Add(id);
            _known.Add(id);
        }
    }

    private long WindowFor(int beat) => Math.Max(_ledger.LastWindow + 1, beat * _stride);
    public bool CanReserve(int beat) => !_ledger.Alive || WindowFor(beat) < (beat + 1L) * _stride;

    public bool TryDebit(int amount, int beat)
    {
        if (amount <= 0 || !_ledger.Alive || !CanReserve(beat)) return false;
        var batch = Reserve(beat, new[] { new SourceClaim(World, amount) });
        var granted = batch.Grants.Count == 1 && batch.Grants[0].Status == GrantStatus.Granted;
        Commit(batch, granted ? new[] { World } : Array.Empty<string>(), SourceLoss.None);
        return granted;
    }

    /// <summary>The ledger itself has no refill, so the committed state is carried onto a ledger with the larger balance, as a changed rate is.
    /// What this beat has already reserved of the rate stays used.</summary>
    public void Credit(int amount)
    {
        if (!_ledger.Alive) throw new InvalidOperationException("A source that no longer exists takes nothing in.");
        _ledger = Rebuild(_ledger, _rate, amount);
    }

    public void Restore(int balance) => throw new InvalidOperationException("A ledger-backed source is restored whole, never by balance.");

    private sealed class Held
    {
        public Ledger Work = null!;
        public Batch? Batch;
        public long Used;
    }

    public SourceBatch Reserve(int beat, IReadOnlyList<SourceClaim> claims)
    {
        if (!_ledger.Alive)
        {
            var lost = new List<SourceGrant>(claims.Count);
            foreach (var c in claims) lost.Add(new SourceGrant(c.Consumer, c.Amount, GrantStatus.SourceLost));
            return new SourceBatch(beat, lost, null);
        }
        var used = _usedBeat == beat ? _usedRate : 0;
        var work = used == 0 ? _ledger : Rebuild(_ledger, Math.Max(0, _rate - used));
        var requests = new List<Request>(claims.Count);
        var unknown = new HashSet<string>(StringComparer.Ordinal);
        foreach (var c in claims)
            if (_known.Contains(c.Consumer)) requests.Add(new Request(c.Consumer, c.Amount)); else unknown.Add(c.Consumer);
        var batch = work.Begin(WindowFor(beat), requests);
        var grants = new List<SourceGrant>(claims.Count);
        foreach (var row in batch.Rows)
        {
            if (row.Status == AllocationStatus.NoRequest) continue;
            grants.Add(new SourceGrant(row.ConnectionId, (int)row.Amount, Map(row.Status)));
        }
        foreach (var c in claims) if (unknown.Contains(c.Consumer)) grants.Add(new SourceGrant(c.Consumer, c.Amount, GrantStatus.SourceLost));
        return new SourceBatch(beat, grants, new Held { Work = work, Batch = batch, Used = used });
    }

    private static GrantStatus Map(AllocationStatus s) => s switch
    {
        AllocationStatus.Allocated => GrantStatus.Granted,
        AllocationStatus.InsufficientEnergy => GrantStatus.NoEnergy,
        _ => GrantStatus.RateLimited // ExceedsRate and InsufficientRate: the boundary's budget, not the balance
    };

    public void Commit(SourceBatch batch, IReadOnlyList<string> accepted, SourceLoss loss)
    {
        if (batch.State is not Held held)
        {
            // A source that no longer exists has nothing to commit; the loss verdict changes nothing more.
            if (accepted.Count != 0) throw new InvalidOperationException("Nothing can be accepted from a source that no longer exists.");
            return;
        }
        var fate = loss switch
        {
            SourceLoss.BeforeApply => SourceFate.LostBeforeApply,
            SourceLoss.InBatch => SourceFate.LostInCommittedBatch,
            _ => SourceFate.Survives
        };
        var result = held.Work.Commit(held.Batch!, accepted, fate);
        if (!ReferenceEquals(held.Work, _ledger))
            _ledger = Rebuild(held.Work, _rate); // carry the committed state back onto the full-rate ledger
        _released += result.RemainderToWorld;
        _usedBeat = batch.Beat;
        _usedRate = held.Used + held.Batch!.Reserved;
    }

    private Ledger Rebuild(Ledger from, long rate, long credit = 0) =>
        new(new CommittedState(CommittedState.CurrentVersion, from.Balance + credit, rate, _connections, from.Cursor, from.LastWindow, from.Alive));

    public SourceSnapshot? Describe() =>
        new SourceSnapshot(_connections, _ledger.Cursor, _ledger.LastWindow, _ledger.Alive, _released, _usedBeat, _usedRate);

    /// <summary>
    /// Build the source a snapshot describes, or null when it is not consistent with the rest of the snapshot. Nothing live is touched.
    /// A snapshot without a source block (version 1 to 3) maps onto a fresh ledger holding the saved balance, with the connections of the
    /// saved instances in order and the cursor at the start (#36: an old save maps to the single pool).
    /// </summary>
    internal static LedgerManaSource? TryRestore(int rate, int balance, SourceSnapshot? src, IReadOnlyList<GraphInstance> saved, int beat, int nextInstanceId)
    {
        try
        {
            var groups = new List<(int Instance, List<string> Consumers)>();
            foreach (var inst in saved)
                groups.Add((inst.Id, ConsumersOf(inst.Id, inst.Graph)));
            groups.Sort((a, b) => a.Instance.CompareTo(b.Instance));
            if (src is null)
            {
                var conns = new List<string> { World };
                foreach (var g in groups) conns.AddRange(g.Consumers);
                if (conns.Count > Tunables.MaxSourceConnections || new HashSet<string>(conns, StringComparer.Ordinal).Count != conns.Count) return null;
                return new LedgerManaSource(rate, balance, conns, 0, -1, true, 0, -1, 0);
            }
            var list = new List<string>(src.Connections);
            if (list.Count < 1 || list.Count > Tunables.MaxSourceConnections || list[0] != World) return null;
            if (src.Cursor < 0 || src.Cursor >= list.Count) return null;
            if (src.LastWindow < -1 || (src.LastWindow >= 0 && src.LastWindow / Tunables.SourceWindowsPerBeat > beat)) return null;
            if (src.Released < 0 || (src.Alive && src.Released != 0) || (!src.Alive && balance != 0)) return null;
            if (src.UsedBeat < -1 || src.UsedBeat > beat || src.UsedRate < 0 || src.UsedRate > rate || (src.UsedBeat == -1 && src.UsedRate != 0)) return null;
            // Registered ids: unique, shaped like ours, grouped by instance in ascending order, instance below the next id.
            var seen = new HashSet<string>(StringComparer.Ordinal) { World };
            var bySavedInstance = new Dictionary<int, List<string>>();
            var last = 0;
            for (var i = 1; i < list.Count; i++)
            {
                var id = list[i];
                if (!TryParse(id, out var inst, out var node) || inst < last || inst >= nextInstanceId || !seen.Add(id)) return null;
                if (node.Length == 0 || node.Length > GraphLimits.MaxIdLength) return null;
                last = inst;
                if (!bySavedInstance.TryGetValue(inst, out var l)) bySavedInstance[inst] = l = new List<string>();
                l.Add(id);
            }
            if (src.Alive)
            {
                // A living source registered every consumer of every saved instance, in node order, and nothing of theirs is missing.
                foreach (var g in groups)
                {
                    var have = bySavedInstance.TryGetValue(g.Instance, out var l) ? l : new List<string>();
                    if (!SameSequence(have, g.Consumers)) return null;
                }
            }
            return new LedgerManaSource(rate, balance, list, src.Cursor, src.LastWindow, src.Alive, src.Released, src.UsedBeat, src.UsedRate);
        }
        catch (ArgumentException) { return null; }
    }

    private static bool SameSequence(List<string> a, List<string> b)
    {
        if (a.Count != b.Count) return false;
        for (var i = 0; i < a.Count; i++) if (a[i] != b[i]) return false;
        return true;
    }

    private static bool TryParse(string id, out int instance, out string node)
    {
        instance = 0; node = "";
        if (id.Length < 4 || id[0] != 'i') return false;
        var colon = id.IndexOf(':');
        if (colon < 2) return false;
        var digits = id.Substring(1, colon - 1);
        if (digits[0] == '0' || !int.TryParse(digits, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out instance) || instance < 1) return false;
        node = id.Substring(colon + 1);
        return true;
    }
}
