namespace MAO.CharacterLab.Model;

/// <summary>Ready people to start from. Words only describe; nothing here is a class, a rank or a real person.</summary>
public static class People
{
    public static readonly IReadOnlyList<(string Name, string Changes, Mark[] Marks)> All =
    [
        ("Bench worker", "face_one:19 face_two:6 face_mix:50 rest_mouth:125 body_type:20 age:30 height:79 tone:62 undertone:112 hair:4 hair_colour:6 iris_left:4 freckles:120 face_a:180 face_b:40 nose_tip:127 cheekbones:132 top_dye:0 top_sleeve:110 legs_dye:3 boots_height:40 face_length:122 nose_width:79 chin:84 eye_spacing:112 brow_angle:121 stance:0 pouch:1 top:2", []),
        ("Walker", "face_one:12 face_two:4 face_mix:40 rest_brow:85 body_type:175 age:50 height:101 torso_muscle:125 arm_muscle:125 leg_muscle:135 tone:78 hair:2 hair_colour:4 beard:1 iris_left:6 jaw:132 brow_ridge:139 face_b:180 top_dye:8 coat:1 coat_dye:7 coat_collar:3 coat_fabric:4 legs_dye:11 boots_height:110 face_width:121 nose_length:131 nose_width:117 chin:130 eye_size:85 mouth_width:119 lips:73 stance:1 coat_cut:1 coat_length:150", []),
        ("Night watcher", "face_one:3 face_two:18 face_mix:50 rest_lids:85 body_type:150 age:70 height:90 tone:168 undertone:110 hair:6 hair_colour:0 beard:2 iris_left:0 lips:135 nose_width:140 cheekbones:137 face_c:180 face_a:40 top:1 top_fabric:3 top_collar:2 top_dye:10 top_length:15 coat:1 coat_fabric:2 coat_dye:2 coat_length:90 legs_dye:11 face_width:115 eye_spacing:117 nose_length:85 jaw:138 brow_height:79 stance:2 top_cut:1", []),
        ("Traveller", "face_one:1 face_two:20 face_mix:60 rest_mouth:115 body_type:35 age:95 height:75 torso_weight:120 arm_weight:120 leg_weight:125 tone:118 undertone:125 hair:3 hair_colour:1 grey:40 iris_left:1 face_c:180 nose_bridge:145 lines:90 top:2 top_length:165 top_fabric:2 top_dye:9 top_dye2:1 top_pattern:5 top_fit:110 legs_dye:3 face_length:134 nose_length:136 eye_tilt:83 lips:78 cheeks:73 face_weight:92 eye_fold:134 stance:0 pouch:1", []),
        ("Climber", "face_one:14 face_two:26 face_mix:50 rest_brow:110 body_type:60 age:22 height:72 torso_muscle:150 arm_muscle:165 leg_muscle:150 torso_weight:60 arm_weight:60 leg_weight:65 tone:140 hair:7 hair_colour:0 iris_left:0 lips:130 nose_width:123 face_a:40 face_b:180 top_sleeve:0 top_dye:5 top_fit:40 top_collar:0 legs_dye:7 legs_fit:60 boots_height:30 face_width:85 cheekbones:157 eye_tilt:124 chin:79 eye_size:121 nose_bridge:73 stance:1 boots_cut:1", [new(MarkKind.Tattoo, 5, 0, 94, 125, 71, 0, 0, 31), new(MarkKind.Scar, 0, 3, 86, 133, 71, 24, 0, 71)]),
        ("Baker", "face_one:11 face_two:9 face_mix:50 rest_mouth:150 body_type:165 age:85 height:82 torso_weight:182 arm_weight:165 leg_weight:160 belly:150 tone:48 flush:140 hair:1 hair_colour:8 beard:2 iris_left:7 cheeks:146 face_weight:112 nose_width:123 top_pattern:1 top_dye:1 top_dye2:9 top_sleeve:105 top_fit:80 legs_dye:2 face_width:142 face_length:78 jaw:122 nose_tip:131 eye_size:85 ears:130 chin:79 stance:2 top_length:60 top:2", []),
        ("Old gardener", "face_one:17 face_two:24 face_mix:60 rest_mouth:135 uneven:110 body_type:25 age:190 height:61 torso_muscle:70 torso_weight:85 tone:92 undertone:120 hair:4 hair_colour:2 grey:170 lines:150 iris_left:3 face_b:180 nose_length:121 ears:125 top_fabric:2 top_dye:4 top_length:60 legs_dye:8 legs_fit:120 boots_wear:150 face_width:85 lips:62 cheeks:58 face_weight:88 nose_tip:55 chin:124 eye_size:89 mouth_width:86 stance:0 legs_cut:1 top_cut:1 legs_fabric:0 legs_length:190", []),
        ("Old sailor", "face_one:28 face_two:13 face_mix:40 uneven:120 rest_brow:80 body_type:185 age:180 height:87 torso_muscle:120 arm_muscle:130 tone:152 hair:6 hair_colour:0 grey:180 beard:2 iris_left:0 lines:140 brow_ridge:151 nose_width:146 face_c:180 top_pattern:1 top_dye:1 top_dye2:10 coat:1 coat_dye:10 coat_fabric:2 coat_length:20 coat_collar:2 legs_dye:2 face_width:121 jaw:143 eye_size:81 brow_angle:68 cheeks:79 face_weight:94 mouth_width:124 stance:2", [new(MarkKind.Tattoo, 2, 2, 94, 118, 86, 0, 1, 149)]),
        ("Tall student", "face_one:24 face_two:1 face_mix:50 rest_lids:120 body_type:100 age:15 height:147 torso_weight:45 arm_weight:45 leg_weight:45 torso_muscle:70 arm_muscle:65 leg_muscle:70 tone:30 undertone:80 hair:2 hair_colour:9 hair_length:150 iris_left:8 iris_right:4 freckles:60 nose_length:126 face_a:180 top_collar:3 top_dye:0 coat:1 coat_dye:3 coat_fabric:2 coat_collar:1 coat_length:170 legs_dye:10 face_width:69 face_length:145 nose_width:68 jaw:68 ears_out:150 lips:78 eye_spacing:91 stance:0 boots_cut:1 coat_cut:1 legs_length:200", []),
        ("Smith", "face_one:7 face_two:21 face_mix:60 rest_mouth:110 body_type:55 age:60 height:97 torso_muscle:170 arm_muscle:180 leg_muscle:150 torso_weight:125 arm_weight:110 leg_weight:115 shoulders:130 tone:182 undertone:95 hair:5 hair_colour:0 hair_length:80 iris_left:9 lips:140 nose_width:152 cheekbones:137 face_c:180 top_sleeve:70 top_dye:2 top:2 legs_dye:11 legs_fabric:5 face_width:121 jaw:132 eye_spacing:121 brow_height:123 cheeks:117 face_weight:104 stance:1", [new(MarkKind.Tattoo, 3, 1, 94, 71, 78, 0, 0, 24), new(MarkKind.Scar, 2, 2, 118, 110, 94, 0, 0, 94)]),
        ("Weaver", "face_one:25 face_two:14 face_mix:60 rest_mouth:110 body_type:120 age:45 height:77 torso_weight:75 tone:98 undertone:130 hair:3 hair_colour:0 hair_length:40 iris_left:0 eye_fold:171 eye_tilt:116 nose_bridge:79 face_a:180 face_c:180 top_pattern:3 top_dye:6 top_dye2:3 top_length:70 top_collar:1 legs_fit:150 legs_dye:10 face_width:110 nose_width:106 eye_spacing:112 cheekbones:143 chin:84 lips:110 face_length:84 stance:1 boots_cut:1 legs_cut:1 legs_length:180", []),
        ("Herder", "face_one:13 face_two:8 face_mix:50 rest_lids:80 body_type:140 age:110 height:94 torso_weight:100 tone:108 undertone:140 hair:2 hair_colour:1 hair_length:60 grey:50 beard:2 iris_left:2 nose_bridge:168 nose_length:126 brow_ridge:130 lines:90 face_b:180 top:2 top_fabric:2 top_dye:5 top_pattern:2 top_dye2:3 top_length:80 coat:0 legs_dye:3 boots_height:140 face_length:128 eye_spacing:88 cheekbones:132 jaw:111 brow_height:73 nose_tip:62 stance:2 pouch:1", []),
        ("Lantern maker", "face_one:30 face_two:7 face_mix:60 rest_mouth:140 body_type:15 age:55 height:89 torso_weight:165 arm_weight:155 leg_weight:170 bust:135 hips:130 tone:128 undertone:118 hair:5 hair_colour:2 hair_length:130 iris_left:1 lips:140 cheeks:134 face_weight:109 nose_width:129 face_a:180 top_length:100 top_dye:4 top_fit:130 top_fabric:0 top_pattern:4 top_dye2:0 top_collar:0 legs_dye:11 face_width:131 face_length:84 nose_length:79 nose_tip:123 eye_size:117 jaw:78 mouth_width:119 stance:0 boots_cut:1", []),
        ("Runner", "face_one:16 face_two:19 face_mix:50 rest_brow:115 body_type:80 age:18 height:84 torso_weight:50 arm_weight:55 leg_weight:55 torso_muscle:110 leg_muscle:140 tone:18 undertone:70 flush:120 freckles:170 hair:1 hair_length:150 hair_colour:7 iris_left:5 face_width:85 chin:118 top_sleeve:60 top_dye:9 top_collar:0 top_fit:50 legs_length:60 legs_dye:7 boots_height:10 nose_tip:136 nose_length:74 eye_spacing:121 mouth_width:86 eye_tilt:83 cheeks:79 face_weight:94 brow_height:123 stance:1 boots_cut:1", [new(MarkKind.Tattoo, 1, 12, 86, 133, 86, 0, 0, 16)]),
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
    /// <summary>The group changed for these pages; null changes all. Pages the player has locked stay as they are.</summary>
    public static CharacterRecord Next(CharacterRecord from, int seed, string? group = null, IReadOnlySet<string>? locked = null)
    {
        var random = new Random(seed);
        CharacterRecord r = from.Copy();
        // the sum of three chances: near the middle often, near the ends seldom
        int Near(double middle, double reach) => (int)Math.Clamp(middle + reach * (random.NextDouble() + random.NextDouble() + random.NextDouble() - 1.5) / 1.5, 0, Schema.SliderMax);
        int Even(int low, int high) => random.Next(low, high + 1);
        int Pick(params int[] from) => from[random.Next(from.Length)];
        bool On(string name) => (group is null || group == name) && locked?.Contains(name) != true;
        // the shape entries of a page: the first ones often, the detailed ones only here and there, so no face is all extremes
        void Shape(string page, double reach, params string[] except)
        {
            foreach (Field f in Schema.Fields.Where(f => f.Group == page && f.Kind == FieldKind.Slider && !f.IsRight && !except.Contains(f.Key)))
            {
                bool change = !f.Detail || random.NextDouble() < 0.3;
                r[f.Key] = change ? Near(100, f.Detail ? 0.7 * reach : reach) : Schema.Middle;
                if (f.Right is { } right) r[right] = Schema.Middle;
            }
        }

        if (On("Build"))
        {
            r["body_type"] = random.NextDouble() < 0.15 ? Even(70, 130) : random.Next(2) == 0 ? Even(0, 60) : Even(140, 200);
            r["age"] = Even(0, 200);
            r["height"] = Near(65 + 0.17 * r["body_type"], 75);
            r["torso_muscle"] = Near(95, 100);
            r["torso_weight"] = Near(95, 110);
        }
        foreach ((string page, string limb) in new[] { ("Arms", "arm"), ("Legs", "leg") })
            if (On(page)) (r[$"{limb}_muscle"], r[$"{limb}_weight"]) = (Near(r["torso_muscle"], 30), Near(r["torso_weight"], 25));
        foreach (string page in new[] { "Neck", "Chest and back", "Belly and waist", "Hips and bottom", "Arms", "Hands", "Legs", "Feet" })
            if (On(page)) Shape(page, 70, "arm_muscle", "arm_weight", "leg_muscle", "leg_weight");
        foreach (string page in new[] { "Head", "Forehead and brows", "Eyes", "Nose", "Mouth", "Cheeks", "Jaw and chin", "Ears" })
            if (On(page)) Shape(page, 75);
        if (On("Face"))
        {
            foreach (string key in new[] { "face_a", "face_b", "face_c" }) r[key] = Even(20, 180);
            r["face_width"] = Near(100, 75);
            r["face_length"] = Near(100, 80);
            r["uneven"] = Near(60, 60);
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
        if (On("Eye colour"))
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
            Cloth("top", 0, 0, 1, 2);
            r["top_cut"] = random.NextDouble() < 0.25 ? 1 : 0;
            if (r["top_cut"] == 1) (r["top"], r["top_fabric"]) = (1, 3);
            r["pouch"] = r["top"] == 2 ? random.Next(2) : 0;
        }
        if (On("Trousers"))
        {
            r["legs_on"] = 1;
            r["legs_length"] = random.NextDouble() < 0.15 ? Even(20, 80) : Even(170, 200);
            Cloth("legs", 0, 1, 1, 2, 5);
            r["legs_cut"] = random.NextDouble() < 0.25 ? 1 : 0;
        }
        if (On("Coat"))
        {
            r["coat"] = random.NextDouble() < 0.4 ? 1 : 0;
            r["coat_length"] = Even(10, 170);
            r["coat_sleeve"] = Pick(0, 190, 195, 200);
            r["coat_open"] = Near(80, 80);
            r["coat_collar"] = random.Next(1, 4);
            Cloth("coat", 1, 2, 4, 4, 5);
            r["coat_cut"] = random.NextDouble() < 0.4 ? 1 : 0;
        }
        if (On("Boots"))
        {
            r["boots"] = 1;
            r["boots_cut"] = random.NextDouble() < 0.35 ? 1 : 0;
            r["boots_height"] = Even(0, 170);
            r["boots_dye"] = Pick(3, 3, 5, 11, 7);
            r["boots_wear"] = Even(10, 170);
        }
        if (On("Face"))
        {
            r["face_one"] = Even(1, Faces.Count);
            r["face_two"] = Even(1, Faces.Count);
            r["face_mix"] = Even(0, 100);
            r["face_strength"] = Near(100, 60);
            foreach (string key in new[] { "shape_from", "eyes_from", "nose_from", "mouth_from", "ears_from" }) r[key] = random.NextDouble() < 0.15 ? Even(1, Faces.Count) : 0;
            foreach (string key in new[] { "rest_mouth", "rest_brow", "rest_lids" }) r[key] = Near(108, 70);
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
