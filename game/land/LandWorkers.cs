using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Threading;
using MAO.WorldGen;

namespace MAO.WorldLab;

/// <summary>One thing to make.</summary>
public readonly record struct LandJob(LandLayer Layer, ChunkRequest Request);

/// <summary>
/// A few threads that make pieces of land, most urgent first, but always a share of the picture too: on a slow machine the ground
/// under a fast player would otherwise take every thread, and they would leave the land that can be seen. Ask replaces the whole list of wishes: a job nobody wants any more is
/// dropped, and stopped if it is already running. Results wait in Done until the main thread takes them.
/// </summary>
public sealed class LandWorkers : IDisposable
{
    private readonly Func<LandJob, CancellationToken, object> _make;
    private readonly object _turn = new();
    private readonly List<Thread> _threads = [];
    private readonly Dictionary<LandJob, CancellationTokenSource> _running = [];
    /// <summary>One job in this many is for the picture while both kinds wait.</summary>
    private const int PictureShare = 3;
    private PriorityQueue<LandJob, float> _near = new(), _picture = new();
    private int _started;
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
        get { lock (_turn) return _near.Count + _picture.Count + _running.Count; }
    }

    /// <summary>These jobs and no others, the smallest urgency number first. Jobs that already run go on when they are still wanted.</summary>
    public void Ask(Dictionary<LandJob, float> wanted)
    {
        lock (_turn)
        {
            foreach (var waiting in new[] { _near, _picture })
                foreach (var (job, _) in waiting.UnorderedItems)
                    if (!wanted.ContainsKey(job)) Cancelled++;
            foreach (var (job, stop) in _running)
                if (!wanted.ContainsKey(job) && !stop.IsCancellationRequested)
                {
                    stop.Cancel();
                    Cancelled++;
                }
            _near = new PriorityQueue<LandJob, float>();
            _picture = new PriorityQueue<LandJob, float>();
            foreach (var (job, urgency) in wanted)
                if (!_running.TryGetValue(job, out var stop) || stop.IsCancellationRequested) (job.Layer == LandLayer.Picture ? _picture : _near).Enqueue(job, urgency);
            Monitor.PulseAll(_turn);
        }
    }

    private void Work()
    {
        while (true)
        {
            LandJob job = default;
            CancellationTokenSource stop;
            lock (_turn)
            {
                while (!_closed && !Take(out job)) Monitor.Wait(_turn);
                if (_closed) return;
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

    /// <summary>Takes the next job that may start: not one whose stopped run is still winding down.</summary>
    private bool Take(out LandJob job)
    {
        var (first, second) = _started % PictureShare == 0 ? (_picture, _near) : (_near, _picture);
        foreach (var waiting in new[] { first, second })
        {
            if (!waiting.TryPeek(out job, out _) || _running.ContainsKey(job)) continue;
            waiting.Dequeue();
            _started++;
            return true;
        }
        job = default;
        return false;
    }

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
