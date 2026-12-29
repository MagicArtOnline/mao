using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>
/// Shaping by hand: marks on the body and face (rows of Schema.Handles) that follow the mouse. A mark moves up to two entries,
/// one for each direction of the drag, by as much as its place on the body moves with that entry.
/// </summary>
public partial class Creator
{
    private const float Reach = 26, HeadFrom = 0.6f;

    /// <summary>One entry that follows a direction of the drag: units of the entry for each pixel.</summary>
    private readonly record struct Follow(string Key, float PerPixel, int From);

    private sealed record Pulled(Handle Handle, bool Right, Vector2 Began, Follow? Across, Follow? Up);

    private readonly Grips _grips = new() { MouseFilter = Control.MouseFilterEnum.Ignore };
    private readonly Dictionary<(Handle, bool), int> _points = [];
    private Pulled? _pull;
    private bool _byHand = true;

    /// <summary>The body point under a mark, on either side.</summary>
    private int PointOf(Handle h, bool right)
    {
        if (_points.TryGetValue((h, right), out int found)) return found;
        System.Numerics.Vector3 home = right ? h.Home with { X = -h.Home.X } : h.Home;
        return _points[(h, right)] = _body.SkinPoints.MinBy(i => System.Numerics.Vector3.DistanceSquared(_body.Reference[i], home));
    }

    /// <summary>The marks that can be seen now, with their places on the screen.</summary>
    private IEnumerable<(Handle Handle, bool Right, Vector2 At)> InSight()
    {
        if (!_byHand || _shot == "hands" || _share.Visible || _view.Meshes is null) yield break;
        foreach (Handle h in Schema.Handles)
        {
            // on a whole figure the face is too small to pull at, and close to the face the body is out of view
            if (h.Home.Y > HeadFrom ? _high > 0.9f : _high < 0.3f) continue;
            foreach (bool right in h.Home.X == 0 ? [false] : new[] { false, true })
            {
                float x = right ? -h.Home.X : h.Home.X;
                Vector3 outward = new Vector3(x, 0, h.Home.Z - (h.Home.Y > HeadFrom ? 0.03f : 0)).Normalized().Rotated(Vector3.Up, _turn);
                if (outward.Z < -0.1f) continue;
                yield return (h, right, _camera.UnprojectPosition(_view.PointPlace(PointOf(h, right))));
            }
        }
    }

    private void ShowGrips()
    {
        Vector2 mouse = GetViewport().GetMousePosition();
        if (_pull is { } pull)
        {
            Vector2 at = _camera.UnprojectPosition(_view.PointPlace(PointOf(pull.Handle, pull.Right)));
            _grips.Show([at], at, Told(pull.Handle));
            return;
        }
        (Handle Handle, bool Right, Vector2 At)[] all = GetViewport().GuiGetHoveredControl() is null ? [.. InSight()] : [];
        (Handle Handle, bool Right, Vector2 At) near = Nearest(all, mouse);
        _grips.Show([.. all.Where(g => g.At.DistanceTo(mouse) < 110).Select(g => g.At)], near.Handle is null ? null : near.At, near.Handle is null ? "" : Told(near.Handle));
    }

    private static (Handle Handle, bool Right, Vector2 At) Nearest((Handle Handle, bool Right, Vector2 At)[] all, Vector2 mouse) =>
        all.Where(g => g.At.DistanceTo(mouse) < Reach).OrderBy(g => g.At.DistanceSquaredTo(mouse)).FirstOrDefault();

    /// <summary>The name of a mark and what a drag changes from this side.</summary>
    private string Told(Handle h)
    {
        (string across, string up) = Keys(h);
        string[] what = [.. new[] { across, up }.Where(k => k != "").Select(k => Schema.Fields[Schema.Index(k.TrimStart('-'))].Label.ToLowerInvariant()).Distinct()];
        return $"{h.Name}: {string.Join(", ", what)}";
    }

    /// <summary>Which entry follows a drag to the side: from the front the one that goes outwards, from the side the one that goes forward.</summary>
    private (string Across, string Up) Keys(Handle h)
    {
        bool side = Math.Abs(Mathf.Sin(_turn)) > 0.72f;
        return (side ? h.Forward : h.Out != "" ? h.Out : Math.Abs(Mathf.Sin(_turn)) > 0.35f ? h.Forward : "", h.Up);
    }

    /// <summary>Takes hold of the mark under the mouse.</summary>
    private bool Grab(Vector2 mouse)
    {
        (Handle handle, bool right, _) = Nearest([.. InSight()], mouse);
        if (handle is null) return false;
        (string across, string up) = Keys(handle);
        Vector3 way = (across.TrimStart('-') == handle.Forward.TrimStart('-') && across != handle.Out ? Vector3.Back : right ? Vector3.Left : Vector3.Right);
        _pull = new Pulled(handle, right, mouse, Following(across, handle, right, way, way.Rotated(Vector3.Up, _turn).X), Following(up, handle, right, Vector3.Up, -1));
        _history.Rest();
        return true;
    }

    /// <summary>Works out how far an entry must go for its place on the body to stay under the mouse.</summary>
    private Follow? Following(string key, Handle h, bool right, Vector3 way, float onScreen)
    {
        if (key == "") return null;
        bool turned = key[0] == '-';
        key = key.TrimStart('-');
        Field f = Schema.Fields[Schema.Index(key)];
        int now = right && f.Right is not null ? _record.RightOf(f) : _record[key], step = now > 160 ? -30 : 30, point = PointOf(h, right);
        CharacterRecord other = _record.Copy();
        other[key] = Math.Clamp(other[key] + step, 0, Schema.SliderMax);
        System.Numerics.Vector3 moved = Shaper.Build(_body, other).Points[point] - Shaper.Build(_body, _record).Points[point];
        float metres = moved.ToGodot().Dot(way) / step, pixels = metres * GetViewport().GetVisibleRect().Size.Y / _high;
        // an entry that hardly moves this place still follows, at a steady pace; none may jump
        float sign = Math.Abs(pixels) < 0.05f ? turned ? -1 : 1 : Math.Sign(pixels), pace = Math.Clamp(1 / Math.Max(Math.Abs(pixels), 1e-4f), 0.35f, 2.4f);
        return new Follow(key, sign * pace * (Math.Abs(onScreen) < 0.4f ? Math.Sign(onScreen) * 0.4f : onScreen), now);
    }

    private void Drag(Vector2 mouse, bool oneSide)
    {
        if (_pull is not { } pull) return;
        Vector2 way = mouse - pull.Began;
        foreach ((Follow? follow, float pixels) in new[] { (pull.Across, way.X), (pull.Up, way.Y) })
        {
            if (follow is not { } go) continue;
            Field f = Schema.Fields[Schema.Index(go.Key)];
            int value = Math.Clamp(go.From + (int)MathF.Round(pixels * go.PerPixel), 0, Schema.SliderMax);
            if (f.Right is { } other && (oneSide || _split.Contains(f.Key) || _record[other] != Schema.Middle)) _record.SetSide(f, pull.Right, value);
            else _record[go.Key] = value;
        }
        Commit("pull " + pull.Handle.Name);
        Refresh();
    }

    private void LetGo()
    {
        if (_pull is null) return;
        _pull = null;
        _history.Rest();
        // a pair that was pulled apart now needs two sliders
        Rebuild();
    }
}

/// <summary>Draws the marks over the picture.</summary>
public partial class Grips : Control
{
    private Vector2[] _all = [];
    private Vector2? _held;
    private string _text = "";

    public Look Look { get; set; } = null!;

    public void Show(Vector2[] all, Vector2? held, string text)
    {
        if (_all.Length == 0 && all.Length == 0 && held is null && _held is null) return;
        (_all, _held, _text) = (all, held, text);
        QueueRedraw();
    }

    public override void _Draw()
    {
        Color light = Look.Token("text"), dark = new(0, 0, 0, 0.55f);
        foreach (Vector2 at in _all)
        {
            DrawCircle(at, 4, dark, true, -1, true);
            DrawCircle(at, 2.6f, new Color(light, 0.85f), true, -1, true);
        }
        if (_held is not { } held) return;
        DrawCircle(held, 9, dark, false, 4, true);
        DrawCircle(held, 9, Look.Token("accent"), false, 2, true);
        Font font = GetThemeDefaultFont();
        Vector2 size = font.GetStringSize(_text, HorizontalAlignment.Left, -1, 14), at0 = new(Math.Min(held.X + 16, Size.X - size.X - 16), held.Y - 14);
        DrawRect(new Rect2(at0 - new Vector2(6, 15), size + new Vector2(12, 6)), new Color(Look.Token("desk"), 0.88f));
        DrawString(font, at0, _text, HorizontalAlignment.Left, -1, 14, light);
    }
}
