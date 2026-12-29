namespace MAO.CharacterLab.Model;

public enum FieldKind { Slider, Choice }

/// <summary>One entry of a character record. A slider runs 0 to 200; a centred one has 100 as "as the average body".</summary>
public sealed record Field(string Key, string Label, string Group, FieldKind Kind, int Max, int Default, string[] Options, string Low = "", string High = "");

/// <summary>
/// Everything a character record can hold, in one ordered list. The order is the layout of the text code, so an entry is
/// only ever changed together with a new format version.
/// </summary>
public static class Schema
{
    public const int SliderMax = 200, Middle = 100;

    public static readonly string[] Irises = ["deep brown", "brown", "amber brown", "hazel", "olive green", "grey green", "blue grey", "pale blue", "slate", "near black"];
    public static readonly string[] IrisPatterns = ["fine rays", "flower", "rings", "speckled"];
    public static readonly string[] HairStyles = ["none", "cropped", "side part", "shoulder length", "tied back", "coily, round", "coily, short", "locs",
        "buzz cut", "short with fringe", "swept back", "shaved sides", "bob with fringe", "wavy, short", "wavy, long", "long, straight", "curly", "curly, short sides", "bun", "one braid", "flat braids", "many braids"];
    public static readonly string[] HairColours = ["black", "black brown", "dark brown", "chestnut", "warm brown", "ash brown", "auburn", "copper", "dark blond", "straw", "grey", "white", "dyed blue", "dyed moss", "dyed wine"];
    public static readonly string[] Beards = ["none", "stubble", "short beard"];
    public static readonly string[] Fabrics = ["linen", "twill", "fulled wool", "knit", "waxed cloth", "leather"];
    public static readonly string[] Dyes = ["linen", "fleece", "grey wool", "brown wool", "root red", "rust", "weed yellow", "olive", "moss", "pale blue", "deep blue", "soot black"];
    public static readonly string[] Patterns = ["plain", "stripe", "check", "herringbone", "dots", "hem band"];
    public static readonly string[] Collars = ["round neck", "band", "high", "fold-down"];

    public static readonly IReadOnlyList<Field> Fields = Build();
    private static readonly Dictionary<string, int> ByKey = Fields.Select((f, i) => (f.Key, i)).ToDictionary(p => p.Key, p => p.i);

    public static int Index(string key) => ByKey.TryGetValue(key, out int i) ? i : throw new KeyNotFoundException($"no field '{key}'");

    public static bool Has(string key) => ByKey.ContainsKey(key);

    private static List<Field> Build()
    {
        var all = new List<Field>();
        string group = "";
        void Slide(string key, string label, string low, string high, int start = Middle) => all.Add(new(key, label, group, FieldKind.Slider, SliderMax, start, [], low, high));
        void Choose(string key, string label, string[] options, int start = 0) => all.Add(new(key, label, group, FieldKind.Choice, options.Length - 1, start, options));

        group = "Body";
        Slide("height", "Height", "short", "tall");
        Slide("body_type", "Body type", "feminine", "masculine");
        Slide("age", "Age", "young adult", "old", 20);
        Slide("torso_muscle", "Torso muscle", "soft", "strong");
        Slide("torso_weight", "Torso weight", "thin", "heavy", 90);
        Slide("arm_muscle", "Arm muscle", "soft", "strong");
        Slide("arm_weight", "Arm weight", "thin", "heavy", 90);
        Slide("leg_muscle", "Leg muscle", "soft", "strong");
        Slide("leg_weight", "Leg weight", "thin", "heavy", 90);
        Slide("shoulders", "Shoulders", "narrow", "wide");
        Slide("hips", "Hips", "narrow", "wide");
        Slide("waist", "Waist", "narrow", "wide");
        Slide("bust", "Chest fullness", "flat", "full");
        Slide("belly", "Belly", "flat", "round");
        Slide("legs", "Leg length", "short", "long");
        Slide("neck", "Neck", "slim", "broad");
        Slide("hands", "Hands", "small", "large");

        group = "Face";
        Slide("face_a", "Face base 1", "less", "more");
        Slide("face_b", "Face base 2", "less", "more");
        Slide("face_c", "Face base 3", "less", "more");
        Slide("face_width", "Face width", "narrow", "wide");
        Slide("face_length", "Face length", "short", "long");
        Slide("brow_height", "Brow height", "low", "high");
        Slide("brow_angle", "Brow angle", "falling", "rising");
        Slide("brow_ridge", "Brow ridge", "smooth", "strong");
        Slide("eye_size", "Eye size", "small", "large");
        Slide("eye_tilt", "Eye tilt", "down", "up");
        Slide("eye_spacing", "Eye spacing", "close", "wide");
        Slide("eye_fold", "Eyelid fold", "open", "covered");
        Slide("nose_width", "Nose width", "narrow", "wide");
        Slide("nose_length", "Nose length", "short", "long");
        Slide("nose_bridge", "Nose bridge", "dipped", "arched");
        Slide("nose_tip", "Nose tip", "down", "up");
        Slide("mouth_width", "Mouth width", "narrow", "wide");
        Slide("lips", "Lips", "thin", "full");
        Slide("jaw", "Jaw", "narrow", "square");
        Slide("chin", "Chin", "short", "long");
        Slide("cheekbones", "Cheekbones", "soft", "high");
        Slide("cheeks", "Cheeks", "hollow", "round");
        Slide("ears", "Ear size", "small", "large");
        Slide("ears_out", "Ears stand out", "flat", "out");
        Slide("uneven", "Unevenness", "none", "clear", 60);
        Choose("uneven_kind", "Unevenness kind", ["1", "2", "3", "4", "5", "6", "7", "8"]);

        group = "Skin";
        Slide("tone", "Skin tone", "very light", "very dark", 80);
        Slide("undertone", "Undertone", "cool", "warm");
        Slide("flush", "Flush", "none", "rosy", 80);
        Slide("freckles", "Freckles", "none", "many", 0);
        Slide("shine", "Shine", "matt", "shiny", 80);
        Slide("lines", "Lines", "none", "deep", 60);
        Slide("lip_colour", "Lip colour", "pale", "deep", 90);

        group = "Eyes";
        Choose("iris_left", "Left iris", Irises, 1);
        Choose("iris_right", "Right iris", ["same as left", .. Irises]);
        Choose("iris_pattern", "Iris pattern", IrisPatterns);
        Slide("iris_light", "Iris lightness", "dark", "light");
        Slide("iris_ring", "Dark outer ring", "none", "strong");
        Slide("lashes", "Lashes", "short", "long");

        group = "Hair";
        Choose("hair", "Style", HairStyles, 2);
        Slide("hair_length", "Length", "short", "long");
        Slide("hair_volume", "Volume", "flat", "full");
        Choose("hair_colour", "Colour", HairColours, 2);
        Choose("hair_roots", "Root colour", ["same", .. HairColours]);
        Slide("hair_root_length", "Root length", "none", "long", 60);
        Slide("grey", "Grey hairs", "none", "all", 0);
        Slide("brows", "Brow thickness", "thin", "thick");
        Choose("beard", "Beard", Beards);

        void Cloth(string prefix, string fabricLabel, int fabric, int dye, int dye2)
        {
            Choose($"{prefix}_fabric", fabricLabel, Fabrics, fabric);
            Choose($"{prefix}_dye", "Colour", Dyes, dye);
            Choose($"{prefix}_dye2", "Second colour", Dyes, dye2);
            Choose($"{prefix}_pattern", "Pattern", Patterns);
            Slide($"{prefix}_wear", "Wear", "new", "well travelled", 50);
        }

        group = "Shirt";
        Choose("top", "Shirt", ["none", "worn", "worn with belt"], 1);
        Slide("top_length", "Length", "hip", "ankle", 30);
        Slide("top_sleeve", "Sleeves", "none", "full", 185);
        Slide("top_fit", "Fit", "close", "loose", 90);
        Choose("top_collar", "Collar", Collars, 1);
        Cloth("top", "Fabric", 0, 0, 5);
        group = "Trousers";
        Choose("legs_on", "Trousers", ["none", "worn"], 1);
        Slide("legs_length", "Length", "knee", "ankle", 185);
        Slide("legs_fit", "Fit", "close", "loose", 80);
        Cloth("legs", "Fabric", 1, 3, 11);
        group = "Coat";
        Choose("coat", "Coat", ["none", "worn"], 0);
        Slide("coat_length", "Length", "hip", "ankle", 110);
        Slide("coat_sleeve", "Sleeves", "none", "full", 195);
        Slide("coat_fit", "Fit", "close", "loose", 90);
        Slide("coat_open", "Front opening", "nearly closed", "wide", 60);
        Choose("coat_collar", "Collar", Collars, 3);
        Cloth("coat", "Fabric", 4, 7, 3);
        group = "Boots";
        Choose("boots", "Boots", ["none", "worn"], 1);
        Slide("boots_height", "Height", "ankle", "knee", 60);
        Choose("boots_dye", "Colour", Dyes, 3);
        Slide("boots_wear", "Wear", "new", "well travelled", 80);
        return all;
    }
}
