using System.Collections.Generic;
using System.Threading;
using Godot;
using MAO.WorldGen;
using Material = Godot.Material;

namespace MAO.WorldLab;

/// <summary>What is being made for a piece of land.</summary>
public enum LandLayer
{
    /// <summary>The ground, the water and what stands on them, at any level of detail.</summary>
    Picture,
    /// <summary>Around the viewer: what the player walks into, and low growth.</summary>
    Solid,
    /// <summary>Close to the viewer: the densest growth.</summary>
    Close,
}

/// <summary>One kind of thing drawn many times.</summary>
/// <param name="Reach">Metres from the viewer to the middle of a patch at which the patch is no longer drawn; 0 for never.</param>
public sealed record LandKind(Mesh Mesh, Material Material, float Reach, bool Shadow, bool Custom);

/// <summary>Where the things of one kind stand on one patch: rows as a MultiMesh reads them, in metres from the chunk's corner.</summary>
public readonly record struct LandPatch(int Kind, float[] Rows, Aabb Box);

/// <summary>
/// How a look dresses generated land. The stream (LandStream.cs) knows no colour and no plant; it asks here. Grow and Tint run on worker
/// threads and must depend on nothing but what they are given; everything else is read on the main thread before the first of them.
/// </summary>
public interface ILandDress
{
    IReadOnlyList<LandKind> Kinds { get; }
    /// <summary>Reads eight material weights per vertex from CUSTOM0 and CUSTOM1.</summary>
    Material Ground { get; }
    /// <summary>The same for a chunk that is appearing or going: it reads the instance parameter "seen", 0 to 1.</summary>
    Material GroundFading { get; }
    /// <summary>Reads the depth and the tint of Tint from COLOR and metres of the world from UV.</summary>
    Material Water { get; }

    List<LandPatch> Grow(World world, ChunkMesh chunk, LandLayer layer, CancellationToken cancel);
    /// <summary>The colour of deep water where the regions have these shares.</summary>
    Color WaterTint(RegionWeights regions);
}
