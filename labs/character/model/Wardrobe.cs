using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Dresses a person from the baked garments: which ones a record asks for, how they are cut, and the order they are put on.</summary>
public sealed class Wardrobe : IGarmentFitter
{
    private readonly BodyData _body;
    private readonly BodyPlan _plan;
    private readonly ClothesData _clothes;
    private readonly Underwear _underwear;
    private readonly int[] _triangles;
    private readonly float[][] _forms;

    public Wardrobe(BodyData body, ClothesData clothes)
    {
        (_body, _clothes, _plan, _underwear) = (body, clothes, new BodyPlan(body), new Underwear(body));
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
        Slot.Shirt when r["top"] > 0 => r["top_cut"] == 1 ? "jumper" : r["top"] == 2 ? "belted" : Hem(r, "top") < ShirtHem ? "robe" : "shirt",
        Slot.Trousers when r["legs_on"] == 1 => r["legs_cut"] == 1 ? "skirt" : "trousers",
        Slot.Coat when r["coat"] == 1 => r["coat_cut"] == 1 ? "cloak" : "coat",
        Slot.Boots when r["boots"] == 1 => r["boots_cut"] == 1 ? "shoes" : "boots",
        _ => null,
    };

    /// <summary>Longer than this a shirt is cut from the robe.</summary>
    private const float ShirtHem = -0.13f;
    /// <summary>The skin this far inside an open edge is not drawn; what lies a little nearer to it must not be seen either.</summary>
    private const float Hidden = 0.030f, Covered = 0.045f;
    /// <summary>How flat the cloth under a coat lies.</summary>
    private const float Pressed = 0.012f;

    private static float Hem(CharacterRecord r, string key) => BodyPlan.TubeStart + 0.03f + (BodyPlan.Ankle + 0.06f - BodyPlan.TubeStart - 0.03f) * r.Unit($"{key}_length");

    /// <summary>In the order they are put on: every garment is lifted over those before it, and hides the parts of them it covers.</summary>
    public IReadOnlyList<Garment> Dress(ShapedBody shaped, CharacterRecord r)
    {
        var made = new List<Garment> { _underwear.Make(shaped) };
        var dresser = new Dresser(_body, _triangles, shaped, _forms);
        var neck = new Lazy<Neck>(() => new Neck(_body, shaped, _plan));
        string? legs = Choice(Slot.Trousers, r), feet = Choice(Slot.Boots, r);
        float bootTop = feet == "shoes" ? BodyPlan.Ankle + 0.030f + 0.03f * r.Unit("boots_height") : BodyPlan.Ankle + 0.035f + 0.30f * r.Unit("boots_height");
        // only trousers go into a boot; everything else hangs over it
        bool tucked = legs == "trousers" && feet == "boots" && LegHem(r) < bootTop - 0.02f;
        bool coat = r["coat"] == 1;
        if (feet != null && !tucked) made.Add(Boots(dresser, _clothes[feet], bootTop));
        if (legs != null) made.Add(Legs(dresser, _clothes[legs], r, tucked ? bootTop : null, coat && r["coat_cut"] == 0));
        if (tucked) made.Add(Boots(dresser, _clothes[feet!], bootTop));
        if (Choice(Slot.Shirt, r) is { } top) made.Add(Upper(dresser, _clothes[top], r, "top", Slot.Shirt, neck, coat && r["coat_cut"] == 0));
        if (r["top"] == 2) made.Add(new Garment(Slot.Belt, Leatherwork.Belt(dresser, made[^1].Surface, r["pouch"] == 1), _ => false, _ => false));
        if (Choice(Slot.Coat, r) is { } over) made.Add(over == "cloak" ? Cloak(dresser, _clothes[over], r, Girth.OfPerson(_body, _plan, shaped, made, r)) : Upper(dresser, _clothes[over], r, "coat", Slot.Coat, neck, false));
        return made;
    }

    private static float LegHem(CharacterRecord r) => BodyPlan.Knee - 0.03f + (BodyPlan.Ankle - BodyPlan.Knee + 0.02f) * r.Unit("legs_length");

    /// <summary>The fit slider: round legs that share one tube it does less, so that the tube stays whole.</summary>
    private static Func<Vector3, float> Ease(CharacterRecord r, string key, bool tube)
    {
        float ease = 0.55f + 0.95f * r.Unit($"{key}_fit");
        return p => tube ? 1 + (ease - 1) * (0.3f + 0.7f * FaceMap.Smooth(-0.12f, 0.10f, p.Y)) : ease;
    }

    /// <summary>Room a full leg needs to bend, most of it in the hollow behind the knee.</summary>
    private static float Knee(Vector3 p) => MathF.Abs(p.Y - BodyPlan.Knee + 0.06f) is var far
        ? 0.012f * FaceMap.Smooth(0.18f, 0.08f, far) + 0.022f * FaceMap.Smooth(0.13f, 0.05f, far) * FaceMap.Smooth(0.01f, -0.04f, p.Z) : 0;

    private Garment Legs(Dresser dresser, GarmentData data, CharacterRecord r, float? bootTop, bool pressed)
    {
        bool skirt = data.Name == "skirt";
        SewnCloth cloth = dresser.PutOn(data, new Fit
        {
            Ease = Ease(r, "legs", skirt), Close = !skirt, Gap = 0.0020f, Stride = skirt && !pressed ? 0.009f : 0,
            Room = skirt ? null : p => Knee(p) * Math.Min(1, 1.3f * r.Unit("leg_weight")) * (bootTop is { } b ? FaceMap.Smooth(b, b + 0.06f, p.Y) : 1),
            // the waistband lies on the body, what goes into a boot is flat, and a coat holds a skirt close at the hips
            Most = p => skirt && pressed ? 0.004f + 0.02f * FaceMap.Smooth(0.13f, 0.03f, p.Y) + 0.6f * FaceMap.Smooth(-0.08f, -0.36f, p.Y) : 0.004f + 5 * FaceMap.Smooth(0.13f, 0.03f, p.Y) * (bootTop is { } top ? 0.05f * MathF.Pow(FaceMap.Smooth(top - 0.01f, top + 0.06f, p.Y), 2) : 1),
        });
        if (r.Unit("legs_length") < 0.93f) cloth = cloth.Cut(p => p.Y - LegHem(r));
        return Finished(cloth, Slot.Trousers, 0.0026f);
    }

    private Garment Boots(Dresser dresser, GarmentData data, float top)
    {
        SewnCloth cloth = dresser.PutOn(data, new Fit { Ease = _ => 1, Gap = 0.0026f, Swallows = p => p.Y < top - Covered - 0.045f }).Cut(p => top - p.Y);
        return Finished(cloth, Slot.Boots, 0.0034f);
    }

    private Garment Upper(Dresser dresser, GarmentData data, CharacterRecord r, string key, Slot slot, Lazy<Neck> neck, bool pressed)
    {
        bool coat = slot == Slot.Coat;
        float open = coat ? 0.55f * (r.Unit("coat_open") - 0.35f) : 0;
        SewnCloth cloth = dresser.PutOn(data, new Fit
        {
            Ease = Ease(r, key, data.Name != "shirt"), Gap = coat ? 0.006f : 0.004f, Stride = 0.010f,
            Most = pressed ? p => Pressed + 0.6f * FaceMap.Smooth(0.02f, -0.20f, p.Y) : null,
            Turned = coat ? (part, p) => (part switch { ClothPart.FrontLeft => 1, ClothPart.FrontRight => -1, _ => 0 }) * open * FaceMap.Smooth(0.17f, 0.02f, Math.Abs(p.X)) * FaceMap.Smooth(0.50f, 0.36f, p.Y) : null,
        });
        float hem = Hem(r, key);
        if (data.Name is not "jumper" && (data.Name != "shirt" || hem > ShirtHem + 0.02f)) cloth = cloth.Cut(p => _plan.Arm(p) > 0.02f ? 1 : p.Y - hem);
        float sleeve = r.Unit($"{key}_sleeve");
        if (sleeve < 0.9f)
        {
            float end = sleeve < 0.08f ? 0.004f : 0.05f + (_plan.ArmLength - 0.055f) * sleeve;
            cloth = cloth.Cut(p => end - _plan.Arm(p));
        }
        Garment made = Finished(cloth, slot, coat ? 0.0045f : data.Name == "jumper" ? 0.0040f : 0.0028f);
        foreach ((List<int> chain, _) in cloth.Openings()) Trims.Collar(made.Surface, cloth, chain, slot, r[$"{key}_collar"], _body.Bone("neck_01"), coat, neck.Value);
        if (coat) for (int k = 0; k < 5; k++) Trims.Button(made.Surface, cloth, new Vector3(0.022f, 0.40f - 0.085f * k, 0.14f), 0.0115f);
        else if (data.Name != "jumper") for (int k = 0; k < 2; k++) Trims.Button(made.Surface, cloth, new Vector3(0.0f, 0.425f - 0.055f * k, 0.10f), 0.0058f);
        if (!coat) return made;
        // its fronts part on a full belly, and in a step
        bool Front(Vector3 p) => p.Z > 0 && Math.Abs(p.X) < 0.17f && _plan.Arm(p) < 0;
        return made with { Hides = p => !Front(p) && made.Hides(p), Covers = p => !Front(p) && made.Covers(p) };
    }

    private Garment Cloak(Dresser dresser, GarmentData data, CharacterRecord r, Girth under)
    {
        SewnCloth cloth = dresser.PutOn(data, new Fit { Ease = _ => 1, Gap = 0.007f, Over = under });
        float hem = Hem(r, "coat");
        cloth = cloth.Cut(p => p.Y - hem);
        Garment made = Finished(cloth, Slot.Coat, 0.0045f);
        Leatherwork.Clasp(made.Surface, cloth);
        // it swings and is open in front: only the back of the trunk is always behind it
        bool Behind(Vector3 p) => p.Z < -0.03f && p.Y > 0.05f && _plan.Arm(p) < -0.03f;
        return made with { Hides = p => Behind(p) && made.Hides(p), Covers = p => Behind(p) && made.Covers(p) };
    }

    private static Garment Finished(SewnCloth cloth, Slot slot, float thick)
    {
        MeshPart part = Trims.Surface(cloth, slot);
        foreach ((List<int> chain, bool closed) in cloth.Openings())
            if (cloth.Points[chain[0]].Part is not (ClothPart.Sole or ClothPart.Cord)) Trims.Turn(part, cloth, chain, closed, slot, thick);
        var cover = new Cover(cloth);
        // the hem of a tunic or coat swings aside in a step, and a waistband may stand off or sag
        float swing = slot is Slot.Shirt or Slot.Coat ? 0.05f : 0;
        float Swing(Vector3 p) => swing * FaceMap.Smooth(BodyPlan.TubeStart, BodyPlan.TubeStart - 0.12f, p.Y);
        bool Loose(Vector3 p) => slot == Slot.Trousers && p.Y > -0.03f;
        return new Garment(slot, part, p => !Loose(p) && cover.Inside(p) > Hidden + Swing(p), p => !Loose(p) && cover.Inside(p) > Covered + Swing(p));
    }
}
