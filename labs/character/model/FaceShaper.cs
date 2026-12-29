using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>
/// Makes the new head of one person: carried by the old head with all its sliders, then the chosen faces, unevenness and resting
/// look; at the end lids are laid back on the eyes and the lips closed, whatever was chosen.
/// </summary>
public static class FaceShaper
{
    /// <summary>What the middle and the end of "how much of the faces" stand for.</summary>
    private const float Usual = 0.95f, Strongest = 1.5f;

    /// <summary>The parts of a face that can come from different faces. The rest of the head goes with the jaw and cheeks.</summary>
    private enum Of { Rest, Eyes, Nose, Mouth, Ears }

    private static readonly (Of Part, string Key)[] Parts = [(Of.Rest, "shape_from"), (Of.Eyes, "eyes_from"), (Of.Nose, "nose_from"), (Of.Mouth, "mouth_from"), (Of.Ears, "ears_from")];

    /// <summary>The whole body with its head, the two eyeballs, and how far each lid point must go to close the eye.</summary>
    public static (Vector3[] Points, Vector4[] Eyes) Build(BodyData body, CharacterRecord r, Vector3[] old)
    {
        FaceData face = body.Face;
        var all = new Vector3[body.FaceFirst + face.PointCount];
        old.CopyTo(all, 0);
        var at = new Vector3[face.PointCount];
        Parallel.For(0, at.Length, i =>
        {
            Vector3 p = face.Home[i] + face.Offset[i];
            for (int k = face.ShareStart[i]; k < face.ShareStart[i + 1]; k++) p += (old[face.ShareIndex[k]] - body.Reference[face.ShareIndex[k]]) * face.ShareWeight[k];
            at[i] = p;
        });
        var eyes = new Vector4[2];
        for (int e = 0; e < 2; e++)
        {
            int[] ring = e == 0 ? body.EyeLeft : body.EyeRight;
            (Vector3 was, float wasWide) = Ball(body.Reference, ring);
            (Vector3 now, float wide) = Ball(old, ring);
            Vector4 own = face.Eyes[e];
            eyes[e] = own with { W = own.W * wide / wasWide } + new Vector4(now - was, 0);
        }
        AddFaces(face, r, at, eyes);
        AddUnevenness(face, r, at);
        Shift(face, at, Soft, Softness(r));
        AddAge(face, r, at);
        OpenLids(face, at, 1 + 0.06f * Softness(r));
        AddResting(face, r, at);
        SeatLids(face, at, eyes);
        CloseLips(face, at);
        at.CopyTo(all, body.FaceFirst);
        return (all, eyes);
    }

    private static (Vector3 Centre, float Radius) Ball(Vector3[] at, int[] ring)
    {
        Vector3 centre = default;
        foreach (int p in ring) centre += at[p];
        centre /= ring.Length;
        return (centre, ring.Average(p => Vector3.Distance(centre, at[p])));
    }

    /// <summary>How much a place on the average head belongs to eyes, nose, mouth and ears. The shares of a place sum to at most 1.</summary>
    private static (float Eyes, float Nose, float Mouth, float Ears) PartsAt(Vector3 p)
    {
        float x = Math.Abs(p.X), front = FaceMap.Smooth(0.080f, 0.105f, p.Z);
        float Round(float cx, float cy, float rx, float ry) => FaceMap.Smooth(1.45f, 0.75f, MathF.Sqrt((x - cx) * (x - cx) / (rx * rx) + (p.Y - cy) * (p.Y - cy) / (ry * ry)));
        float eyes = front * Round(FaceMap.EyeX, 0.733f, 0.026f, 0.020f), nose = front * Round(0, 0.703f, 0.021f, 0.028f), mouth = front * Round(0, 0.6605f, 0.032f, 0.017f);
        float ears = FaceMap.Smooth(0.066f, 0.073f, x) * FaceMap.Smooth(0.672f, 0.682f, p.Y) * FaceMap.Smooth(0.770f, 0.760f, p.Y);
        float sum = Math.Max(1, eyes + nose + mouth);
        return (eyes / sum, nose / sum, mouth / sum, ears);
    }

    private static readonly Dictionary<FaceData, (float Eyes, float Nose, float Mouth, float Ears)[]> Known = [];

    private static (float Eyes, float Nose, float Mouth, float Ears)[] PartsOf(FaceData face)
    {
        lock (Known) return Known.TryGetValue(face, out var known) ? known : Known[face] = [.. face.Home.Select((p, i) => face.Kind[i] == 0 ? PartsAt(p) : (0, 0, 1, 0))];
    }

    private static void AddFaces(FaceData face, CharacterRecord r, Vector3[] at, Vector4[] eyes)
    {
        float strength = r.Unit("face_strength") is var s && s < 0.5f ? 2 * s * Usual : float.Lerp(Usual, Strongest, 2 * s - 1), second = r.Unit("face_mix");
        (float Share, int Face)[] whole = [(1 - second, r["face_one"]), (second, r["face_two"])];
        var parts = PartsOf(face);
        foreach ((Of part, string key) in Parts)
        {
            (float Share, int Face)[] from = r[key] > 0 ? [(1, r[key])] : whole;
            foreach ((float share, int number) in from)
            {
                if (share <= 0 || number == 0) continue;
                (Vector3[] moves, Vector4[] ball) = Faces.Of(face, number);
                float much = share * strength;
                for (int i = 0; i < at.Length; i++)
                {
                    var p = parts[i];
                    at[i] += moves[i] * (much * part switch { Of.Eyes => p.Eyes, Of.Nose => p.Nose, Of.Mouth => p.Mouth, Of.Ears => p.Ears, _ => 1 - p.Eyes - p.Nose - p.Mouth - p.Ears });
                }
                if (part == Of.Eyes) for (int e = 0; e < 2; e++) eyes[e] += ball[e] * much;
            }
        }
    }

    /// <summary>No face is the same on both sides: a second face adds a little on one side and takes as much away on the other.</summary>
    private static void AddUnevenness(FaceData face, CharacterRecord r, Vector3[] at)
    {
        float much = 0.32f * r.Unit("uneven");
        if (much <= 0) return;
        (Vector3[] moves, _) = Faces.Of(face, 3 + 2 * r["uneven_kind"]);
        for (int i = 0; i < at.Length; i++)
            if (face.Kind[i] == 0) at[i] += moves[i] * (much * MathF.Tanh(face.Home[i].X / 0.014f));
    }

    /// <summary>One change of shape: a place on the average face, how far it reaches, and where it goes, in mm.</summary>
    private readonly record struct Sag(float X, float Y, float Rx, float Ry, float Out, float Up, float Front, bool Ear = false);

    /// <summary>What gives way with the years.</summary>
    private static readonly Sag[] Sags =
    [
        new(44, 627, 17, 13, 2.2f, -5.5f, 2.0f), // jowls
        new(47, 668, 13, 18, -3.2f, 0, -3.4f), // hollow cheeks
        new(31, 688, 11, 10, 0.4f, -3.4f, 1.6f), // cheeks fall towards the fold beside the mouth
        new(31, 713, 12, 4.5f, 0, -1.4f, 2.0f), // bags under the eyes
        new(30, 705, 13, 4, 0, 0, -1.4f), // and the furrow below them
        new(40, 738, 11, 6, 0, -3.6f, 0.6f), // the outer upper lid hangs
        new(33, 752, 24, 8, 0, -2.8f, -0.4f), // brows come down
        new(64, 755, 13, 18, -3.0f, 0, -1.6f), // temples
        new(0, 702, 13, 12, 0, -3.6f, 0.8f), // the tip of the nose
        new(16, 700, 6, 6, 1.2f, -1.0f, 0),
        new(0, 667, 30, 5, 0, -0.8f, -2.4f), // lips lose their fullness
        new(0, 653, 24, 6, 0, 0.4f, -2.2f),
        new(27, 652, 7, 9, 0, -1.6f, -1.2f), // corners of the mouth
        new(0, 608, 26, 12, 0, -3.8f, 2.4f), // below the chin
        new(76, 690, 14, 14, 1.0f, -5.5f, 0, true), // ears grow
    ];

    /// <summary>What sets a soft face apart from a strong one, for the soft side; a strong face gets the opposite.</summary>
    private static readonly Sag[] Soft =
    [
        new(20, 744, 24, 7, 0, 0.6f, -2.4f), // brow ridge
        new(33, 752, 24, 7, 0, 1.6f, 0), // height of the brows
        new(0, 778, 40, 14, 0, 0, 1.6f), // forehead
        new(55, 648, 14, 17, -4.2f, 2.0f, 0), // corner of the jaw
        new(30, 630, 13, 11, -3.4f, 1.8f, 0), // beside the chin
        new(0, 625, 12, 8, 0, 1.6f, -0.8f), // chin
        new(12, 700, 8, 8, -1.5f, 0.3f, -0.4f), // wings of the nose
        new(0, 700, 9, 9, 0, 1.4f, -1.6f), // tip
        new(0, 724, 7, 13, 0, 0, -1.8f), // bridge
        new(0, 666, 18, 4, 0, 0.7f, 1.0f), // upper lip
        new(0, 654, 16, 5, 0, -0.3f, 0.9f), // lower lip
        new(37, 690, 14, 12, 0.6f, 0.8f, 1.4f), // cheeks
        new(47, 668, 11, 13, -1.4f, 0, 0),
    ];

    /// <summary>How soft the face is: 1 the softest, -1 the strongest.</summary>
    private static float Softness(CharacterRecord r) => -r.Centred("body_type");

    private static void AddAge(FaceData face, CharacterRecord r, Vector3[] at)
    {
        // full cheeks hang, thin ones fall in
        float full = r.Unit("torso_weight");
        Shift(face, at, Sags, 1.25f * FaceMap.Smooth(0.22f, 1.0f, r.Unit("age")), s => s.Y == 627 ? 0.6f + 0.9f * full : s.Y == 668 ? 1.5f - 1.2f * full : 1);
    }

    private static void Shift(FaceData face, Vector3[] at, Sag[] table, float much, Func<Sag, float>? share = null)
    {
        if (much == 0) return;
        float[] shares = [.. table.Select(s => share?.Invoke(s) ?? 1)];
        for (int i = 0; i < face.SkinCount; i++)
        {
            Vector3 p = face.Home[i] * 1000, sum = default;
            float side = MathF.Tanh(p.X / 6), front = FaceMap.Smooth(40, 75, p.Z);
            for (int k = 0; k < table.Length; k++)
            {
                Sag s = table[k];
                float x = (Math.Abs(p.X) - s.X) / s.Rx, y = (p.Y - s.Y) / s.Ry, far = x * x + y * y;
                if (far > 6) continue;
                sum += new Vector3(s.Out * side, s.Up, s.Front) * (MathF.Exp(-far) * shares[k] * (s.Ear ? FaceMap.Smooth(64, 70, Math.Abs(p.X)) : front));
            }
            at[i] += sum * (much * face.Fade[i] * 0.001f);
        }
    }

    /// <summary>
    /// The opening of the eyes differs between people, but less than a free mix of faces makes it: half of the difference is taken
    /// back, by the same movement that opens and shuts the lids.
    /// </summary>
    private static void OpenLids(FaceData face, Vector3[] at, float open)
    {
        foreach (bool left in new[] { true, false })
        {
            (int up, int down) = (Middle(face, left, true), Middle(face, left, false));
            Vector3[] blink = face.Expression(left ? "eyeBlink_L" : "eyeBlink_R");
            float usual = face.Home[up].Y + face.Offset[up].Y - face.Home[down].Y - face.Offset[down].Y, travel = blink[down].Y - blink[up].Y;
            float now = at[up].Y - at[down].Y, wanted = usual * WideAwake * open + 0.5f * Math.Clamp(now - usual, -0.003f, 0.003f), share = (now - wanted) / travel;
            for (int i = 0; i < at.Length; i++) at[i] += blink[i] * share;
        }
    }

    /// <summary>The source's average person looks a little tired.</summary>
    private const float WideAwake = 1.10f;

    private static int Middle(FaceData face, bool left, bool upper) =>
        face.LidColumns.Where(c => c.Left == left && c.Upper == upper).MinBy(c => Math.Abs(Math.Abs(face.Home[c.Edge].X) - FaceMap.EyeX)).Edge;

    private static void AddResting(FaceData face, CharacterRecord r, Vector3[] at)
    {
        foreach ((string name, float share) in Expressions.Resting(r))
        {
            if (share == 0) continue;
            Vector3[] moves = face.Expression(name);
            for (int i = 0; i < at.Length; i++) at[i] += moves[i] * share;
        }
    }

    /// <summary>The edge of a lid lies on the eyeball as on the average face; the lid behind it follows.</summary>
    private static void SeatLids(FaceData face, Vector3[] at, Vector4[] eyes)
    {
        var back = new float[face.LidColumns.Length];
        for (int c = 0; c < back.Length; c++)
        {
            FaceData.LidColumn lid = face.LidColumns[c];
            Vector4 own = face.Eyes[lid.Left ? 0 : 1], eye = eyes[lid.Left ? 0 : 1];
            float usual = Vector3.Distance(face.Home[lid.Edge] + face.Offset[lid.Edge], own.AsVector3()) / own.W;
            back[c] = usual * eye.W - Vector3.Distance(at[lid.Edge], eye.AsVector3());
        }
        for (int i = 0; i < face.SkinCount; i++)
        {
            if (face.LidShare[3 * i] <= 0) continue;
            Vector3 centre = eyes[face.LidColumns[face.LidIndex[3 * i]].Left ? 0 : 1].AsVector3();
            float move = 0;
            for (int k = 0; k < 3; k++) move += back[face.LidIndex[3 * i + k]] * face.LidShare[3 * i + k];
            at[i] += Vector3.Normalize(at[i] - centre) * move;
        }
    }

    /// <summary>
    /// How much of the average blink each lid needs so that this person's eye just closes, column by column. The resting lids may
    /// stand wider or narrower than the average ones.
    /// </summary>
    public static float[] BlinkShares(FaceData face, Vector3[] at, int first)
    {
        var share = new float[face.LidColumns.Length];
        for (int c = 0; c < share.Length; c++)
        {
            FaceData.LidColumn lid = face.LidColumns[c];
            Vector3[] blink = face.Expression(lid.Left ? "eyeBlink_L" : "eyeBlink_R");
            Vector3 p = at[first + lid.Edge];
            // the other lid at the same place across the eye, before and after an average blink
            var other = face.LidColumns.Where(o => o.Left == lid.Left && o.Upper != lid.Upper).OrderBy(o => Math.Abs(face.Home[o.Edge].X)).ToArray();
            int k = 0;
            while (k < other.Length - 2 && Math.Abs(at[first + other[k + 1].Edge].X) < Math.Abs(p.X)) k++;
            Vector3 a = at[first + other[k].Edge], b = at[first + other[k + 1].Edge];
            float t = Math.Clamp((p.X - a.X) / (Math.Abs(b.X - a.X) < 1e-6f ? 1 : b.X - a.X), 0, 1);
            float gap = Math.Abs(p.Y - float.Lerp(a.Y, b.Y, t)), travel = Math.Abs(blink[lid.Edge].Y - float.Lerp(blink[other[k].Edge].Y, blink[other[k + 1].Edge].Y, t));
            // near the corners both are nearly nothing, and their quotient says little
            share[c] = Math.Clamp((gap + 0.0012f + ClosedOverlap) / (travel + 0.0012f), 0.5f, 1.9f);
        }
        return share;
    }

    /// <summary>Closed lids press on each other a little.</summary>
    private const float ClosedOverlap = 0.0003f;

    private static void CloseLips(FaceData face, Vector3[] at)
    {
        float[] open = [.. face.LipPairs.Select(p => at[p.Upper].Y - at[p.Lower].Y - RestingGap)];
        for (int i = 0; i < face.SkinCount; i++)
            for (int k = 0; k < 2; k++)
                at[i].Y -= 0.5f * open[face.LipIndex[2 * i + k]] * face.LipShare[2 * i + k];
    }

    /// <summary>Between the lowest points of the upper lip and the highest of the lower one: a little less than nothing.</summary>
    private const float RestingGap = -0.0009f;
}
