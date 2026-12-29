using System.Numerics;
using MAO.CharacterLab.Model;

/// <summary>What can break in a head: too many triangles, faces that look alike, a mouth or eyes that do not shut, an expression that is not in the data.</summary>
internal static class FaceChecks
{
    /// <summary>Head with neck, mouth and eyes, close up.</summary>
    private const int MostTriangles = 22_000;
    /// <summary>How far apart the lips may stand at rest (m), and the lids in a full blink (eye radii).</summary>
    private const float LipsApart = 0.0006f, LidsApart = 0.06f;
    /// <summary>The least opening of the middle of an eye at rest, in eye radii, for people whose lids are not set to sleepy.</summary>
    private const float EyeOpen = 0.28f;
    /// <summary>How much two starting faces differ at least on average over the front of the head, in metres.</summary>
    private const float LeastDifference = 0.0012f;
    private const string EveryLetter = "The quick brown fox jumps over the lazy dog, shy choosy people sing.";

    public static void Run(string shaders, BodyData body, IReadOnlyList<(string Name, CharacterRecord Record)> heads, Action<string, bool, string> check, bool report)
    {
        FaceData face = body.Face;
        ShapedBody average = Shaper.Build(body, new CharacterRecord());
        int eyes = BodyMeshes.Eyes(body, average).Triangles.Count / 3, near = face.Near.Length / 3 + eyes;
        check("triangles in the head", near <= MostTriangles, $"{near}, limit {MostTriangles}");
        check("farther heads are simpler", face.Near.Length > face.Light.Length && face.Light.Length > face.Middle.Length && face.Middle.Length > face.Far.Length, "not in order");

        check("the head material holds as many moves as a face sends", File.ReadAllText(Path.Combine(shaders, "face.gdshaderinc")).Contains($"face_acts[{FaceLife.Most}]"), $"not {FaceLife.Most}");

        int[] front = [.. Enumerable.Range(0, face.PointCount).Where(i => face.Kind[i] == 0 && face.Home[i].Z > 0.08f && face.Fade[i] > 0.9f)];
        Vector3[][] starts = [.. Enumerable.Range(1, Faces.Count).Select(n => Faces.Of(face, n).Moves)];
        float least = float.MaxValue;
        for (int a = 0; a < starts.Length; a++)
            for (int b = 0; b < a; b++)
            {
                float apart = front.Average(i => Vector3.Distance(starts[a][i], starts[b][i]));
                least = Math.Min(least, apart);
                check($"faces {b + 1} and {a + 1} differ", apart > LeastDifference, $"{apart * 1000:0.00} mm");
            }

        foreach (Mood mood in Enum.GetValues<Mood>())
        {
            string[] unknown = [.. Expressions.Of(mood).Select(e => e.Name).Except(face.Expressions)];
            check($"mood {mood} is in the data", unknown.Length == 0, string.Join(' ', unknown));
            if (unknown.Length > 0) continue;
            var life = new FaceLife(face) { Mood = mood, Speech = new Speech(EveryLetter) };
            int most = 0;
            for (float t = 0; t < 8; t += 0.05f)
            {
                life.Set(t);
                most = Math.Max(most, life.Weights.Count(w => w > 0));
            }
            check($"mood {mood} while talking fits the material", most <= FaceLife.Most, $"{most} muscle groups, limit {FaceLife.Most}");
        }

        float widest = 0, open = 0;
        foreach ((string name, CharacterRecord record) in heads)
        {
            ShapedBody shaped = Shaper.Build(body, record);
            float lips = face.LipPairs.Max(p => shaped.Points[body.FaceFirst + p.Upper].Y - shaped.Points[body.FaceFirst + p.Lower].Y);
            widest = Math.Max(widest, lips);
            check($"{name} lips meet", lips < LipsApart, $"{lips * 1000:0.0} mm apart");
            var edges = new LidEdges(body, shaped);
            var life = new FaceLife(face) { Idle = false };
            float Gap(float blink, bool most)
            {
                life.Blink = blink;
                life.Set(0);
                Vector4[] at = edges.At(life.Weights, Vector3.UnitZ, Vector3.UnitZ);
                Vector4 middle = at[LidEdges.Steps / 2];
                return most ? at[2..^2].Max(v => Math.Max(v.X - v.Y, v.Z - v.W)) : Math.Min(middle.X - middle.Y, middle.Z - middle.W);
            }
            float shut = Gap(1, true), rest = Gap(0, false);
            open = Math.Max(open, shut);
            check($"{name} lids shut in a blink", shut < LidsApart, $"{shut:0.00} eye radii apart");
            if (record["rest_lids"] >= Schema.Middle) check($"{name} eyes are open", rest > EyeOpen, $"{rest:0.00} eye radii");
        }
        if (report) Console.WriteLine($"  head {near} triangles; closest two faces {least * 1000:0.00} mm; lips at most {widest * 1000:0.00} mm apart; lids at most {open:0.00} radii apart in a blink");
    }
}
