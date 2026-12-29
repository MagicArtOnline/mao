using System.Numerics;
using System.Text.Json;
using MAO.Character;

/// <summary>Writes the dress forms for tools/character/dressing: `-- --forms DIR`. Each is a body at rest, its bones, and how they turn when it stands.</summary>
internal static class FormExport
{
    public static void Write(string folder, BodyData body)
    {
        Directory.CreateDirectory(folder);
        var plan = new BodyPlan(body);
        void Raw<T>(string name, T[] values) where T : unmanaged => File.WriteAllBytes(Path.Combine(folder, name + ".raw"), System.Runtime.InteropServices.MemoryMarshal.AsBytes<T>(values).ToArray());
        float[] Flat(IEnumerable<Vector3> v) => [.. v.SelectMany(p => new[] { p.X, p.Y, p.Z })];
        var quads = new List<int>();
        for (int q = 0; q < body.ClothQuads.Length; q += 4) quads.AddRange([body.ClothQuads[q], body.ClothQuads[q + 1], body.ClothQuads[q + 2], body.ClothQuads[q], body.ClothQuads[q + 2], body.ClothQuads[q + 3]]);
        int points = body.Reference.Length;
        Raw("home", Flat(body.Reference.Take(points)));
        Raw("arm", Enumerable.Range(0, points).Select(i => plan.Arm(body.Reference[i])).ToArray());
        Raw("cloth", quads.ToArray());
        Raw("skin", body.SkinTriangles);
        Raw("bone", Enumerable.Range(0, 4 * points).Select(i => (int)body.BoneIndex[i]).ToArray());
        Raw("weight", body.BoneWeight.Take(4 * points).ToArray());
        var forms = new List<object>();
        for (int f = 0; f < DressForms.All.Count; f++)
        {
            ShapedBody shaped = Shaper.Build(body, DressForms.Record(f));
            Raw($"form{f}", Flat(shaped.Points.Take(points)));
            var pose = new Pose(body, shaped, null, Stance.Fitting);
            pose.Set(Motion.Idle, 0);
            forms.Add(new
            {
                name = DressForms.All[f].Name, height = shaped.Height, measure = DressForms.Measure(body, shaped),
                joints = Enumerable.Range(0, body.Bones.Length).Select(b => shaped.Points[body.JointFirst + b]).Select(p => new[] { p.X, p.Y, p.Z }),
                turns = pose.Turns.Select(q => new[] { q.W, q.X, q.Y, q.Z }), shift = new[] { pose.PelvisShift.X, pose.PelvisShift.Y, pose.PelvisShift.Z },
            });
        }
        object about = new { bones = body.Bones, parents = body.Parents, jointHome = Enumerable.Range(0, body.Bones.Length).Select(b => body.Reference[body.JointFirst + b]).Select(p => new[] { p.X, p.Y, p.Z }), clothFirst = body.ClothFirst, clothCount = body.ClothCount, skinCount = body.SkinCount, forms };
        File.WriteAllText(Path.Combine(folder, "forms.json"), JsonSerializer.Serialize(about));
        for (int f = 0; f < DressForms.All.Count; f++)
            Console.WriteLine($"{DressForms.All[f].Name}: {string.Join(' ', DressForms.Measure(body, Shaper.Build(body, DressForms.Record(f))).Select(v => v.ToString("0.000")))}");
        Console.WriteLine($"forms written to {folder}");
    }
}
