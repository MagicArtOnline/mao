namespace MAO.Terrain
{
    /// <summary>The 16x8x16 hand-authored stepped ridge of terrain-sandbox ("field-lab-v1").</summary>
    public sealed class FieldLabBaseline : ITerrainBaseline
    {
        public string Id => "field-lab-v1";
        public int SizeX => 16;
        public int SizeY => 8;
        public int SizeZ => 16;
        public int LockedLayers => 1;

        public static int Height(int x, int z)
        {
            var h = 2;
            if (x >= 3 && x <= 12 && z >= 3 && z <= 10) h = 4;
            if (x >= 5 && x <= 10 && z >= 5 && z <= 8) h = 5;
            return h;
        }

        public bool IsSolid(Cell c) =>
            c.X >= 0 && c.Y >= 0 && c.Z >= 0 && c.X < SizeX && c.Y < SizeY && c.Z < SizeZ && c.Y < Height(c.X, c.Z);
    }
}
