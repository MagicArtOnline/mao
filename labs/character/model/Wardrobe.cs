using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Dresses a person from the baked garments: which ones a record asks for, how they are cut, and the order they are put on.</summary>
public sealed class Wardrobe : IGarmentFitter
{
    private readonly BodyData _body;
    private readonly BodyPlan _plan;
    private readonly ClothesData _clothes;
    private readonly Tailor _tailor;
    private readonly int[] _triangles;
    private readonly float[][] _forms;

    public Wardrobe(BodyData body, ClothesData clothes)
    {
        (_body, _clothes, _plan, _tailor) = (body, clothes, new BodyPlan(body), new Tailor(body));
        var t = new List<int>();
        for (int q = 0; q < body.ClothQuads.Length; q += 4)
        {
            int a = body.ClothQuads[q] - body.ClothFirst, b = body.ClothQuads[q + 1] - body.ClothFirst, c = body.ClothQuads[q + 2] - body.ClothFirst, d = body.ClothQuads[q + 3] - body.ClothFirst;
            t.AddRange([a, b, c, a, c, d]);
        }
        _triangles = [.. t];
        _forms = [.. Enumerable.Range(0, DressForms.All.Count).Select(f => DressForms.Measure(body, Shaper.Build(body, DressForms.Record(f))))];
    }

    /// <summary>The baked garment a slot shows, or null. The cloth material asks this too, for the garment's picture.</summary>
    public static string? Choice(Slot slot, CharacterRecord r) => slot switch
    {
        Slot.Shirt => r["top"] > 0 ? "shirt" : null,
        _ => null,
    };

    public IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord record)
    {
        CharacterRecord rest = record.Copy();
        rest["top"] = 0;
        var made = new List<Garment>(_tailor.Dress(shaped, rest));
        var dresser = new Dresser(_body, _triangles, shaped, _forms);
        if (Choice(Slot.Shirt, record) is { } top) made.Insert(made.FindLastIndex(g => g.Slot is Slot.Underwear or Slot.Trousers) + 1, Upper(dresser, _clothes[top], record, "top", Slot.Shirt));
        return made;
    }

    private Garment Upper(Dresser dresser, GarmentData data, CharacterRecord r, string key, Slot slot)
    {
        SewnCloth cloth = dresser.PutOn(data, 0.55f + 0.95f * r.Unit($"{key}_fit"), 0.004f);
        float sleeve = r.Unit($"{key}_sleeve");
        if (sleeve < 0.9f)
        {
            float end = sleeve < 0.08f ? 0.004f : 0.05f + (_plan.ArmLength - 0.055f) * sleeve;
            cloth = cloth.Cut(p => end - _plan.Arm(p));
        }
        MeshPart part = Trims.Surface(cloth, slot);
        int collar = r[$"{key}_collar"];
        foreach ((List<int> chain, bool closed) in cloth.Openings())
        {
            Trims.Turn(part, cloth, chain, closed, slot, 0.0028f);
            Trims.Collar(part, cloth, chain, slot, collar, _body.Bone("neck_01"), false);
        }
        var cover = new Cover(cloth);
        return new Garment(slot, part, p => cover.Inside(p) > 0.03f, p => cover.Inside(p) > 0.014f);
    }
}
