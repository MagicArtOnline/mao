namespace MAO.CharacterLab.Model;

/// <summary>Ready people to start from. Words only describe; nothing here is a class, a rank or a real person.</summary>
public static class People
{
    public static readonly IReadOnlyList<(string Name, string Changes, Mark[] Marks)> All =
    [
        ("Bench worker", "body_type:20 age:30 height:92 tone:62 undertone:112 hair:4 hair_colour:6 iris_left:4 freckles:120 face_a:180 face_b:40 nose_tip:130 cheekbones:125 top_dye:0 top_sleeve:110 legs_dye:3 boots_height:40 face_length:120 nose_width:80 chin:85 eye_spacing:115 brow_angle:120", []),
        ("Walker", "body_type:175 age:50 height:125 torso_muscle:125 arm_muscle:125 leg_muscle:135 tone:78 hair:2 hair_colour:4 beard:1 iris_left:6 jaw:130 brow_ridge:125 face_b:180 top_dye:8 coat:1 coat_dye:7 coat_collar:3 coat_fabric:4 legs_dye:11 boots_height:110 face_width:120 nose_length:130 nose_width:115 chin:125 eye_size:80 mouth_width:120 lips:75", []),
        ("Night watcher", "body_type:150 age:70 height:110 tone:168 undertone:110 hair:6 hair_colour:0 beard:2 iris_left:0 lips:135 nose_width:135 cheekbones:130 face_c:180 face_a:40 top:1 top_fabric:3 top_collar:2 top_dye:10 top_length:15 coat:1 coat_fabric:2 coat_dye:2 coat_length:90 legs_dye:11 face_width:115 eye_spacing:120 nose_length:85 jaw:135 brow_height:80", []),
        ("Traveller", "body_type:35 age:95 height:85 torso_weight:120 arm_weight:120 leg_weight:125 tone:118 undertone:125 hair:3 hair_colour:1 grey:40 iris_left:1 face_c:180 nose_bridge:140 lines:90 top:2 top_length:165 top_fabric:2 top_dye:9 top_dye2:1 top_pattern:5 top_fit:110 legs_dye:3 face_length:130 nose_length:135 eye_tilt:75 lips:80 cheeks:75 eye_fold:130", []),
        ("Climber", "body_type:60 age:22 height:78 torso_muscle:150 arm_muscle:165 leg_muscle:150 torso_weight:60 arm_weight:60 leg_weight:65 tone:140 hair:7 hair_colour:0 iris_left:0 lips:130 nose_width:120 face_a:40 face_b:180 top_sleeve:0 top_dye:5 top_fit:40 top_collar:0 legs_dye:7 legs_fit:60 boots_height:30 face_width:85 cheekbones:145 eye_tilt:130 chin:80 eye_size:125 nose_bridge:75", [new(MarkKind.Tattoo, 5, 0, 94, 125, 71, 0, 0, 31), new(MarkKind.Scar, 0, 3, 86, 133, 71, 24, 0, 71)]),
        ("Baker", "body_type:165 age:85 height:98 torso_weight:182 arm_weight:165 leg_weight:160 belly:150 tone:48 flush:140 hair:1 hair_colour:8 beard:2 iris_left:7 cheeks:140 nose_width:120 top_pattern:1 top_dye:1 top_dye2:9 top_sleeve:105 top_fit:80 legs_dye:2 face_width:140 face_length:80 jaw:120 nose_tip:135 eye_size:80 ears:130 chin:80", []),
        ("Old gardener", "body_type:25 age:190 height:58 torso_muscle:70 torso_weight:85 tone:92 undertone:120 hair:4 hair_colour:2 grey:170 lines:150 iris_left:3 face_b:180 nose_length:120 ears:125 top_fabric:2 top_dye:4 top_length:60 legs_dye:8 legs_fit:120 boots_wear:150 face_width:85 lips:65 cheeks:60 nose_tip:70 chin:120 eye_size:85 mouth_width:85", []),
        ("Old sailor", "body_type:185 age:180 height:105 torso_muscle:120 arm_muscle:130 tone:152 hair:6 hair_colour:0 grey:180 beard:2 iris_left:0 lines:140 brow_ridge:135 nose_width:140 face_c:180 top_pattern:1 top_dye:1 top_dye2:10 coat:1 coat_dye:10 coat_fabric:2 coat_length:20 coat_collar:2 legs_dye:2 face_width:120 jaw:140 eye_size:75 brow_angle:70 cheeks:80 mouth_width:125", [new(MarkKind.Tattoo, 2, 2, 94, 118, 86, 0, 1, 149)]),
        ("Tall student", "body_type:100 age:15 height:190 torso_weight:45 arm_weight:45 leg_weight:45 torso_muscle:70 arm_muscle:65 leg_muscle:70 tone:30 undertone:80 hair:2 hair_colour:9 hair_length:150 iris_left:8 iris_right:4 freckles:60 nose_length:125 face_a:180 top_collar:3 top_dye:0 coat:1 coat_dye:3 coat_fabric:2 coat_collar:1 coat_length:140 legs_dye:10 face_width:70 face_length:140 nose_width:70 jaw:70 ears_out:150 lips:80 eye_spacing:85", []),
        ("Smith", "body_type:55 age:60 height:120 torso_muscle:170 arm_muscle:180 leg_muscle:150 torso_weight:125 arm_weight:110 leg_weight:115 shoulders:130 tone:182 undertone:95 hair:5 hair_colour:0 hair_length:80 iris_left:9 lips:140 nose_width:145 cheekbones:130 face_c:180 top_sleeve:70 top_dye:2 top:2 legs_dye:11 legs_fabric:5 face_width:120 jaw:130 eye_spacing:125 brow_height:125 cheeks:115", [new(MarkKind.Tattoo, 3, 1, 94, 71, 78, 0, 0, 24), new(MarkKind.Scar, 2, 2, 118, 110, 94, 0, 0, 94)]),
        ("Weaver", "body_type:120 age:45 height:88 torso_weight:75 tone:98 undertone:130 hair:3 hair_colour:0 hair_length:40 iris_left:0 eye_fold:170 eye_tilt:120 nose_bridge:80 face_a:180 face_c:180 top_pattern:3 top_dye:6 top_dye2:3 top_length:70 top_collar:1 legs_fit:150 legs_dye:10 face_width:110 nose_width:105 eye_spacing:115 cheekbones:135 chin:85 lips:110 face_length:85", []),
        ("Herder", "body_type:140 age:110 height:115 torso_weight:100 tone:108 undertone:140 hair:2 hair_colour:1 hair_length:60 grey:50 beard:2 iris_left:2 nose_bridge:160 nose_length:125 brow_ridge:120 lines:90 face_b:180 top:2 top_fabric:2 top_dye:5 top_pattern:2 top_dye2:3 top_length:80 coat:0 legs_dye:3 boots_height:140 face_length:125 eye_spacing:80 cheekbones:125 jaw:110 brow_height:75 nose_tip:75", []),
        ("Lantern maker", "body_type:15 age:55 height:108 torso_weight:165 arm_weight:155 leg_weight:170 bust:135 hips:130 tone:128 undertone:118 hair:5 hair_colour:2 hair_length:130 iris_left:1 lips:140 cheeks:130 nose_width:125 face_a:180 top_length:100 top_dye:4 top_fit:130 top_fabric:0 top_pattern:4 top_dye2:0 top_collar:0 legs_dye:11 face_width:130 face_length:85 nose_length:80 nose_tip:125 eye_size:120 jaw:80 mouth_width:120", []),
        ("Runner", "body_type:80 age:18 height:102 torso_weight:50 arm_weight:55 leg_weight:55 torso_muscle:110 leg_muscle:140 tone:18 undertone:70 flush:120 freckles:170 hair:1 hair_length:150 hair_colour:7 iris_left:5 face_width:85 chin:115 top_sleeve:60 top_dye:9 top_collar:0 top_fit:50 legs_length:60 legs_dye:7 boots_height:10 nose_tip:140 nose_length:75 eye_spacing:125 mouth_width:85 eye_tilt:75 cheeks:80 brow_height:125", [new(MarkKind.Tattoo, 1, 12, 86, 133, 86, 0, 0, 16)]),
    ];

    public static CharacterRecord Person(int index)
    {
        var record = new CharacterRecord();
        foreach (string pair in All[index].Changes.Split(' '))
        {
            string[] parts = pair.Split(':');
            record[parts[0]] = int.Parse(parts[1], System.Globalization.CultureInfo.InvariantCulture);
        }
        foreach (Mark mark in All[index].Marks) record.AddMark(mark);
        return record;
    }
}

/// <summary>Makes a new person. Everything varies on its own (skin says nothing about hair or face); most values stay near the middle.</summary>
public static class Randomiser
{
    /// <summary>Changes one group, or all of them when the group is null. The same seed gives the same person.</summary>
    public static CharacterRecord Next(CharacterRecord from, int seed, string? group = null)
    {
        var random = new Random(seed);
        CharacterRecord r = from.Copy();
        // the sum of three chances: near the middle often, near the ends seldom
        int Near(double middle, double reach) => (int)Math.Clamp(middle + reach * (random.NextDouble() + random.NextDouble() + random.NextDouble() - 1.5) / 1.5, 0, Schema.SliderMax);
        int Even(int low, int high) => random.Next(low, high + 1);
        int Pick(params int[] from) => from[random.Next(from.Length)];
        bool On(string name) => group is null || group == name;

        if (On("Body"))
        {
            r["body_type"] = random.NextDouble() < 0.15 ? Even(70, 130) : random.Next(2) == 0 ? Even(0, 60) : Even(140, 200);
            r["age"] = Even(0, 200);
            r["height"] = Near(82 + 0.18 * r["body_type"], 95);
            int muscle = Near(95, 100), weight = Near(95, 110);
            foreach (string part in new[] { "torso", "arm", "leg" })
            {
                r[$"{part}_muscle"] = Near(muscle, 30);
                r[$"{part}_weight"] = Near(weight, 25);
            }
            foreach (string key in new[] { "shoulders", "hips", "waist", "bust", "belly", "legs", "neck", "hands" }) r[key] = Near(100, 80);
        }
        if (On("Face"))
        {
            foreach (string key in new[] { "face_a", "face_b", "face_c" }) r[key] = Even(20, 180);
            foreach (Field f in Schema.Fields.Where(f => f.Group == "Face" && f.Kind == FieldKind.Slider && !f.Key.StartsWith("face_a") && !f.Key.StartsWith("face_b") && !f.Key.StartsWith("face_c")))
                r[f.Key] = Near(f.Key == "uneven" ? 60 : 100, f.Key == "uneven" ? 60 : 85);
            r["uneven_kind"] = random.Next(8);
        }
        if (On("Skin"))
        {
            r["tone"] = Even(0, 200);
            r["undertone"] = Near(100, 90);
            r["flush"] = Near(80, 80);
            r["freckles"] = random.NextDouble() < 0.3 ? Even(30, 170) : 0;
            r["shine"] = Near(80, 50);
            r["lines"] = Near(40 + 0.5 * r["age"], 40);
            r["lip_colour"] = Near(90, 80);
        }
        if (On("Eyes"))
        {
            r["iris_left"] = random.NextDouble() < 0.6 ? Pick(0, 0, 1, 1, 2, 9) : random.Next(Schema.Irises.Length);
            r["iris_right"] = random.NextDouble() < 0.04 ? random.Next(1, Schema.Irises.Length + 1) : 0;
            r["iris_pattern"] = random.Next(Schema.IrisPatterns.Length);
            r["iris_light"] = Near(100, 70);
            r["iris_ring"] = Near(100, 90);
            r["lashes"] = Near(100, 90);
        }
        if (On("Hair"))
        {
            r["hair"] = random.NextDouble() < 0.06 ? 0 : random.Next(1, Schema.HairStyles.Length);
            r["hair_length"] = Near(100, 100);
            r["hair_volume"] = Near(95, 90);
            r["hair_colour"] = random.NextDouble() < 0.07 ? random.Next(10, Schema.HairColours.Length) : Pick(0, 0, 0, 1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 8, 9);
            r["hair_roots"] = r["hair_colour"] >= 12 ? Pick(2, 3, 4) : 0;
            r["hair_root_length"] = Even(20, 120);
            r["grey"] = r["age"] > 90 ? Near(r["age"] - 40, 70) : 0;
            r["brows"] = Near(100, 80);
            r["beard"] = r["body_type"] > 120 && random.NextDouble() < 0.5 ? Even(1, 2) : 0;
        }
        void Cloth(string key, params int[] fabrics)
        {
            r[$"{key}_fabric"] = Pick(fabrics);
            r[$"{key}_dye"] = random.Next(Schema.Dyes.Length);
            r[$"{key}_dye2"] = random.Next(Schema.Dyes.Length);
            r[$"{key}_pattern"] = random.NextDouble() < 0.6 ? 0 : random.Next(1, Schema.Patterns.Length);
            r[$"{key}_wear"] = Even(0, 140);
            r[$"{key}_fit"] = Near(95, 90);
        }
        if (On("Shirt"))
        {
            r["top"] = random.NextDouble() < 0.3 ? 2 : 1;
            r["top_length"] = random.NextDouble() < 0.25 ? Even(90, 190) : Even(0, 70);
            r["top_sleeve"] = Pick(0, 60, 110, 180, 190, 200);
            r["top_collar"] = random.Next(4);
            Cloth("top", 0, 0, 1, 2, 3);
        }
        if (On("Trousers"))
        {
            r["legs_on"] = 1;
            r["legs_length"] = random.NextDouble() < 0.15 ? Even(20, 80) : Even(170, 200);
            Cloth("legs", 0, 1, 1, 2, 5);
        }
        if (On("Coat"))
        {
            r["coat"] = random.NextDouble() < 0.4 ? 1 : 0;
            r["coat_length"] = Even(10, 170);
            r["coat_sleeve"] = Pick(0, 190, 195, 200);
            r["coat_open"] = Near(80, 80);
            r["coat_collar"] = random.Next(1, 4);
            Cloth("coat", 1, 2, 4, 4, 5);
        }
        if (On("Boots"))
        {
            r["boots"] = 1;
            r["boots_height"] = Even(0, 170);
            r["boots_dye"] = Pick(3, 3, 5, 11, 7);
            r["boots_wear"] = Even(10, 170);
        }
        return r;
    }
}

/// <summary>Steps back and forward through a character's changes. Quick changes of one entry count as one step.</summary>
public sealed class History
{
    public const int MaxSteps = 200;
    private readonly List<CharacterRecord> _steps = [];
    private int _at;
    private string _last = "";

    public History(CharacterRecord start) => _steps.Add(start.Copy());

    public CharacterRecord Current => _steps[_at];
    public bool CanUndo => _at > 0;
    public bool CanRedo => _at + 1 < _steps.Count;

    /// <summary>Records a change. "What" names it: a slider that is still being pulled replaces its own last step.</summary>
    public void Push(CharacterRecord record, string what)
    {
        if (what != "" && what == _last && !CanRedo && _at > 0) { _steps[_at] = record.Copy(); return; }
        _steps.RemoveRange(_at + 1, _steps.Count - _at - 1);
        _steps.Add(record.Copy());
        if (_steps.Count > MaxSteps) _steps.RemoveAt(0);
        _at = _steps.Count - 1;
        _last = what;
    }

    /// <summary>Ends a pull, so the next change of the same entry is a step of its own.</summary>
    public void Rest() => _last = "";

    public CharacterRecord Undo() { if (CanUndo) _at--; _last = ""; return Current; }

    public CharacterRecord Redo() { if (CanRedo) _at++; _last = ""; return Current; }
}
