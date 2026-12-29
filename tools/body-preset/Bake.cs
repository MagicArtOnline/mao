using System.Text.RegularExpressions;
using Godot;
using MAO.CharacterLab.Model;
using N = System.Numerics;

namespace MAO.CharacterLab.View;

/// <summary>
/// Writes one finished character of the character lab as a single scene file the game can load without the lab: a skeleton,
/// one mesh and its materials with their shader text inside. Run by bake.sh in a copy of the lab.
/// Arguments: out=FILE who=PRESET+key:value+... from=NOTE
/// </summary>
public partial class Bake : Node3D
{
    /// <summary>
    /// What the game adds to every material: fade by dots when the camera is close, a head that only throws its shadow in first person,
    /// and less ambient light where little sky is seen.
    /// </summary>
    private const string Uniforms = """
        #include "res://look/station/shaders/sky_light.gdshaderinc"
        uniform bool sky_known = false;
        uniform float seen = 1.0;

        // An even pattern of 16 steps, so that fading needs no blending and no sorting.
        bool faded_out(vec2 pixel) {
        	const int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
        	ivec2 p = ivec2(mod(pixel, 4.0));
        	return seen <= (float(order[p.y * 4 + p.x]) + 0.5) / 16.0;
        }

        """;
    private const string First = """
        	if (!IN_SHADOW_PASS && faded_out(FRAGCOORD.xy)) discard;
        """;
    private const string Last = """
        	if (sky_known) AO = sky_ambient(sky_at((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
        """;

    public override void _Ready()
    {
        try { Write(); }
        catch (Exception e) { GD.PrintErr(e); GetTree().Quit(1); return; }
        GetTree().Quit();
    }

    private void Write()
    {
        var args = OS.GetCmdlineUserArgs().Select(a => a.Split('=', 2)).ToDictionary(a => a[0], a => a[1]);
        string[] wish = args["who"].Split('+');
        CharacterRecord record = People.Person(int.Parse(wish[0]));
        foreach (string pair in wish.Skip(1)) record[pair.Split(':')[0]] = int.Parse(pair.Split(':')[1]);

        var body = new BodyData(Godot.FileAccess.GetFileAsBytes("res://data/body.bin"));
        var view = new CharacterView(body);
        AddChild(view);
        view.Show(record);
        CharacterMeshes made = view.Meshes!;

        var root = new Skeleton3D { Name = "body" };
        for (int i = 0; i < view.Skeleton.GetBoneCount(); i++)
        {
            root.AddBone(view.Skeleton.GetBoneName(i));
            root.SetBoneParent(i, view.Skeleton.GetBoneParent(i));
            root.SetBoneRest(i, view.Skeleton.GetBoneRest(i));
        }
        root.ResetBonePoses();
        var source = view.Skeleton.GetChild<MeshInstance3D>(0);
        var mesh = (ArrayMesh)source.Mesh;
        for (int s = 0; s < mesh.GetSurfaceCount(); s++) mesh.SurfaceSetMaterial(s, Free((ShaderMaterial)mesh.SurfaceGetMaterial(s)));
        var surface = new MeshInstance3D { Name = "surface", Mesh = mesh, Skin = source.Skin };
        root.AddChild(surface);
        surface.Owner = root;
        surface.Skeleton = new NodePath("..");

        // what the animation has to know about this body besides its joints
        var pose = new Pose(body, made.Body, made.Cloth);
        pose.Set(Motion.Idle, 0);
        N.Vector3[] at = pose.Places();
        N.Vector3 arm = at[body.Bone("hand_l")] - at[body.Bone("upperarm_l")];
        root.SetMeta("height", made.Body.Height);
        root.SetMeta("lift", made.Lift);
        root.SetMeta("arms_out", arm.X / arm.Length());
        root.SetMeta("feet_apart", at[body.Bone("foot_l")].X);
        root.SetMeta("toe_tip", made.Body.Points[body.Joint("tip:l-toe-2-4")].ToGodot());
        root.SetMeta("record", RecordFormat.ToCode(record));
        root.SetMeta("baked_from", args["from"]);

        var scene = new PackedScene();
        Check(scene.Pack(root));
        Check(ResourceSaver.Save(scene, args["out"], ResourceSaver.SaverFlags.Compress | ResourceSaver.SaverFlags.BundleResources));
        GD.Print($"BAKED {made.Body.Height:0.00} m, {made.Triangles} triangles, {mesh.GetSurfaceCount()} surfaces, lift {made.Lift:0.000}");
    }

    private static void Check(Error error)
    {
        if (error != Error.Ok) throw new InvalidOperationException(error.ToString());
    }

    /// <summary>The same material with a shader that stands alone and knows the game's additions.</summary>
    private static ShaderMaterial Free(ShaderMaterial material)
    {
        string code = material.Shader.Code;
        foreach (string line in code.Split('\n').Where(l => l.StartsWith("#include \"")).ToArray())
            code = code.Replace(line, Godot.FileAccess.GetFileAsString("res://shaders/" + line.Split('"')[1]));
        // the lab's own word for something else than the function of the game's light
        code = Regex.Replace(code, @"\bsky\b", "open_sky");
        const string fragment = "void fragment() {\n";
        int start = code.IndexOf(fragment, StringComparison.Ordinal), end = code.IndexOf("\n}", start, StringComparison.Ordinal);
        code = code[..start] + Uniforms + fragment + First + "\n" + code[(start + fragment.Length)..end] + "\n" + Last + code[end..];
        code = code.Replace("if (first_person)", "if (first_person && !IN_SHADOW_PASS)").Replace("if (first_person && p.y", "if (first_person && !IN_SHADOW_PASS && p.y");
        var free = new ShaderMaterial { Shader = new Shader { Code = code } };
        foreach (Godot.Collections.Dictionary uniform in material.Shader.GetShaderUniformList())
        {
            var name = (string)uniform["name"];
            Variant value = material.GetShaderParameter(name);
            if (value.VariantType != Variant.Type.Nil) free.SetShaderParameter(name, value);
        }
        return free;
    }
}
