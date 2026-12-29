using Godot;
using MAO.CharacterLab.Model;

namespace MAO.CharacterLab.View;

/// <summary>
/// Takes pictures of characters for review:  godot --path . res://shots.tscn -- out=DIR who=0,1,random:7 view=front,side,face light=morning,dusk
/// view=part:Eyes uses the camera of that page of the creator; bare=1 leaves only the underwear.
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
        var body = new BodyData(Godot.FileAccess.GetFileAsBytes("res://data/body.bin"));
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
            foreach (string light in Arg("light", "morning").Split(','))
            {
                stage.Set(light);
                foreach (string angle in Arg("view", "front").Split(','))
                {
                    Frame(camera, view, body, made, angle);
                    stage.Beside = angle.StartsWith("first");
                    for (int i = 0; i < 4; i++) await ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
                    string name = $"{who.Replace(':', '-').Replace('+', '_')}_{angle.Replace(':', '-')}_{light}.png";
                    if (name.Length > 80) name = $"code{++_long}_{angle}_{light}.png";
                    GetViewport().GetTexture().GetImage().SavePng($"{folder}/{name}");
                }
            }
        }
        GetTree().Quit();
    }

    private int _long;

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
            view.Rotation = Vector3.Zero;
            // the page turns the person; here the camera goes round instead, so that the light stays where it is
            Vector3 at = view.PlaceOf(part), from = new Vector3(-Mathf.Sin(part.Turn), 0.05f, Mathf.Cos(part.Turn)) * part.Far;
            camera.Fov = Mathf.RadToDeg(2 * MathF.Atan(part.High / 2 / part.Far));
            camera.LookAtFromPosition(at + from, at);
            return;
        }
        string[] parts = angle.Split('-');
        float turn = parts.Length > 1 ? parts[1] switch { "side" => 90, "back" => 180, "q" => 35, "q2" => -40, _ => float.Parse(parts[1]) } : 0;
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
            "bust" => (eyes + new Vector3(0, -0.2f, -0.05f), 2.2f, 20f),
            "hand" => (view.BonePlace("middle_01_l") - new Vector3(0, made.Lift, 0), 1.0f, 15f),
            "feet" => (new Vector3(0, 0.2f, 0), 2.4f, 18f),
            _ => (new Vector3(0, made.Body.Height * 0.5f, 0), 5.2f, 23f),
        };
        aim.Y += made.Lift;
        var way = new Vector3(Mathf.Sin(Mathf.DegToRad(turn)), 0.05f, Mathf.Cos(Mathf.DegToRad(turn)));
        camera.Fov = fov;
        camera.LookAtFromPosition(aim + way * far, aim);
    }
}
