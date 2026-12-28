using System.Collections.Concurrent;

namespace MAO.WorldGen;

/// <summary>
/// Remembers results of a pure function for at most 2 * capacity keys (plus one per thread that is adding). When the young
/// half is full it becomes the old half and the previous old half is dropped, so memory stays bounded however far a player
/// walks. Two threads may compute the same key at once; both get equal values.
/// </summary>
internal sealed class BoundedCache<TKey, TValue>(int capacity, Func<TKey, TValue> compute) where TKey : notnull
{
    private readonly Lock _turn = new();
    private volatile ConcurrentDictionary<TKey, TValue> _young = new();
    private volatile ConcurrentDictionary<TKey, TValue> _old = new();
    private int _added;

    public int Count => _young.Count + _old.Count;

    public TValue Get(TKey key)
    {
        if (_young.TryGetValue(key, out var value)) return value;
        if (!_old.TryGetValue(key, out value)) value = compute(key);
        if (_young.TryAdd(key, value) && Interlocked.Increment(ref _added) >= capacity)
            lock (_turn)
                if (_added >= capacity)
                {
                    _old = _young;
                    _young = new();
                    _added = 0;
                }
        return value;
    }
}
