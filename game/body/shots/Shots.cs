using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;
using MAO.WorldLab.Making;

namespace MAO.WorldLab.Shots;

/// <summary>
/// Takes pictures of characters for review:  godot --path . res://body/shots/shots.tscn -- out=DIR who=0,1,random:7 view=front,side,face light=morning,dusk
/// view=part:Eyes uses the camera of that page of the creator; bare=1 leaves only the underwear.
/// view=portrait with light=studio and --resolution 560x640 is the picture faces are judged by.
/// face=Happy,blink:0.5,look:20:-10+jawOpen:0.3 takes every picture with each of these faces (SetFace).
/// "who" is a preset number, "average", random:SEED or a character code. pose=rest|idle|walk:0.25|hands, view=first is through the eyes.
/// </summary>
public partial class Shots : Node3D
{
    public override async void _Ready()
    {
        try { await Take(); }
        catch (Exception e) { GD.PrintErr(e); GetTree().Quit(1); }
    }

    private async Task Take()
    {
        var args = OS.GetCmdlineUserArgs().Select(a => a.Split('=', 2)).Where(a => a.Length == 2).ToDictionary(a => a[0], a => a[1]);
        string Arg(string name, string normal) => args.TryGetValue(name, out string? v) ? v : normal;
        string folder = Arg("out", "user://");
        var body = new BodyData(Godot.FileAccess.GetFileAsBytes("res://body/data/body.bin"), Godot.FileAccess.GetFileAsBytes("res://body/data/face.bin"));
        var view = new CharacterView(body);
        var stage = new Stage();
        var camera = new Camera3D { Near = 0.05f, Far = 40 };
        AddChild(stage);
        AddChild(view);
        AddChild(camera);
        GetViewport().Msaa3D = Viewport.Msaa.Msaa4X;
        GD.Print($"renderer: {RenderingServer.GetCurrentRenderingMethod()} on {RenderingServer.GetVideoAdapterName()}");
        string[] pose = Arg("pose", "idle").Split(':');
        view.Motion = Enum.Parse<Motion>(pose[0], true);
        view.FixedTime = pose.Length > 1 ? float.Parse(pose[1], System.Globalization.CultureInfo.InvariantCulture) : 0.8f;
        foreach (string who in Arg("who", "0").Split(','))
        {
            // "who+key:value+key:value" changes single entries, set= changes them for all
            string[] wish = who.Split('+');
            CharacterRecord record = Pick(wish[0]);
            foreach (string pair in wish.Skip(1).Concat(Arg("set", "").Split(',', StringSplitOptions.RemoveEmptyEntries))) record[pair.Split(':')[0]] = int.Parse(pair.Split(':')[1]);
            if (Arg("bare", "") != "") record["top"] = record["legs_on"] = record["coat"] = record["boots"] = 0;
            view.Show(record);
            CharacterMeshes made = view.Meshes!;
            GD.Print($"{who}: {made.Body.Height:0.00} m, {made.Triangles} triangles, skin {made.Skin.Triangles.Count / 3} cloth {made.Cloth.Triangles.Count / 3} hair {made.Hair.Triangles.Count / 3}; {string.Join("; ", made.Body.Softened)}");
            foreach (string face in Arg("face", "").Split(','))
            {
                SetFace(view.Life, face);
                foreach (string light in Arg("light", "morning").Split(','))
                {
                    stage.Set(light);
                    foreach (string angle in Arg("view", "front").Split(','))
                    {
                        Frame(camera, view, body, made, angle);
                        stage.Beside = angle.StartsWith("first");
                        for (int i = 0; i < 4; i++) await ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
                        string name = $"{who}{(face == "" ? "" : "_" + face)}_{angle}_{light}.png".Replace(':', '-').Replace('+', '_').Replace(' ', '-');
                        if (name.Length > 80) name = $"code{++_long}_{angle}_{light}.png";
                        GetViewport().GetTexture().GetImage().SavePng($"{folder}/{name}");
                    }
                }
            }
        }
        GetTree().Quit();
    }

    private int _long;

    /// <summary>What a face does in a picture, joined by "+": a mood (Happy:0.8), look:20:-10 (degrees to the person's left and up), blink:0.5,
    /// say:TEXT, life, and single muscle groups of the source (jawOpen:0.6, browDown_L:1).</summary>
    private static void SetFace(FaceLife life, string wish)
    {
        static float Number(string s) => float.Parse(s, System.Globalization.CultureInfo.InvariantCulture);
        (life.Mood, life.MoodStrength, life.Look, life.Blink, life.Idle, life.Speech) = (Mood.Calm, 1, default, 0, false, null);
        life.Extra.Clear();
        foreach (string[] part in wish.Split('+', StringSplitOptions.RemoveEmptyEntries).Select(w => w.Split(':')))
        {
            if (Enum.TryParse(part[0], true, out Mood mood)) (life.Mood, life.MoodStrength) = (mood, part.Length > 1 ? Number(part[1]) : 1);
            else if (part[0] == "look") life.Look = new System.Numerics.Vector2(Number(part[1]), Number(part[2])) * MathF.PI / 180;
            else if (part[0] == "blink") life.Blink = Number(part[1]);
            else if (part[0] == "life") (life.Idle, life.Blink) = (true, -1);
            else if (part[0] == "say") life.Speech = new Speech(part[1]);
            else foreach ((string name, float share) in Expressions.BothSides([(part[0], Number(part[1]))])) life.Extra[name] = share;
        }
    }

    private static CharacterRecord Pick(string who) =>
        who.StartsWith("random:") ? Randomiser.Next(new CharacterRecord(), int.Parse(who[7..]))
        : who.StartsWith(RecordFormat.CodePrefix) ? RecordFormat.FromCode(who)
        : who == "average" ? new CharacterRecord() : People.Person(int.Parse(who));

    private static void Frame(Camera3D camera, CharacterView view, BodyData body, CharacterMeshes made, string angle)
    {
        if (angle.StartsWith("part:"))
        {
            Part part = Schema.PartOf(angle[5..].Replace('_', ' '));
            view.FirstPerson = false;
            view.Rotation = new Vector3(0, part.Turn, 0);
            Vector3 at = view.PlaceOf(part), from = new Vector3(0, 0.05f, 1) * part.Far;
            camera.Fov = Mathf.RadToDeg(2 * MathF.Atan(part.High / 2 / part.Far));
            camera.LookAtFromPosition(at + from, at);
            return;
        }
        string[] parts = angle.Split('-');
        float turn = parts.Length > 1 ? parts[1] switch { "side" => 90, "back" => 180, "q" => 35, "q2" => -40, "front" => 0, _ => float.Parse(parts[1]) } : 0;
        view.FirstPerson = parts[0] == "first";
        if (parts[0] == "first")
        {
            Vector3 head = view.BonePlace("eye_l") with { X = 0 };
            camera.Fov = 70;
            camera.LookAtFromPosition(head, head + new Vector3(0, -0.32f, 1));
            return;
        }
        Vector3 eyes = made.Body.Points[body.Joint("tip:l-eye")].ToGodot() with { X = 0 };
        (Vector3 aim, float far, float fov) = parts[0] switch
        {
            "face" => (eyes + new Vector3(0, -0.02f, -0.06f), 1.35f, 14f),
            "eyes" => (eyes + new Vector3(0, 0, 0), 0.9f, 8f),
            "eye" => (eyes with { X = made.Body.Eyes[0].X }, 0.6f, 5f),
            "mouth" => (eyes + new Vector3(0, -0.070f, 0), 0.6f, 9f),
            "bust" => (eyes + new Vector3(0, -0.2f, -0.05f), 2.2f, 20f),
            "hand" => (view.BonePlace("middle_01_l") - new Vector3(0, made.Lift, 0), 1.0f, 15f),
            "feet" => (new Vector3(0, 0.2f, 0), 2.4f, 18f),
            _ => (new Vector3(0, made.Body.Height * 0.5f, 0), 5.2f, 25.5f),
        };
        if (parts[0] == "portrait")
        {
            // an 85 mm lens at arm's length, the same for everyone: pictures of different people and versions can be laid side by side
            float size = made.Body.Height / 1.7f;
            (aim, far, fov) = (eyes + new Vector3(0, -0.02f * size, 0), 1.05f * size, 23.9f);
            if (parts.Length == 1) turn = 20;
        }
        aim.Y += made.Lift;
        var way = new Vector3(Mathf.Sin(Mathf.DegToRad(turn)), 0.05f, Mathf.Cos(Mathf.DegToRad(turn)));
        camera.Fov = fov;
        camera.LookAtFromPosition(aim + way * far, aim);
    }
}
