using System.Globalization;
using System.Numerics;

namespace MAO.CharacterLab.Model;

public enum FieldKind { Slider, Choice }

/// <summary>
/// One entry of a character record. A slider runs 0 to 200; a centred one has 100 as "as the average body". The number is the
/// entry's name in a text code: it is never given to another entry, and its default never changes, because a code leaves
/// defaults out. New options are only added at the end of a list.
/// </summary>
public sealed record Field(int Id, string Key, string Label, string Group, FieldKind Kind, int Max, int Default, string[] Options, string Low = "", string High = "")
{
    /// <summary>Shown only after "More detail".</summary>
    public bool Detail { get; init; }

    /// <summary>For something that sits on both sides: the entry that moves the right one away from the left one (100 = the same).</summary>
    public string? Right { get; init; }

    /// <summary>This entry is such a right side; the screen shows it together with its left one.</summary>
    public bool IsRight { get; init; }

    /// <summary>What a value means in words or units; empty when the ends say enough.</summary>
    public string Says(int value) => Kind == FieldKind.Choice ? Options[value] : Key == "height" ? (Schema.Metres(value) * 100).ToString("0", CultureInfo.InvariantCulture) + " cm" : "";
}

/// <summary>A page of the creator: where the camera goes for it (a bone, and a place on the average body near it), how many metres
/// of height it shows, and how far the person is turned.</summary>
public sealed record Part(string Name, string Section, string Bone, Vector3 Look, float High, float Turn = 0.35f)
{
    /// <summary>The camera's distance: near parts are seen through a longer lens, so faces are not bent.</summary>
    public float Far => Math.Clamp(High * 2.4f, 1.1f, 5.6f);
}

/// <summary>One slider that moves several entries together and keeps their differences.</summary>
public sealed record Together(string Group, string Label, string Low, string High, string[] Keys);

/// <summary>
/// A place on the body that can be pulled with the mouse: which entry follows a pull away from the middle, up, and towards the
/// viewer of a side view. A minus sign turns the direction round.
/// </summary>
public sealed record Handle(string Name, Vector3 Home, string Out, string Up, string Forward = "");

/// <summary>
/// Everything a character record can hold, as rows. To add a control: add a row here with a new number, and for a shape a row
/// in Pulls. The screen, the codes, the checks and the random people follow from the rows.
/// </summary>
public static class Schema
{
    public const int SliderMax = 200, Middle = 100;
    public const float ShortestMetres = 1.45f, TallestMetres = 2.10f;

    public static float Metres(int height) => ShortestMetres + (TallestMetres - ShortestMetres) * height / SliderMax;

    public static int HeightOf(float metres) => (int)MathF.Round((metres - ShortestMetres) / (TallestMetres - ShortestMetres) * SliderMax);

    public static readonly string[] Irises = ["deep brown", "brown", "amber brown", "hazel", "olive green", "grey green", "blue grey", "pale blue", "slate", "near black"];
    public static readonly string[] IrisPatterns = ["fine rays", "flower", "rings", "speckled"];
    public static readonly string[] HairStyles = ["none", "cropped", "side part", "shoulder length", "tied back", "coily, round", "coily, short", "locs",
        "buzz cut", "short with fringe", "swept back", "shaved sides", "bob with fringe", "wavy, short", "wavy, long", "long, straight", "curly", "curly, short sides", "bun", "one braid", "flat braids", "many braids"];
    public static readonly string[] HairColours = ["black", "black brown", "dark brown", "chestnut", "warm brown", "ash brown", "auburn", "copper", "dark blond", "straw", "grey", "white", "dyed blue", "dyed moss", "dyed wine"];
    public static readonly string[] Beards = ["none", "stubble", "short beard", "full beard", "long beard", "goatee", "moustache", "long moustache", "chin strap", "sideburns"];
    public static readonly string[] BrowShapes = ["natural", "straight", "arched", "rounded", "bushy", "fine"];
    public static readonly string[] Fabrics = ["linen", "twill", "fulled wool", "knit", "waxed cloth", "leather"];
    public static readonly string[] Dyes = ["linen", "fleece", "grey wool", "brown wool", "root red", "rust", "weed yellow", "olive", "moss", "pale blue", "deep blue", "soot black"];
    public static readonly string[] Patterns = ["plain", "stripe", "check", "herringbone", "dots", "hem band"];
    public static readonly string[] Collars = ["round neck", "band", "high", "fold-down"];

    public static readonly string[] Sections = ["Body", "Face", "Look", "Clothes"];

    public static readonly IReadOnlyList<Part> Parts =
    [
        new("Build", "Body", "pelvis", new(0, -0.03f, 0), 2.5f),
        new("Neck", "Body", "neck_01", new(0, 0.60f, 0.05f), 0.6f, 0.6f),
        new("Chest and back", "Body", "spine_03", new(0, 0.40f, 0.1f), 0.9f, 0.5f),
        new("Belly and waist", "Body", "spine_01", new(0, 0.18f, 0.1f), 0.8f, 0.5f),
        new("Hips and bottom", "Body", "pelvis", new(0, 0, 0), 0.85f, 2.2f),
        new("Arms", "Body", "lowerarm_l", new(0.25f, 0.38f, 0.013f), 0.95f, -0.5f),
        new("Hands", "Body", "hand_l", new(0.47f, 0.21f, 0.23f), 0.42f, -0.9f),
        new("Legs", "Body", "calf_l", new(0.05f, -0.35f, 0.03f), 1.2f, 0.4f),
        new("Feet", "Body", "foot_l", new(0.05f, -0.78f, 0.03f), 0.45f, 0.8f),
        new("Face", "Face", "head", new(0, 0.705f, 0.1f), 0.42f, 0.2f),
        new("Head", "Face", "head", new(0, 0.735f, 0.05f), 0.5f, 0.6f),
        new("Forehead and brows", "Face", "head", new(0, 0.76f, 0.13f), 0.22f, 0.3f),
        new("Eyes", "Face", "head", new(0, 0.73f, 0.13f), 0.16f, 0.1f),
        new("Nose", "Face", "head", new(0, 0.705f, 0.12f), 0.21f, 0.6f),
        new("Mouth", "Face", "head", new(0, 0.665f, 0.13f), 0.18f, 0.25f),
        new("Cheeks", "Face", "head", new(0, 0.695f, 0.12f), 0.28f, 0.45f),
        new("Jaw and chin", "Face", "head", new(0, 0.655f, 0.1f), 0.28f, 0.55f),
        new("Ears", "Face", "head", new(0.06f, 0.715f, 0.04f), 0.18f, -1.15f),
        new("Skin", "Look", "head", new(0, 0.705f, 0.1f), 0.42f, 0.3f),
        new("Marks", "Look", "pelvis", new(0, 0.05f, 0), 1.6f),
        new("Eye colour", "Look", "head", new(0, 0.73f, 0.13f), 0.16f, 0.05f),
        new("Hair", "Look", "head", new(0, 0.725f, 0.05f), 0.6f, 0.5f),
        new("Shirt", "Clothes", "spine_02", new(0, 0.25f, 0.05f), 1.5f),
        new("Trousers", "Clothes", "calf_l", new(0, -0.30f, 0.03f), 1.5f),
        new("Coat", "Clothes", "pelvis", new(0, 0.05f, 0), 2.2f),
        new("Boots", "Clothes", "foot_l", new(0, -0.68f, 0.03f), 0.8f, 0.8f),
    ];

    public static readonly IReadOnlyList<Together> Groups =
    [
        new("Build", "Muscle, whole body", "soft", "strong", ["torso_muscle", "arm_muscle", "leg_muscle"]),
        new("Build", "Weight, whole body", "thin", "heavy", ["torso_weight", "arm_weight", "leg_weight"]),
    ];

    /// <summary>Written for the left half; the right half mirrors them.</summary>
    public static readonly IReadOnlyList<Handle> Handles =
    [
        new("Crown", new(0, 0.846f, 0.03f), "", "face_length"),
        new("Side of the head", new(0.074f, 0.775f, 0.04f), "face_width", "", "-head_back"),
        new("Forehead", new(0, 0.785f, 0.135f), "", "forehead", "forehead_depth"),
        new("Temple", new(0.062f, 0.762f, 0.095f), "temples", ""),
        new("Brow", new(0.032f, 0.754f, 0.138f), "", "brow_height", "brow_ridge"),
        new("Eye", new(0.031f, 0.7284f, 0.138f), "eye_spacing", "eye_height", "eye_depth"),
        new("Outer eye corner", new(0.0465f, 0.7275f, 0.125f), "eye_long_outer", "eye_tilt"),
        new("Lower lid", new(0.031f, 0.716f, 0.135f), "eye_size", "eye_bag_height"),
        new("Nose bridge", new(0, 0.725f, 0.152f), "", "nose_height", "nose_bridge"),
        new("Side of the nose", new(0.012f, 0.712f, 0.150f), "nose_width_middle", ""),
        new("Nose tip", new(0, 0.697f, 0.175f), "", "nose_tip", "nose_depth"),
        new("Nostril", new(0.015f, 0.692f, 0.153f), "nose_width", "nostril_angle"),
        new("Cheekbone", new(0.055f, 0.708f, 0.110f), "cheekbones", "cheek_height"),
        new("Cheek", new(0.047f, 0.675f, 0.108f), "cheeks", "", "cheek_inner"),
        new("Upper lip", new(0, 0.668f, 0.155f), "", "lip_upper", "mouth_depth"),
        new("Lower lip", new(0, 0.655f, 0.152f), "", "-lip_lower", "mouth_depth"),
        new("Mouth corner", new(0.0255f, 0.661f, 0.138f), "mouth_width", "mouth_corner"),
        new("Chin", new(0, 0.625f, 0.145f), "", "-chin", "chin_forward"),
        new("Side of the chin", new(0.022f, 0.630f, 0.132f), "chin_width", ""),
        new("Jaw", new(0.052f, 0.652f, 0.070f), "jaw", ""),
        new("Ear", new(0.082f, 0.722f, 0.030f), "ears_out", "ear_height", "ear_place"),
        new("Ear lobe", new(0.075f, 0.700f, 0.040f), "ear_flap", "-ear_lobe"),
        new("Neck", new(0.045f, 0.590f, 0.03f), "neck", "neck_length", "neck_depth"),
        new("Shoulder", new(0.170f, 0.545f, 0.01f), "shoulders", "neck_length"),
        new("Chest", new(0.075f, 0.42f, 0.13f), "chest_depth", "torso_length", "bust"),
        new("Upper arm", new(0.245f, 0.44f, 0.02f), "upperarm_muscle", "-upperarm_length", "upperarm_muscle"),
        new("Forearm", new(0.365f, 0.305f, 0.085f), "forearm_muscle", "-forearm_length", "forearm_muscle"),
        new("Hand", new(0.47f, 0.21f, 0.23f), "hands", "-finger_length", "hands"),
        new("Waist", new(0.120f, 0.20f, 0.03f), "waist", "waist_height", "belly"),
        new("Belly", new(0, 0.16f, 0.125f), "waist", "waist_height", "belly"),
        new("Hip", new(0.165f, 0.02f, 0.02f), "hips", "hip_height", "hip_depth"),
        new("Bottom", new(0.07f, -0.02f, -0.11f), "seat", "hip_height", "-seat"),
        new("Thigh", new(0.170f, -0.20f, 0.03f), "thigh_girth", "-thigh_length", "thigh_muscle"),
        new("Knee", new(0.160f, -0.38f, 0.07f), "knee", "-thigh_length", "knee"),
        new("Calf", new(0.215f, -0.50f, 0.0f), "calf_girth", "-shin_length", "-calf_muscle"),
        new("Foot", new(0.235f, -0.82f, 0.10f), "foot_width", "foot_height", "foot_length"),
    ];

    public static readonly IReadOnlyList<Field> Fields = Build();
    private static readonly Dictionary<string, int> ByKey = Fields.Select((f, i) => (f.Key, i)).ToDictionary(p => p.Key, p => p.i);

    public static int Index(string key) => ByKey.TryGetValue(key, out int i) ? i : throw new KeyNotFoundException($"no field '{key}'");

    public static bool Has(string key) => ByKey.ContainsKey(key);

    public static Part PartOf(string group) => Parts.First(p => p.Name == group);

    private static List<Field> Build()
    {
        var all = new List<Field>();
        string group = "";
        bool detail = false;
        void Slide(int id, string key, string label, string low, string high, int start = Middle) =>
            all.Add(new(id, key, label, group, FieldKind.Slider, SliderMax, start, [], low, high) { Detail = detail });
        void Choose(int id, string key, string label, string[] options, int start = 0) =>
            all.Add(new(id, key, label, group, FieldKind.Choice, options.Length - 1, start, options) { Detail = detail });
        // something on both sides, with the numbers of the left and the right one
        void Sides(int id, string key, string label, string low, string high)
        {
            string right = key + "_right";
            all.Add(new(id, key, label, group, FieldKind.Slider, SliderMax, Middle, [], low, high) { Detail = detail, Right = right });
            all.Add(new(id < 200 ? id + 300 : id + 200, right, label + ", right side", group, FieldKind.Slider, SliderMax, Middle, [], low, high) { Detail = detail, IsRight = true });
        }
        void On(string part, bool more = false) => (group, detail) = (part, more);

        // Numbers 1 to 98 are the entries of the first version, in its order. 110 to 199 body, 200 to 299 face, 300 to 499 the
        // right sides, 600 to 699 hair and skin surface,
        // 700 to 799 the mix of faces and the resting look, 800 to 899 standing and clothes.
        On("Build");
        Slide(1, "height", "Height", "145 cm", "210 cm", 83);
        Slide(2, "body_type", "Body type", "feminine", "masculine");
        Slide(3, "age", "Age", "young adult", "old", 20);
        Choose(800, "stance", "Standing", [.. Stance.All.Select(s => s.Name)]);
        On("Build", true);
        Slide(4, "torso_muscle", "Torso muscle", "soft", "strong");
        Slide(5, "torso_weight", "Torso weight", "thin", "heavy", 90);
        On("Neck");
        Slide(16, "neck", "Neck width", "slim", "broad");
        Slide(110, "neck_length", "Neck length", "short", "long");
        On("Neck", true);
        Slide(111, "neck_depth", "Neck depth", "flat", "deep");
        Slide(112, "neck_back", "Back of the neck", "hollow", "full");
        Slide(113, "neck_double", "Under the chin", "firm", "full");
        Slide(114, "head_carry", "Head held", "back", "forward");
        On("Chest and back");
        Slide(10, "shoulders", "Shoulders", "narrow", "wide");
        Slide(13, "bust", "Chest fullness", "flat", "full");
        Slide(115, "torso_length", "Torso length", "short", "long");
        On("Chest and back", true);
        Slide(116, "chest_muscle", "Chest muscle", "soft", "strong");
        Slide(117, "shoulder_muscle", "Shoulder muscle", "soft", "strong");
        Slide(118, "back_muscle", "Back muscle", "soft", "strong");
        Slide(119, "chest_depth", "Ribcage depth", "flat", "deep");
        Slide(120, "ribs", "Ribcage width", "narrow", "wide");
        On("Belly and waist");
        Slide(12, "waist", "Waist", "narrow", "wide");
        Slide(14, "belly", "Belly", "flat", "round");
        On("Belly and waist", true);
        Slide(121, "waist_height", "Waist height", "low", "high");
        On("Hips and bottom");
        Slide(11, "hips", "Hips", "narrow", "wide");
        Slide(123, "seat", "Bottom", "flat", "full");
        On("Hips and bottom", true);
        Slide(124, "hip_depth", "Hip depth", "flat", "deep");
        Slide(125, "hip_height", "Hip height", "short", "tall");
        On("Arms");
        Slide(6, "arm_muscle", "Arm muscle", "soft", "strong");
        Slide(7, "arm_weight", "Arm weight", "thin", "heavy", 90);
        Slide(126, "upperarm_length", "Upper arm length", "short", "long");
        Slide(127, "forearm_length", "Forearm length", "short", "long");
        On("Arms", true);
        Slide(128, "upperarm_muscle", "Upper arm muscle", "softer", "stronger");
        Slide(129, "forearm_muscle", "Forearm muscle", "softer", "stronger");
        Slide(130, "upperarm_weight", "Upper arm weight", "thinner", "heavier");
        Slide(131, "forearm_weight", "Forearm weight", "thinner", "heavier");
        On("Hands");
        Slide(17, "hands", "Hand size", "small", "large");
        Slide(132, "finger_length", "Finger length", "short", "long");
        On("Hands", true);
        Slide(133, "finger_girth", "Finger thickness", "slim", "thick");
        Slide(134, "wrist", "Wrists", "slim", "broad");
        On("Legs");
        Slide(8, "leg_muscle", "Leg muscle", "soft", "strong");
        Slide(9, "leg_weight", "Leg weight", "thin", "heavy", 90);
        Slide(15, "legs", "Leg length", "short", "long");
        On("Legs", true);
        Slide(135, "thigh_length", "Upper leg length", "short", "long");
        Slide(136, "shin_length", "Lower leg length", "short", "long");
        Slide(137, "thigh_muscle", "Thigh muscle", "softer", "stronger");
        Slide(138, "calf_muscle", "Calf muscle", "softer", "stronger");
        Slide(139, "thigh_weight", "Thigh weight", "thinner", "heavier");
        Slide(140, "calf_weight", "Calf weight", "thinner", "heavier");
        Slide(141, "thigh_girth", "Thigh girth", "slim", "broad");
        Slide(142, "calf_girth", "Calf girth", "slim", "broad");
        Slide(143, "knee", "Knees", "slim", "broad");
        Slide(144, "leg_line", "Leg line", "knees apart", "knees together");
        On("Feet");
        Slide(145, "feet", "Foot size", "small", "large");
        Slide(146, "foot_width", "Foot width", "narrow", "wide");
        On("Feet", true);
        Slide(147, "foot_length", "Foot length", "short", "long");
        Slide(148, "foot_height", "Instep", "low", "high");
        Slide(149, "ankle", "Ankles", "slim", "broad");

        On("Face");
        Choose(700, "face_one", "First face", Faces.Names("average"));
        Choose(701, "face_two", "Second face", Faces.Names("average"));
        Slide(702, "face_mix", "Mix of the two", "first", "second", 0);
        Slide(703, "face_strength", "How much of them", "average", "strong");
        Slide(18, "face_a", "Face base 1", "less", "more");
        Slide(19, "face_b", "Face base 2", "less", "more");
        Slide(20, "face_c", "Face base 3", "less", "more");
        Slide(21, "face_width", "Face width", "narrow", "wide");
        Slide(22, "face_length", "Face length", "short", "long");
        Slide(42, "uneven", "Unevenness", "none", "clear", 60);
        On("Face", true);
        Choose(43, "uneven_kind", "Unevenness kind", ["1", "2", "3", "4", "5", "6", "7", "8"]);
        Choose(704, "shape_from", "Shape of the head from", Faces.Names("the mix"));
        Choose(705, "eyes_from", "Eyes from", Faces.Names("the mix"));
        Choose(706, "nose_from", "Nose from", Faces.Names("the mix"));
        Choose(707, "mouth_from", "Mouth from", Faces.Names("the mix"));
        Choose(708, "ears_from", "Ears from", Faces.Names("the mix"));
        Slide(200, "nose_lean", "Nose leans", "right", "left");
        Slide(201, "mouth_lean", "Mouth leans", "right", "left");
        Slide(202, "jaw_lean", "Jaw leans", "right", "left");
        On("Face");
        Slide(709, "rest_mouth", "Resting mouth", "serious", "friendly");
        Slide(710, "rest_brow", "Resting brows", "stern", "open");
        Slide(711, "rest_lids", "Resting lids", "sleepy", "awake");
        On("Head");
        Slide(203, "face_weight", "Face weight", "thin", "full");
        Slide(204, "head_square", "Face outline", "oval", "square");
        Slide(205, "head_diamond", "Face middle", "round", "diamond");
        Slide(206, "head_heart", "Face taper", "wide below", "wide above");
        On("Head", true);
        Slide(207, "head_depth", "Head depth", "shallow", "deep");
        Slide(208, "head_back", "Back of the head", "flat", "round");
        On("Forehead and brows");
        Sides(23, "brow_height", "Brow height", "low", "high");
        Sides(24, "brow_angle", "Brow angle", "falling", "rising");
        Slide(25, "brow_ridge", "Brow ridge", "smooth", "strong");
        Slide(209, "forehead", "Forehead height", "low", "high");
        On("Forehead and brows", true);
        Slide(210, "forehead_round", "Forehead slope", "round", "sloping");
        Slide(211, "forehead_depth", "Forehead depth", "back", "forward");
        Slide(212, "temples", "Temples", "hollow", "full");
        On("Eyes");
        Sides(26, "eye_size", "Eye size", "small", "large");
        Sides(213, "eye_height", "Eye height", "low", "high");
        Sides(28, "eye_spacing", "Eye spacing", "close", "wide");
        Sides(214, "eye_depth", "Eye depth", "deep", "forward");
        Sides(27, "eye_tilt", "Eye tilt", "down", "up");
        Sides(29, "eye_fold", "Eyelid fold", "open", "covered");
        On("Eyes", true);
        Sides(215, "eye_open", "Opening, middle", "narrow", "tall");
        Sides(216, "eye_open_inner", "Opening, inside", "narrow", "tall");
        Sides(217, "eye_open_outer", "Opening, outside", "narrow", "tall");
        Sides(218, "eye_corner", "Inner corner", "low", "high");
        Sides(219, "eye_long_inner", "Inner corner reach", "short", "long");
        Sides(220, "eye_long_outer", "Outer corner reach", "short", "long");
        Sides(221, "eye_lid", "Upper lid", "thin", "heavy");
        Sides(222, "eye_lid_full", "Lid hollow", "deep", "full");
        Sides(223, "eye_lid_angle", "Lid slant", "down", "up");
        Sides(224, "eye_bag", "Eye bags", "none", "clear");
        Sides(225, "eye_bag_height", "Eye bag height", "high", "low");
        On("Nose");
        Slide(30, "nose_width", "Nose width", "narrow", "wide");
        Slide(31, "nose_length", "Nose length", "short", "long");
        Slide(32, "nose_bridge", "Nose bridge", "dipped", "arched");
        Slide(33, "nose_tip", "Nose tip", "down", "up");
        Slide(226, "nose_height", "Nose position", "low", "high");
        On("Nose", true);
        Slide(227, "nose_depth", "Nose reach", "flat", "forward");
        Slide(228, "nose_forward", "Nose set", "back", "forward");
        Slide(229, "nose_curve", "Nose line", "hollow", "curved out");
        Slide(230, "nose_root", "Nose root", "low", "high");
        Slide(231, "nose_width_top", "Bridge width", "narrow", "wide");
        Slide(232, "nose_width_middle", "Middle width", "narrow", "wide");
        Slide(233, "nose_width_low", "Lower width", "narrow", "wide");
        Slide(234, "nose_volume", "Nose fullness", "lean", "full");
        Slide(235, "nose_tip_width", "Tip width", "fine", "broad");
        Slide(236, "nose_base", "Nose base", "low", "high");
        Slide(237, "nostrils", "Nostril flare", "closed", "flared");
        Slide(238, "nostril_width", "Nostril width", "narrow", "wide");
        Slide(239, "nostril_angle", "Nostril angle", "down", "up");
        Slide(240, "septum", "Under the nose", "down", "up");
        On("Mouth");
        Slide(34, "mouth_width", "Mouth width", "narrow", "wide");
        Slide(35, "lips", "Lips", "thin", "full");
        Slide(241, "mouth_height", "Mouth position", "low", "high");
        Slide(242, "mouth_corner", "Mouth corners", "down", "up");
        On("Mouth", true);
        Slide(243, "mouth_depth", "Mouth depth", "back", "forward");
        Slide(244, "mouth_size", "Mouth height", "small", "tall");
        Slide(245, "lip_upper", "Upper lip", "thinner", "fuller");
        Slide(246, "lip_lower", "Lower lip", "thinner", "fuller");
        Slide(247, "lip_upper_width", "Upper lip width", "narrow", "wide");
        Slide(248, "lip_lower_width", "Lower lip width", "narrow", "wide");
        Slide(249, "cupid", "Cupid's bow", "flat", "clear");
        Slide(250, "cupid_width", "Cupid's bow width", "narrow", "wide");
        Slide(251, "philtrum", "Groove above the lip", "deep", "full");
        Slide(252, "dimples", "Mouth dimples", "none", "deep");
        Slide(253, "mouth_folds", "Folds beside the mouth", "smooth", "deep");
        On("Cheeks");
        Sides(38, "cheekbones", "Cheekbones", "soft", "strong");
        Sides(39, "cheeks", "Cheeks", "hollow", "round");
        On("Cheeks", true);
        Sides(254, "cheek_height", "Cheek height", "low", "high");
        Sides(255, "cheek_inner", "Inner cheeks", "flat", "full");
        On("Jaw and chin");
        Slide(36, "jaw", "Jaw", "narrow", "square");
        Slide(37, "chin", "Chin", "short", "long");
        Slide(256, "chin_forward", "Chin forward", "back", "forward");
        On("Jaw and chin", true);
        Slide(257, "chin_width", "Chin width", "pointed", "wide");
        Slide(258, "cleft", "Chin cleft", "none", "clear");
        Slide(259, "jaw_forward", "Jaw set", "back", "forward");
        Slide(260, "jaw_drop", "Jaw corner", "high", "low");
        On("Ears");
        Sides(40, "ears", "Ear size", "small", "large");
        Sides(41, "ears_out", "Ears stand out", "flat", "out");
        Sides(261, "ear_height", "Ear position", "low", "high");
        On("Ears", true);
        Sides(262, "ear_place", "Ear set", "back", "forward");
        Sides(263, "ear_turn", "Ear angle", "leaning back", "leaning forward");
        Sides(264, "ear_long", "Ear length", "short", "long");
        Sides(265, "ear_wide", "Ear width", "narrow", "wide");
        Sides(266, "ear_flap", "Ear front", "flat", "raised");
        Sides(267, "ear_lobe", "Ear lobe", "small", "long");
        Sides(268, "ear_point", "Ear top", "round", "pointed");
        Sides(269, "ear_corner", "Ear outline", "square", "tapered");

        On("Skin");
        Slide(44, "tone", "Skin tone", "very light", "very dark", 80);
        Slide(45, "undertone", "Undertone", "cool", "warm");
        Slide(46, "flush", "Flush", "none", "rosy", 80);
        Slide(47, "freckles", "Freckles", "none", "many", 0);
        Slide(48, "shine", "Shine", "matt", "shiny", 80);
        Slide(49, "lines", "Lines", "none", "deep", 60);
        Slide(603, "texture", "Skin texture", "smooth", "rough");
        Slide(50, "lip_colour", "Lip colour", "pale", "deep", 90);

        On("Eye colour");
        Choose(51, "iris_left", "Left iris", Irises, 1);
        Choose(52, "iris_right", "Right iris", ["same as left", .. Irises]);
        Choose(53, "iris_pattern", "Iris pattern", IrisPatterns);
        Slide(54, "iris_light", "Iris lightness", "dark", "light");
        Slide(55, "iris_ring", "Dark outer ring", "none", "strong");
        Slide(56, "lashes", "Lashes", "short", "long");

        On("Hair");
        Choose(57, "hair", "Style", HairStyles, 2);
        Slide(58, "hair_length", "Length", "short", "long");
        Slide(59, "hair_volume", "Volume", "flat", "full");
        Choose(60, "hair_colour", "Colour", HairColours, 2);
        Choose(61, "hair_roots", "Root colour", ["same", .. HairColours]);
        Slide(62, "hair_root_length", "Root length", "none", "long", 60);
        Slide(63, "grey", "Grey hairs", "none", "all", 0);
        Slide(64, "brows", "Brow thickness", "thin", "thick");
        Choose(65, "beard", "Beard", Beards);
        Slide(601, "beard_length", "Beard length", "short", "long");
        Choose(602, "beard_colour", "Beard and brow colour", ["as the roots", .. HairColours]);
        Choose(600, "brow_shape", "Brow shape", BrowShapes);

        void Cloth(int id, string prefix, int fabric, int dye, int dye2)
        {
            Choose(id, $"{prefix}_fabric", "Fabric", Fabrics, fabric);
            Choose(id + 1, $"{prefix}_dye", "Colour", Dyes, dye);
            Choose(id + 2, $"{prefix}_dye2", "Second colour", Dyes, dye2);
            Choose(id + 3, $"{prefix}_pattern", "Pattern", Patterns);
            Slide(id + 4, $"{prefix}_wear", "Wear", "new", "well travelled", 50);
        }

        On("Shirt");
        Choose(66, "top", "Shirt", ["none", "worn", "worn with belt"], 1);
        Choose(801, "top_cut", "Cut", ["shirt or tunic", "knitted jumper"]);
        Choose(805, "pouch", "Pouch on the belt", ["none", "worn"]);
        Slide(67, "top_length", "Length", "hip", "ankle", 30);
        Slide(68, "top_sleeve", "Sleeves", "none", "full", 185);
        Slide(69, "top_fit", "Fit", "close", "loose", 90);
        Choose(70, "top_collar", "Collar", Collars, 1);
        Cloth(71, "top", 0, 0, 5);
        On("Trousers");
        Choose(76, "legs_on", "Trousers", ["none", "worn"], 1);
        Choose(802, "legs_cut", "Cut", ["trousers", "skirt"]);
        Slide(77, "legs_length", "Length", "knee", "ankle", 185);
        Slide(78, "legs_fit", "Fit", "close", "loose", 80);
        Cloth(79, "legs", 1, 3, 11);
        On("Coat");
        Choose(84, "coat", "Coat", ["none", "worn"], 0);
        Choose(803, "coat_cut", "Cut", ["coat", "cloak with hood"]);
        Slide(85, "coat_length", "Length", "hip", "ankle", 110);
        Slide(86, "coat_sleeve", "Sleeves", "none", "full", 195);
        Slide(87, "coat_fit", "Fit", "close", "loose", 90);
        Slide(88, "coat_open", "Front opening", "nearly closed", "wide", 60);
        Choose(89, "coat_collar", "Collar", Collars, 3);
        Cloth(90, "coat", 4, 7, 3);
        On("Boots");
        Choose(95, "boots", "Boots", ["none", "worn"], 1);
        Choose(804, "boots_cut", "Cut", ["laced boots", "low shoes"]);
        Slide(96, "boots_height", "Height", "ankle", "knee", 60);
        Choose(97, "boots_dye", "Colour", Dyes, 3);
        Slide(98, "boots_wear", "Wear", "new", "well travelled", 80);
        return all;
    }
}
