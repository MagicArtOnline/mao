using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;

namespace MAO.WorldLab.Making;

/// <summary>The light a character is judged in: dusk, a clear morning, beside a fire at night, or a dark studio
/// for portraits. Colours follow the station look.</summary>
public partial class Stage : Node3D
{
    public static readonly string[] Lights = ["morning", "dusk", "firelight", "studio"];

    private readonly DirectionalLight3D _sun = new() { ShadowEnabled = true, ShadowBias = 0.03f, ShadowNormalBias = 2.2f, DirectionalShadowMaxDistance = 9, DirectionalShadowMode = DirectionalLight3D.ShadowMode.Orthogonal, DirectionalShadowFadeStart = 1 };
    private readonly DirectionalLight3D _fill = new() { LightSpecular = 0.25f };
    private readonly OmniLight3D _fire = new() { ShadowEnabled = true, OmniRange = 7, OmniAttenuation = 1.1f, ShadowBias = 0.03f, ShadowNormalBias = 1.0f };
    /// <summary>From behind, only in the studio: it draws the edge of hair and jaw.</summary>
    private readonly DirectionalLight3D _rim = new() { ShadowEnabled = true, ShadowBias = 0.03f, ShadowNormalBias = 2.2f, DirectionalShadowMaxDistance = 9, DirectionalShadowMode = DirectionalLight3D.ShadowMode.Orthogonal, LightColor = new Color(0.9f, 0.95f, 1) };
    private readonly Godot.Environment _air = new();
    private double _clock;
    private float _fireEnergy;

    /// <summary>The renderer that is really running; Godot can fall back to Compatibility without failing.</summary>
    public static bool FullQuality => RenderingServer.GetCurrentRenderingMethod() == "forward_plus" && RenderingServer.GetRenderingDevice() != null;

    /// <summary>Keeps the fire from flickering.</summary>
    public bool Steady { get; set; }

    private static readonly Vector3 FireInFront = new(-0.75f, 0.75f, 1.25f), FireBeside = new(-0.85f, 1.75f, -0.15f);

    /// <summary>Moves the fire beside the viewer, so that it lights the backs of the hands in the hands view.</summary>
    public bool Beside { set => _fire.Position = value ? FireBeside : FireInFront; }

    public string Light { get; private set; } = "";

    public Stage()
    {
        AddChild(_sun);
        AddChild(_fill);
        AddChild(_fire);
        AddChild(_rim);
        _air.BackgroundMode = Godot.Environment.BGMode.Color;
        _air.AmbientLightSource = Godot.Environment.AmbientSource.Color;
        _air.TonemapMode = Godot.Environment.ToneMapper.Agx;
        _air.TonemapAgxContrast = 1.15f;
        AddChild(new WorldEnvironment { Environment = _air });
        var floor = new MeshInstance3D { Mesh = new CylinderMesh { TopRadius = 1.1f, BottomRadius = 1.16f, Height = 0.08f, RadialSegments = 64 }, Position = new Vector3(0, -0.04f, 0) };
        floor.MaterialOverride = new StandardMaterial3D { AlbedoColor = new Color("5a5348"), Roughness = 0.95f };
        AddChild(floor);
    }

    public override void _Ready()
    {
        if (!FullQuality) return;
        // the game evens out its soft shadows over several pictures (TAA); single pictures need more samples instead
        RenderingServer.DirectionalSoftShadowFilterSetQuality(RenderingServer.ShadowQuality.SoftUltra);
        RenderingServer.PositionalSoftShadowFilterSetQuality(RenderingServer.ShadowQuality.SoftUltra);
        _air.SsaoEnabled = true;
        _air.SsaoRadius = 0.35f;
        _air.SsaoIntensity = 1.6f;
    }

    public void Set(string light)
    {
        Light = light;
        float strength = FullQuality ? 1 : 0.52f;
        (Vector3 from, Color sun, float power, Color shade, float ambient, float fill, Color back, float exposure) = light switch
        {
            "dusk" => (new Vector3(-0.75f, 0.42f, 0.55f), new Color(1, 0.74f, 0.57f), 1.7f, new Color(0.44f, 0.47f, 0.60f), 0.75f, 0.5f, new Color(0.20f, 0.20f, 0.25f), 1.25f),
            "firelight" => (new Vector3(0.3f, 0.7f, -0.6f), new Color(0.45f, 0.55f, 0.8f), 0.35f, new Color(0.36f, 0.31f, 0.32f), 0.95f, 0.30f, new Color(0.055f, 0.06f, 0.085f), 1.25f),
            "studio" => (new Vector3(-1.3f, 0.6f, 1.1f), new Color(1, 0.86f, 0.72f), 1.45f, new Color(0.62f, 0.72f, 0.86f), 0.12f, 0.24f, new Color(0.225f, 0.225f, 0.228f), 1.0f),
            _ => (new Vector3(0.55f, 0.75f, 0.65f), new Color(1, 0.95f, 0.88f), 1.75f, new Color(0.60f, 0.68f, 0.76f), 0.62f, 0.35f, new Color(0.44f, 0.48f, 0.50f), 0.80f),
        };
        _sun.LookAtFromPosition(from.Normalized() * 6, Vector3.Zero);
        _sun.LightColor = sun;
        _sun.LightEnergy = power * strength;
        _rim.Visible = light == "studio";
        _rim.LookAtFromPosition(new Vector3(0.9f, 0.9f, -1.3f).Normalized() * 6, Vector3.Zero);
        _rim.LightEnergy = 0.8f * strength;
        _fill.LookAtFromPosition((light == "studio" ? new Vector3(1.5f, 0.1f, 1) : new Vector3(-from.X, 0.4f, -from.Z * 0.6f)).Normalized() * 6, Vector3.Zero);
        _fill.LightColor = shade;
        _fill.LightEnergy = fill * strength;
        _air.AmbientLightColor = shade;
        _air.AmbientLightEnergy = ambient;
        _air.BackgroundColor = back;
        _air.TonemapExposure = exposure;
        _fire.Visible = light == "firelight";
        _fire.Position = FireInFront;
        _fire.LightColor = new Color(1, 0.58f, 0.27f);
        _fireEnergy = 3.2f * strength;
        _fire.LightEnergy = _fireEnergy;
    }

    public override void _Process(double delta)
    {
        _clock += delta;
        if (_fire.Visible) _fire.LightEnergy = Steady ? _fireEnergy : _fireEnergy * (1 + 0.07f * MathF.Sin((float)_clock * 9) + 0.05f * MathF.Sin((float)_clock * 23 + 1));
    }
}
