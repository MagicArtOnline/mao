using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>What a garment part is made of when it reaches the cloth material.</summary>
public enum Slot { Underwear, Shirt, Trousers, Coat, Boots, Belt, Sole, Button }

/// <summary>
/// A finished garment: its surface, the skin it lets the body leave out (its mask), and the skin that must not be seen
/// while it is worn (what the check looks for; a little larger than the mask). Both are places on the average body.
/// </summary>
public sealed record Garment(Slot Slot, MeshPart Surface, Func<Vector3, bool> Hides, Func<Vector3, bool> Covers);

/// <summary>Makes the clothes for one shaped body. Everything that fits clothes sits behind this, so the way it is done can change.</summary>
public interface IGarmentFitter
{
    IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord record);
}
