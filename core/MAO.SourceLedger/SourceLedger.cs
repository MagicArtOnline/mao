using System;
using System.Collections.Generic;
using System.Linq;

namespace MAO.SourceLedger;

public enum AllocationStatus
{
    NoRequest, Allocated, ExceedsRate, InsufficientRate, InsufficientEnergy
}

public enum SourceFate { Survives, LostBeforeApply, LostInCommittedBatch }

public sealed class Request
{
    public string ConnectionId { get; }
    public long Amount { get; }
    public Request(string connectionId, long amount) { ConnectionId = connectionId; Amount = amount; }
}

public sealed class Allocation
{
    public string ConnectionId { get; }
    public long Amount { get; }
    public AllocationStatus Status { get; }
    internal Allocation(string id, long amount, AllocationStatus status)
    { ConnectionId = id; Amount = amount; Status = status; }
}

public sealed class Batch
{
    public long Window { get; }
    public long Reserved { get; }
    public IReadOnlyList<Allocation> Rows { get; }
    internal int NextCursor { get; }
    internal Batch(long window, long reserved, List<Allocation> rows, int nextCursor)
    {
        Window = window; Reserved = reserved; Rows = rows.AsReadOnly(); NextCursor = nextCursor;
    }
}

public sealed class CommittedState
{
    public const int CurrentVersion = 1;
    public int Version { get; }
    public long Balance { get; }
    public long Rate { get; }
    public IReadOnlyList<string> Connections { get; }
    public int Cursor { get; }
    public long LastWindow { get; }
    public bool Alive { get; }

    public CommittedState(int version, long balance, long rate, IEnumerable<string> connections,
        int cursor, long lastWindow, bool alive)
    {
        Version = version; Balance = balance; Rate = rate;
        Connections = Array.AsReadOnly(connections.ToArray());
        Cursor = cursor; LastWindow = lastWindow; Alive = alive;
    }
}

public sealed class CommitResult
{
    public long Spent { get; }
    // This energy leaves the ledger; the world must resolve where it goes. It is not annihilated.
    public long RemainderToWorld { get; }
    internal CommitResult(long spent, long remainderToWorld)
    { Spent = spent; RemainderToWorld = remainderToWorld; }
}

/// <summary>Single-source, atomic-request experiment. World owns IDs/generations, the clock,
/// eligibility checks and resolution of transfer/destruction effects. Not thread-safe.</summary>
public sealed class Ledger
{
    private readonly List<string> _connections;
    private Batch? _pending;
    public long Balance { get; private set; }
    public long Rate { get; }
    public bool Alive { get; private set; }
    public int Cursor { get; private set; }
    public long LastWindow { get; private set; }
    public long Available => Balance - (_pending?.Reserved ?? 0);

    public Ledger(CommittedState state)
    {
        if (state.Version != CommittedState.CurrentVersion || state.Balance < 0 ||
            state.Rate < 0 || state.LastWindow < -1 || (!state.Alive && state.Balance != 0) ||
            state.Cursor < 0 || state.Cursor >= Math.Max(1, state.Connections.Count))
            throw new ArgumentException("Invalid or unsupported committed state.", nameof(state));
        _connections = state.Connections.ToList();
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var id in _connections)
            if (string.IsNullOrWhiteSpace(id) || !seen.Add(id))
                throw new ArgumentException("Invalid or duplicate connection ID.", nameof(state));
        Balance = state.Balance; Rate = state.Rate; Alive = state.Alive;
        Cursor = state.Cursor; LastWindow = state.LastWindow;
    }

    public void Register(string id)
    {
        RequireIdle();
        if (!Alive) throw new InvalidOperationException("Source no longer exists.");
        if (string.IsNullOrWhiteSpace(id) || _connections.Contains(id, StringComparer.Ordinal))
            throw new ArgumentException("Invalid or duplicate connection ID.", nameof(id));
        _connections.Add(id); // Preserve cursor; no reordering on name changes.
    }

    public Batch Begin(long window, IEnumerable<Request> requests)
    {
        RequireIdle();
        if (!Alive) throw new InvalidOperationException("Source no longer exists.");
        if (window < 0 || window <= LastWindow)
            throw new ArgumentOutOfRangeException(nameof(window), "Window must be new.");
        var lookup = new Dictionary<string, long>(StringComparer.Ordinal);
        var registered = new HashSet<string>(_connections, StringComparer.Ordinal);
        foreach (var request in requests)
        {
            if (request == null || string.IsNullOrWhiteSpace(request.ConnectionId) ||
                request.Amount <= 0 || !registered.Contains(request.ConnectionId) ||
                lookup.ContainsKey(request.ConnectionId))
                throw new ArgumentException("Invalid, unregistered or duplicate request.", nameof(requests));
            lookup.Add(request.ConnectionId, request.Amount);
        }

        long energyLeft = Balance, rateLeft = Rate;
        int next = Cursor, index = Cursor;
        var rows = new List<Allocation>(_connections.Count);
        for (int scanned = 0; scanned < _connections.Count; scanned++)
        {
            string id = _connections[index];
            int successor = index == _connections.Count - 1 ? 0 : index + 1;
            AllocationStatus status;
            if (!lookup.TryGetValue(id, out long amount)) status = AllocationStatus.NoRequest;
            else if (amount > Rate) status = AllocationStatus.ExceedsRate;
            else if (amount > rateLeft) status = AllocationStatus.InsufficientRate;
            else if (amount > energyLeft) status = AllocationStatus.InsufficientEnergy;
            else
            {
                status = AllocationStatus.Allocated;
                energyLeft -= amount; rateLeft -= amount; next = successor;
            }
            rows.Add(new Allocation(id, amount, status)); index = successor;
        }
        var batch = new Batch(window, Balance - energyLeft, rows, next);
        _pending = batch;
        return batch;
    }

    // accepted is the exact set of allocations that the world's shared-state validation accepts.
    // Failed dependencies are omitted. A canceled claim never debits, and this window never reruns.
    public CommitResult Commit(Batch batch, IEnumerable<string> accepted, SourceFate fate)
    {
        if (_pending == null || !ReferenceEquals(_pending, batch))
            throw new InvalidOperationException("Not the current reservation batch.");
        if (fate != SourceFate.Survives && fate != SourceFate.LostBeforeApply &&
            fate != SourceFate.LostInCommittedBatch)
            throw new ArgumentOutOfRangeException(nameof(fate));

        var allocated = batch.Rows.Where(row => row.Status == AllocationStatus.Allocated)
            .ToDictionary(row => row.ConnectionId, row => row.Amount, StringComparer.Ordinal);
        var seen = new HashSet<string>(StringComparer.Ordinal);
        long spent = 0;
        foreach (string id in accepted)
        {
            if (string.IsNullOrWhiteSpace(id) || !seen.Add(id) || !allocated.TryGetValue(id, out long amount))
                throw new ArgumentException("Commit must select distinct allocated connections.", nameof(accepted));
            spent += amount; // Bounded by Reserved, itself bounded by opening balance and rate.
        }
        if (fate == SourceFate.LostBeforeApply && spent != 0)
            throw new ArgumentException("A source lost before application cannot fund effects.", nameof(accepted));

        long remaining = Balance - spent;
        long remainderToWorld = fate == SourceFate.Survives ? 0 : remaining;
        Balance = remaining - remainderToWorld;
        Alive = fate == SourceFate.Survives;
        Cursor = batch.NextCursor; LastWindow = batch.Window; _pending = null;
        return new CommitResult(spent, remainderToWorld);
    }

    public CommittedState Snapshot()
    {
        RequireIdle(); // Only a committed boundary is a save point for this experiment.
        return new CommittedState(CommittedState.CurrentVersion, Balance, Rate, _connections, Cursor, LastWindow, Alive);
    }

    private void RequireIdle()
    {
        if (_pending != null) throw new InvalidOperationException("Finish the current window first.");
    }
}
