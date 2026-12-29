using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>The controls of a page, made from the rows of the schema.</summary>
public partial class Creator
{
    private const int MostFound = 24;

    private readonly List<Action> _refresh = [];
    /// <summary>Pages whose details are open, and pairs that are shown as left and right.</summary>
    private readonly HashSet<string> _more = [], _split = [];

    /// <summary>Brings every control of the page up to date with the record.</summary>
    private void Refresh()
    {
        foreach (Action refresh in _refresh) refresh();
        _reset.Disabled = Schema.Fields.All(f => f.Group != _current || _record[f.Key] == f.Default);
    }

    private void BuildPart()
    {
        Field[] all = [.. Schema.Fields.Where(f => f.Group == _current && !f.IsRight)];
        foreach (Field f in all.Where(f => !f.Detail)) AddField(f);
        foreach (Together t in Schema.Groups.Where(t => t.Group == _current)) AddTogether(t);
        int details = all.Count(f => f.Detail);
        if (details == 0) return;
        bool open = _more.Contains(_current);
        string page = _current;
        Press(_page, open ? "Less detail" : $"More detail ({details})", () => { if (!_more.Remove(page)) _more.Add(page); Rebuild(); }, open ? "up" : "down");
        if (open) foreach (Field f in all.Where(f => f.Detail)) AddField(f);
    }

    private void BuildSearch()
    {
        string[] words = _find.Text.ToLowerInvariant().Split(' ', StringSplitOptions.RemoveEmptyEntries);
        Field[] found = [.. Schema.Fields.Where(f => !f.IsRight && words.All(w => $"{f.Label} {f.Group} {f.Low} {f.High} {string.Join(' ', f.Options)}".Contains(w, StringComparison.OrdinalIgnoreCase)))];
        if (found.Length == 0) Note("No control has these words. Try a part of the body, such as: eye, hand, waist.");
        foreach (IGrouping<string, Field> part in found.Take(MostFound).GroupBy(f => f.Group))
        {
            string page = part.Key;
            Press(_page, page, () => Open(page), "chevron", "", "Open this page").Alignment = HorizontalAlignment.Left;
            foreach (Field f in part) AddField(f);
        }
        if (found.Length > MostFound) Note($"{found.Length - MostFound} more. Add a word to find fewer.");
    }

    private void AddField(Field f)
    {
        if (f.Kind == FieldKind.Choice)
        {
            AddChoice(f.Label, f.Options, ColourOf(f), () => _record[f.Key], v => { _history.Rest(); Write(f, () => _record[f.Key] = v, f.Key); });
            return;
        }
        if (f.Right is null) { AddSlider(f, "", () => _record[f.Key], v => _record[f.Key] = v, f.Default, Reset(f)); return; }
        bool split = _split.Contains(f.Key) || _record[f.Right] != Schema.Middle;
        if (!split) { AddSlider(f, "", () => _record[f.Key], v => _record[f.Key] = v, f.Default, Reset(f)); return; }
        AddSlider(f, "left", () => _record[f.Key], v => _record.SetSide(f, false, v), f.Default, Reset(f));
        AddSlider(f, "right", () => _record.RightOf(f), v => _record.SetSide(f, true, v), f.Default, null);
    }

    private Action Reset(Field f) => () =>
    {
        _record[f.Key] = f.Default;
        if (f.Right is { } right) _record[right] = Schema.Middle;
    };

    /// <summary>One change made by a control: written, shown, and the camera goes to the part it belongs to.</summary>
    private void Write(Field f, Action change, string step)
    {
        change();
        Commit(step);
        Refresh();
        if (_current == Search) Visit(f.Group);
    }

    private void AddSlider(Field f, string side, Func<int> get, Action<int> set, int start, Action? reset)
    {
        var box = Add(_page, new VBoxContainer());
        box.AddThemeConstantOverride("separation", 1);
        string step = f.Key + side;
        var head = Add(box, new HBoxContainer { CustomMinimumSize = new Vector2(0, 26) });
        Add(head, new Label { Text = side == "" ? f.Label : $"{f.Label}, {side}", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        var says = Add(head, new Label { ThemeTypeVariation = "DimLabel" });
        if (f.Right is { } right && side != "right")
        {
            Button link = Small(head, side == "" ? "L = R" : "L / R", side == "" ? "Both sides move together. Press to set left and right on their own" : "Press to make the right side like the left one again",
                () =>
                {
                    if (side == "") { _split.Add(f.Key); Rebuild(); return; }
                    _split.Remove(f.Key);
                    _history.Rest();
                    _record[right] = Schema.Middle;
                    Commit("");
                    Rebuild();
                });
            link.Flat = true;
        }
        Button? back = null;
        if (reset is not null)
        {
            back = Small(head, "", "Back to the start", () => { _history.Rest(); Write(f, reset, ""); Rebuild(); });
            back.Icon = _look.Icon("undo", 14);
            back.Flat = true;
        }
        HSlider slider = Slider(box, get, v => Write(f, () => set(v), step), f.Low, f.High);
        if (f.Key == "tone") Ramp(slider);
        _refresh.Add(() =>
        {
            slider.SetValueNoSignal(get());
            says.Text = f.Says(get());
            if (back is null) return;
            bool changed = get() != start || (f.Right is { } r && _record[r] != Schema.Middle);
            back.Disabled = !changed;
            back.Modulate = new Color(1, 1, 1, changed ? 1 : 0);
        });
    }

    /// <summary>A plain slider for something that is not an entry of the schema, such as the place of a mark.</summary>
    private void AddSlider(string label, string low, string high, Func<int> get, Action<int> set)
    {
        var box = Add(_page, new VBoxContainer());
        box.AddThemeConstantOverride("separation", 1);
        Add(box, new Label { Text = label });
        HSlider slider = Slider(box, get, set, low, high);
        _refresh.Add(() => slider.SetValueNoSignal(get()));
    }

    private HSlider Slider(Node box, Func<int> get, Action<int> set, string low, string high)
    {
        // the wheel scrolls the page; a slider that also took it would change the person by accident
        var slider = Add(box, new HSlider { MinValue = 0, MaxValue = Schema.SliderMax, Step = 1, CustomMinimumSize = new Vector2(0, 22), Value = get(), TooltipText = "Drag, or use the arrow keys", Scrollable = false });
        var ends = Add(box, new HBoxContainer());
        Add(ends, new Label { Text = low, ThemeTypeVariation = "SmallLabel", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        Add(ends, new Label { Text = high, ThemeTypeVariation = "SmallLabel" });
        slider.ValueChanged += v => set((int)v);
        slider.DragEnded += _ => _history.Rest();
        return slider;
    }

    /// <summary>One slider for several entries. It moves them by the same amount, so differences between them stay.</summary>
    private void AddTogether(Together t)
    {
        var box = Add(_page, new VBoxContainer());
        box.AddThemeConstantOverride("separation", 1);
        Add(box, new Label { Text = t.Label });
        int[]? from = null;
        int Mean() => (int)Math.Round(t.Keys.Average(k => _record[k]));
        int began = 0;
        HSlider slider = Slider(box, Mean, v =>
        {
            if (from is null) (from, began) = ([.. t.Keys.Select(k => _record[k])], Mean());
            for (int i = 0; i < from.Length; i++) _record[t.Keys[i]] = Math.Clamp(from[i] + v - began, 0, Schema.SliderMax);
            Commit(t.Label);
            Refresh();
        }, t.Low, t.High);
        slider.DragEnded += _ => { from = null; slider.SetValueNoSignal(Mean()); };
        _refresh.Add(() => { if (from is null) slider.SetValueNoSignal(Mean()); });
    }

    private Button Small(Node parent, string text, string tip, Action act)
    {
        Button b = Press(parent, text, act, "", "", tip);
        b.CustomMinimumSize = new Vector2(26, 24);
        b.AddThemeFontSizeOverride("font_size", 12);
        return b;
    }

    private static void Ramp(HSlider slider)
    {
        var ramp = new Gradient { Offsets = [.. Enumerable.Range(0, 8).Select(i => i / 7f)], Colors = [.. Enumerable.Range(0, 8).Select(i => Palette.Skin(new CharacterRecord { ["tone"] = i * 200 / 7 }).ToColor())] };
        slider.AddThemeStyleboxOverride("slider", new StyleBoxTexture { Texture = new GradientTexture1D { Gradient = ramp }, ContentMarginTop = 7, ContentMarginBottom = 7 });
        slider.AddThemeStyleboxOverride("grabber_area", new StyleBoxEmpty());
        slider.AddThemeStyleboxOverride("grabber_area_highlight", new StyleBoxEmpty());
    }

    private Func<int, Color>? ColourOf(Field f) => f.Key switch
    {
        "iris_left" => Iris,
        "iris_right" => i => i == 0 ? Iris(_record["iris_left"]) : Iris(i - 1),
        "hair_colour" => i => Palette.HairBase(i).ToColor(),
        "hair_roots" => i => Palette.HairBase(i == 0 ? _record["hair_colour"] : i - 1).ToColor(),
        "beard_colour" => i => i == 0 ? ColourOf(Schema.Fields[Schema.Index("hair_roots")])!(_record["hair_roots"]) : Palette.HairBase(i - 1).ToColor(),
        _ when f.Key.EndsWith("_dye") || f.Key.EndsWith("_dye2") => i => Palette.Dye(i).ToColor(),
        _ => null,
    };

    private static Color Iris(int i)
    {
        var r = new CharacterRecord { ["iris_left"] = i };
        (System.Numerics.Vector3 outer, System.Numerics.Vector3 inner) = Palette.IrisOf(r, true);
        return ((outer + inner) / 2).ToColor();
    }

    private void AddChoice(string label, string[] options, Func<int, Color>? colour, Func<int> get, Action<int> set)
    {
        var box = Add(_page, new VBoxContainer());
        var head = Add(box, new Label());
        var flow = Add(box, new HFlowContainer());
        var group = new ButtonGroup();
        var buttons = new List<Button>();
        for (int i = 0; i < options.Length; i++)
        {
            int value = i;
            Button b = Press(flow, colour is null ? options[i] : "", () => { set(value); Refresh(); }, "", colour is null ? "ChoiceButton" : "", options[i]);
            b.ToggleMode = true;
            b.ButtonGroup = group;
            if (colour is not null) b.CustomMinimumSize = new Vector2(36, 32);
            buttons.Add(b);
        }
        _refresh.Add(() =>
        {
            if (get() >= buttons.Count) return;
            for (int i = 0; i < buttons.Count; i++)
            {
                bool on = i == get();
                buttons[i].SetPressedNoSignal(on);
                if (colour is null) continue;
                foreach (string state in new[] { "normal", "hover", "pressed", "hover_pressed" })
                {
                    var swatch = new StyleBoxFlat { BgColor = colour(i), BorderColor = on ? _look.Token("paper_raised") : state == "hover" ? _look.Token("accent") : new Color(_look.Token("line"), 0.8f) };
                    swatch.SetBorderWidthAll(on ? 3 : 1);
                    swatch.SetCornerRadiusAll(4);
                    buttons[i].AddThemeStyleboxOverride(state, swatch);
                }
            }
            head.Text = colour is null ? label : $"{label}: {options[get()]}";
        });
    }
}
