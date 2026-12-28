namespace MAO.WorldGen;

/// <summary>
/// An example of a hand-made place: a 64 m yard at the origin, the size of today's station. The relief is typed by hand: level
/// where the building stands, a low bank to the north and a dip to the west.
/// </summary>
public static class Station
{
    public static readonly Site Site = new("station-example/1", 0, 0, Radius: 32, Blend: 48, Relief:
    [
        1.6f, 1.9f, 2.2f, 2.3f, 2.1f, 1.8f, 1.5f,
        0.4f, 0.8f, 1.2f, 1.3f, 1.1f, 0.9f, 0.9f,
        -0.3f, 0.0f, 0.1f, 0.2f, 0.1f, 0.3f, 0.6f,
        -0.7f, -0.2f, 0.0f, 0.0f, 0.0f, 0.1f, 0.4f,
        -0.6f, -0.2f, 0.0f, 0.0f, 0.0f, 0.0f, 0.2f,
        -0.4f, -0.2f, -0.1f, 0.0f, 0.0f, 0.0f, 0.1f,
        -0.3f, -0.3f, -0.2f, -0.1f, -0.1f, 0.0f, 0.0f,
    ]);
}
