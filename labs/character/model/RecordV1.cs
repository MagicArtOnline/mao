namespace MAO.CharacterLab.Model;

/// <summary>
/// The first version of the record, frozen: its entries in code order with their largest values, and how they read today.
/// Most sliders reach further now, so an old value moves towards the middle by the same amount and the person looks as before.
/// Nothing here follows later changes of the schema.
/// </summary>
public static class RecordV1
{
    public const string Name = "mao.lab.character/1", CodeStart = "MAOC1.";

    public static readonly IReadOnlyList<(string Key, int Max)> Entries =
    [
        .. "height body_type age torso_muscle torso_weight arm_muscle arm_weight leg_muscle leg_weight shoulders hips waist bust belly legs neck hands "
            .Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(k => (k, 200)),
        .. "face_a face_b face_c face_width face_length brow_height brow_angle brow_ridge eye_size eye_tilt eye_spacing eye_fold nose_width nose_length nose_bridge nose_tip mouth_width lips jaw chin cheekbones cheeks ears ears_out uneven"
            .Split(' ').Select(k => (k, 200)),
        ("uneven_kind", 7), ("tone", 200), ("undertone", 200), ("flush", 200), ("freckles", 200), ("shine", 200), ("lines", 200), ("lip_colour", 200),
        ("iris_left", 9), ("iris_right", 10), ("iris_pattern", 3), ("iris_light", 200), ("iris_ring", 200), ("lashes", 200),
        ("hair", 7), ("hair_length", 200), ("hair_volume", 200), ("hair_colour", 14), ("hair_roots", 15), ("hair_root_length", 200), ("grey", 200), ("brows", 200), ("beard", 2),
        ("top", 2), ("top_length", 200), ("top_sleeve", 200), ("top_fit", 200), ("top_collar", 3), ("top_fabric", 5), ("top_dye", 11), ("top_dye2", 11), ("top_pattern", 5), ("top_wear", 200),
        ("legs_on", 1), ("legs_length", 200), ("legs_fit", 200), ("legs_fabric", 5), ("legs_dye", 11), ("legs_dye2", 11), ("legs_pattern", 5), ("legs_wear", 200),
        ("coat", 1), ("coat_length", 200), ("coat_sleeve", 200), ("coat_fit", 200), ("coat_open", 200), ("coat_collar", 3), ("coat_fabric", 5), ("coat_dye", 11), ("coat_dye2", 11), ("coat_pattern", 5), ("coat_wear", 200),
        ("boots", 1), ("boots_height", 200), ("boots_dye", 11), ("boots_wear", 200),
    ];

    /// <summary>The share of today's reach that the old reach was, below and above the middle.</summary>
    private static readonly Dictionary<string, (float Less, float More)> Reach = new()
    {
        ["face_width"] = (0.692f, 0.692f), ["face_length"] = (0.75f, 0.75f), ["brow_height"] = (0.7f, 0.6f), ["brow_angle"] = (0.7f, 0.7f),
        ["brow_ridge"] = (0.625f, 0.778f), ["eye_size"] = (0.5f, 0.563f), ["eye_tilt"] = (0.458f, 0.542f), ["eye_spacing"] = (0.4f, 0.563f),
        ["eye_fold"] = (0.857f, 0.75f), ["nose_width"] = (0.706f, 0.765f), ["nose_length"] = (0.688f, 0.688f), ["nose_bridge"] = (0.7f, 0.75f),
        ["nose_tip"] = (0.786f, 0.6f), ["mouth_width"] = (0.625f, 0.625f), ["lips"] = (0.722f, 0.667f), ["jaw"] = (0.722f, 0.722f),
        ["chin"] = (0.706f, 0.8f), ["cheekbones"] = (0.7f, 0.833f), ["cheeks"] = (0.706f, 0.765f), ["ears"] = (0.667f, 0.667f), ["ears_out"] = (0.667f, 0.667f),
    };

    /// <summary>Puts one old value into a record of today.</summary>
    public static void Put(CharacterRecord record, int entry, int value)
    {
        (string key, int max) = Entries[entry];
        if (value < 0 || value > max) throw new RecordException($"value {value} of '{key}' is outside 0 to {max}");
        record[key] = Today(key, value);
        // the cheeks used to take the weight of the face with them
        if (key == "cheeks") record["face_weight"] = (int)MathF.Round(100 + (value - 100) * 0.2f);
    }

    public static int Today(string key, int value)
    {
        if (key == "height") return Schema.HeightOf(value < 100 ? 1.55f + 0.0017f * value : 1.72f + 0.0023f * (value - 100));
        if (!Reach.TryGetValue(key, out (float Less, float More) reach)) return value;
        return (int)MathF.Round(100 + (value - 100) * (value < 100 ? reach.Less : reach.More));
    }
}
