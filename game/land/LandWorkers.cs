using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Threading;
using MAO.WorldGen;

namespace MAO.WorldLab;

/// <summary>One thing to make.</summary>
public readonly record struct LandJob(LandLayer Layer, ChunkRequest Request);

/// <summary>
/// A few threads that make pieces of land, most urgent first. Ask replaces the whole list of wishes: a job nobody wants any more is
/// dropped, and stopped if it is already running. Results wait in Done until the main thread takes them.
/// </summary>
public sealed class LandWorkers : IDisposable
{
    private readonly Func<LandJob, CancellationToken, object> _make;
    private readonly object _turn = new();
    private readonly List<Thread> _threads = [];
    private readonly Dictionary<LandJob, CancellationTokenSource> _running = [];
    private PriorityQueue<LandJob, float> _waiting = new();
    private bool _closed;

    public ConcurrentQueue<(LandJob Job, object Result)> Done { get; } = new();
    /// <summary>Jobs that were dropped before they were finished, running ones included.</summary>
    public int Cancelled { get; private set; }
    /// <summary>Processor time and number of finished jobs, for the report.</summary>
    public double BusyMilliseconds { get; private set; }
    public int Finished { get; private set; }
    /// <summary>The first unexpected failure of a job; the stream shows it once instead of leaving a silent gap.</summary>
    public Exception? Failure { get; private set; }

    public LandWorkers(int threads, Func<LandJob, CancellationToken, object> make)
    {
        _make = make;
        for (var i = 0; i < threads; i++)
        {
            var thread = new Thread(Work) { IsBackground = true, Name = $"land {i}", Priority = ThreadPriority.BelowNormal };
            _threads.Add(thread);
            thread.Start();
        }
    }

    public int Count => _threads.Count;

    /// <summary>Waiting and running jobs.</summary>
    public int Pending
    {
        get { lock (_turn) return _waiting.Count + _running.Count; }
    }

    /// <summary>These jobs and no others, the smallest urgency number first. Jobs that already run go on when they are still wanted.</summary>
    public void Ask(Dictionary<LandJob, float> wanted)
    {
        lock (_turn)
        {
            foreach (var (job, _) in _waiting.UnorderedItems)
                if (!wanted.ContainsKey(job)) Cancelled++;
            foreach (var (job, stop) in _running)
                if (!wanted.ContainsKey(job) && !stop.IsCancellationRequested)
                {
                    stop.Cancel();
                    Cancelled++;
                }
            _waiting = new PriorityQueue<LandJob, float>(wanted.Count);
            foreach (var (job, urgency) in wanted)
                if (!_running.TryGetValue(job, out var stop) || stop.IsCancellationRequested) _waiting.Enqueue(job, urgency);
            Monitor.PulseAll(_turn);
        }
    }

    private void Work()
    {
        while (true)
        {
            LandJob job;
            CancellationTokenSource stop;
            lock (_turn)
            {
                while (!_closed && !Next(out job)) Monitor.Wait(_turn);
                if (_closed) return;
                job = _waiting.Dequeue();
                stop = new CancellationTokenSource();
                _running.Add(job, stop);
            }
            var started = Environment.TickCount64;
            try
            {
                var result = _make(job, stop.Token);
                lock (_turn)
                    if (!stop.IsCancellationRequested)
                    {
                        Done.Enqueue((job, result));
                        Finished++;
                        BusyMilliseconds += Environment.TickCount64 - started;
                    }
            }
            catch (OperationCanceledException) { }
            catch (Exception e)
            {
                lock (_turn) Failure ??= e;
            }
            lock (_turn)
            {
                _running.Remove(job);
                stop.Dispose();
                Monitor.PulseAll(_turn);
            }
        }
    }

    /// <summary>True when the first waiting job may start: not while a stopped run of the same job is still winding down.</summary>
    private bool Next(out LandJob job) => _waiting.TryPeek(out job, out _) && !_running.ContainsKey(job);

    public void Dispose()
    {
        lock (_turn)
        {
            _closed = true;
            foreach (var stop in _running.Values) stop.Cancel();
            Monitor.PulseAll(_turn);
        }
        foreach (var thread in _threads) thread.Join();
    }
}
