using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;

namespace MAO.WorldLab.Making;

/// <summary>The game's interface look: ui/ is a frozen copy of the four files of game/ui that make it. Only sliders are added here.</summary>
public sealed class Look
{
    private readonly GDScript _builder = GD.Load<GDScript>("res://ui/theme_builder.gd"), _icons = GD.Load<GDScript>("res://ui/icons.gd");
    private readonly GodotObject _tokens = GD.Load<GDScript>("res://ui/ui_tokens.gd").New().AsGodotObject();
    public readonly Theme Theme;

    public Look()
    {
        Theme = (Theme)_builder.Call("build", _tokens, 0);
        Color line = Token("line"), accent = Token("accent");
        Theme.SetStylebox("slider", "HSlider", Track(Token("desk").Darkened(0.2f), new Color(line, 0.7f)));
        Theme.SetStylebox("grabber_area", "HSlider", Track(new Color(line, 0.55f), new Color(0, 0, 0, 0)));
        Theme.SetStylebox("grabber_area_highlight", "HSlider", Track(new Color(accent, 0.6f), new Color(0, 0, 0, 0)));
        Theme.SetStylebox("focus", "HSlider", (StyleBox)_builder.Call("_focus", _tokens, accent));
        Theme.SetIcon("grabber", "HSlider", Knob(line.Lightened(0.25f)));
        Theme.SetIcon("grabber_highlight", "HSlider", Knob(accent));
        // a chosen button must differ from the others at a glance, not only by its border
        Theme.SetTypeVariation("ChoiceButton", "Button");
        foreach (string state in new[] { "normal", "hover", "disabled" }) Theme.SetStylebox(state, "ChoiceButton", Theme.GetStylebox(state, "Button"));
        foreach (string state in new[] { "pressed", "hover_pressed" }) Theme.SetStylebox(state, "ChoiceButton", (StyleBox)_builder.Call("plate", _tokens, accent.Darkened(0.08f), accent.Lightened(0.25f)));
        foreach (string state in new[] { "font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color" }) Theme.SetColor(state, "ChoiceButton", Token("paper_text"));
    }

    public Color Token(string name) => _tokens.Get(name).AsColor();

    public StyleBox Framed(float margin) => (StyleBox)_builder.Call("framed", _tokens, margin);

    public Texture2D Icon(string name, float size) => (Texture2D)_icons.Call("get_icon", name, size, 1.6f);

    /// <summary>A padlock in the pen-line style of the other icons, which have none.</summary>
    public Texture2D Lock(bool shut, float size) => DpiTexture.CreateFromString(
        $"<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#ffffff' stroke-width='1.6' stroke-linecap='round' stroke-linejoin='round'><rect x='5.5' y='11' width='13' height='9' rx='1.5'/><path d='{(shut ? "M8.5 11V8a3.5 3.5 0 0 1 7 0v3" : "M8.5 11V7a3.5 3.5 0 0 1 6.800-1.200")}M12 14.500v2'/></svg>", size / 24);

    private static StyleBoxFlat Track(Color fill, Color border)
    {
        var box = new StyleBoxFlat { BgColor = fill, BorderColor = border, ContentMarginTop = 3, ContentMarginBottom = 3 };
        box.SetCornerRadiusAll(3);
        if (border.A > 0) box.SetBorderWidthAll(1);
        return box;
    }

    private static DpiTexture Knob(Color c) => DpiTexture.CreateFromString(
        $"<svg xmlns='http://www.w3.org/2000/svg' width='16' height='18'><rect x='3' y='1' width='10' height='16' rx='3' fill='#{c.ToHtml(false)}' stroke='#15181c' stroke-width='1.5'/></svg>");
}

/// <summary>A small pad to draw a tattoo on. It holds the same few pen lines as the record, so what is seen is what is kept.</summary>
public partial class DrawPad : TextureRect
{
    private readonly List<PenLine> _lines = [];
    private List<(int X, int Y)>? _pen;

    public int PenWidth { get; set; } = 8;
    /// <summary>Raised after each finished line.</summary>
    public event Action? Drawn;

    public DrawPad()
    {
        CustomMinimumSize = new Vector2(200, 200);
        ExpandMode = ExpandModeEnum.IgnoreSize;
        StretchMode = StretchModeEnum.Scale;
        SizeFlagsHorizontal = SizeFlags.ShrinkBegin;
        MouseDefaultCursorShape = CursorShape.Cross;
    }

    public IReadOnlyList<PenLine> Lines => _lines;

    public void SetLines(IEnumerable<PenLine> lines)
    {
        _lines.Clear();
        _lines.AddRange(lines);
        Redraw();
    }

    public static ImageTexture Picture(IReadOnlyList<PenLine> lines, Color ink, Color paper)
    {
        byte[] cover = Designs.Draw(lines), pixels = new byte[cover.Length * 4];
        for (int i = 0; i < cover.Length; i++)
        {
            Color c = paper.Lerp(ink, cover[i] / 255f);
            (pixels[4 * i], pixels[4 * i + 1], pixels[4 * i + 2], pixels[4 * i + 3]) = ((byte)(c.R * 255), (byte)(c.G * 255), (byte)(c.B * 255), (byte)(c.A * 255));
        }
        return ImageTexture.CreateFromImage(Image.CreateFromData(Designs.Size, Designs.Size, false, Image.Format.Rgba8, pixels));
    }

    private void Redraw() => Texture = Picture(_pen is null ? _lines : [.. _lines, new PenLine(PenWidth, [.. _pen])], new Color("29241d"), new Color("ddd2ba"));

    public override void _GuiInput(InputEvent e)
    {
        if (e is InputEventMouseButton { ButtonIndex: MouseButton.Left } press)
        {
            if (press.Pressed) _pen = [At(press.Position)];
            else if (_pen is not null)
            {
                _lines.Add(new PenLine(PenWidth, [.. _pen]));
                _pen = null;
                Drawn?.Invoke();
            }
            Redraw();
        }
        else if (e is InputEventMouseMotion move && _pen is not null)
        {
            (int x, int y) = At(move.Position);
            (int lx, int ly) = _pen[^1];
            if ((x - lx) * (x - lx) + (y - ly) * (y - ly) < 60) return;
            _pen.Add((x, y));
            Redraw();
        }
    }

    private (int, int) At(Vector2 p) => (Math.Clamp((int)(p.X / Size.X * 255), 0, 255), Math.Clamp((int)(p.Y / Size.Y * 255), 0, 255));
}
