using System.Numerics;
using MAO.WorldGen;

/// <summary>Flat pictures: maps from above and a cut through the ground.</summary>
internal static class Maps
{
    /// <summary>Quiet natural colours in the order of <see cref="Material"/>, linear light.</summary>
    public static readonly Vector3[] Colours =
    [
        new(0.150f, 0.185f, 0.062f), new(0.215f, 0.175f, 0.095f), new(0.150f, 0.098f, 0.060f), new(0.062f, 0.054f, 0.040f),
        new(0.270f, 0.245f, 0.205f), new(0.205f, 0.205f, 0.205f), new(0.250f, 0.310f, 0.200f), new(0.150f, 0.142f, 0.132f),
    ];

    private static readonly Vector3 WaterColour = new(0.035f, 0.075f, 0.095f);

    public static Vector3 Display(Vector3 linear) => Vector3.SquareRoot(Vector3.Clamp(linear, Vector3.Zero, Vector3.One));

    /// <summary>Everything about a square centred on the origin, one place per pixel.</summary>
    public static Place[,] Survey(World world, double side, int pixels)
    {
        double At(int i) => (i + 0.5) * side / pixels - side / 2;
        var places = new Place[pixels, pixels];
        Parallel.For(0, pixels, z => { for (var x = 0; x < pixels; x++) places[x, z] = world.At(At(x), At(z)); });
        return places;
    }

    /// <summary>Shaded relief, regions and rivers over the same square.</summary>
    public static (Picture Relief, Picture Regions, Picture Rivers) Draw(World world, Place[,] places, double side)
    {
        var pixels = places.GetLength(0);
        var step = side / pixels;
        double At(int i) => (i + 0.5) * step - side / 2;

        var (relief, regions, rivers) = (new Picture(pixels, pixels), new Picture(pixels, pixels), new Picture(pixels, pixels));
        for (var z = 0; z < pixels; z++)
            for (var x = 0; x < pixels; x++)
            {
                var here = places[x, z];
                double Height(int i, int j) => places[Math.Clamp(i, 0, pixels - 1), Math.Clamp(j, 0, pixels - 1)].Height;
                var normal = Vector3.Normalize(new((float)(Height(x - 1, z) - Height(x + 1, z)), (float)(2 * step), (float)(Height(x, z - 1) - Height(x, z + 1))));
                var light = 0.25f + 1.35f * Math.Max(0, Vector3.Dot(normal, Vector3.Normalize(new(-0.6f, 0.62f, -0.5f))));

                var ground = Colours[(int)world.MaterialAt(At(x), here.Height, At(z))] * 2.3f;
                ground *= 1 - 0.45f * (float)here.Cover.Trees;
                ground = Vector3.Lerp(ground, new(0.62f, 0.50f, 0.33f), (float)here.Trail * 0.8f);
                relief[x, z] = Display(here.Water is null ? ground * light : WaterColour * 2.4f);

                var r = here.Regions;
                var tint = new Vector3(0.45f, 0.62f, 0.25f) * (float)r.Hills + new Vector3(0.30f, 0.24f, 0.36f) * (float)r.Swamp
                    + new Vector3(0.62f, 0.60f, 0.62f) * (float)r.Ridge + new Vector3(0.20f, 0.66f, 0.60f) * (float)r.Glass;
                regions[x, z] = Display(tint * (0.4f + 0.6f * light));

                var pale = (float)Math.Clamp((here.Height + 80) / 330, 0, 1);
                rivers[x, z] = here.Water is null ? new Vector3(0.55f + 0.42f * pale) * (0.7f + 0.25f * light) : new Vector3(0.1f, 0.3f, 0.75f);
            }
        foreach (var mark in world.Landmarks(-side / 2, -side / 2, side / 2, side / 2))
            regions.Dot((mark.X + side / 2) / step, (mark.Z + side / 2) / step, 3, new(0.95f, 0.35f, 0.15f));
        foreach (var picture in new[] { relief, regions, rivers }) picture.Dot(pixels / 2.0, pixels / 2.0, 4, new(0.9f, 0.1f, 0.1f));
        return (relief, regions, rivers);
    }

    /// <summary>A vertical cut along x through the given z: sky, materials, caves and water.</summary>
    public static Picture Section(World world, double fromX, double z, double length, double top, double bottom, int width)
    {
        var step = length / width;
        var picture = new Picture(width, (int)((top - bottom) / step));
        Parallel.For(0, width, i =>
        {
            var x = fromX + i * step;
            var place = world.At(x, z);
            for (var j = 0; j < picture.Height; j++)
            {
                var y = top - (j + 0.5) * step;
                Vector3 colour;
                if (world.Density(x, y, z) > 0) colour = Colours[(int)world.MaterialAt(x, y, z)] * 1.7f;
                else if (place.Water > y && y > place.Height) colour = new(0.05f, 0.14f, 0.22f);
                else colour = y > place.Height ? new(0.55f, 0.66f, 0.74f) : new(0.012f, 0.012f, 0.016f);
                picture[i, j] = Display(colour);
            }
        });
        return picture;
    }
}
