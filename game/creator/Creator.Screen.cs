using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>The fixed parts of the screen, and which page is open.</summary>
public partial class Creator
{
    private const float PanelWidth = 520;

    private readonly VBoxContainer _page = new() { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill }, _parts = new();
    private readonly ScrollContainer _scroll = new() { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill, SizeFlagsVertical = Control.SizeFlags.ExpandFill, HorizontalScrollMode = ScrollContainer.ScrollMode.Disabled, FollowFocus = true };
    private readonly Label _title = new() { ThemeTypeVariation = "TitleLabel", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
    private readonly Label _facts = new() { ThemeTypeVariation = "SmallLabel", TextOverrunBehavior = TextServer.OverrunBehavior.TrimEllipsis, MouseFilter = Control.MouseFilterEnum.Pass };
    private readonly LineEdit _find = new() { PlaceholderText = "Find a control, for example: lip", ClearButtonEnabled = true, SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
    private readonly Dictionary<string, Button> _sections = [], _shots = [];
    private Button _undo = null!, _redo = null!, _vary = null!, _lock = null!, _reset = null!, _steady = null!;
    private string _section = "";

    private static T Add<T>(Node parent, T child) where T : Node
    {
        parent.AddChild(child);
        return child;
    }

    private Button Press(Node parent, string text, Action act, string icon = "", string style = "", string tip = "")
    {
        var b = Add(parent, new Button { Text = text, TooltipText = tip, CustomMinimumSize = new Vector2(0, 32) });
        if (style != "") b.ThemeTypeVariation = style;
        if (icon != "") b.Icon = _look.Icon(icon, 18);
        b.Pressed += act;
        return b;
    }

    /// <summary>A row of buttons of which one is on.</summary>
    private Dictionary<string, Button> OneOf(Node parent, (string Name, string Text)[] options, string start, Action<string> pick)
    {
        var group = new ButtonGroup();
        var made = new Dictionary<string, Button>();
        foreach ((string name, string text) in options)
        {
            Button b = Press(parent, text, () => pick(name), "", "ChoiceButton");
            b.ToggleMode = true;
            b.ButtonGroup = group;
            b.SetPressedNoSignal(name == start);
            made[name] = b;
        }
        return made;
    }

    private Button Toggle(Node parent, string text, bool start, Action<bool> set, string tip = "")
    {
        Button b = Press(parent, text, () => { }, "", "ChoiceButton", tip);
        b.ToggleMode = true;
        b.SetPressedNoSignal(start);
        b.Toggled += on => set(on);
        return b;
    }

    private void BuildScreen()
    {
        var layer = Add(this, new CanvasLayer());
        var root = Add(layer, new Control { Theme = _look.Theme, MouseFilter = Control.MouseFilterEnum.Ignore });
        root.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        _grips.Look = _look;
        root.AddChild(_grips);
        _grips.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);

        var left = Add(root, new PanelContainer());
        left.AddThemeStyleboxOverride("panel", _look.Framed(14));
        left.SetAnchorsPreset(Control.LayoutPreset.LeftWide);
        (left.OffsetLeft, left.OffsetTop, left.OffsetRight, left.OffsetBottom) = (12, 12, PanelWidth, -12);
        BuildPanel(Add(left, new VBoxContainer()));

        var top = Add(root, new HBoxContainer { GrowHorizontal = Control.GrowDirection.Begin });
        top.SetAnchorsPreset(Control.LayoutPreset.TopRight);
        (top.OffsetTop, top.OffsetRight, top.OffsetLeft) = (16, -16, -16);
        _undo = Press(top, "Undo", () => Replace(_history.Undo()), "undo");
        _redo = Press(top, "Redo", () => Replace(_history.Redo()), "redo");
        Press(top, "Someone new", () => Become(Randomiser.Next(_record, _random.Next(), null, _locked)), "repeat", "", "A whole new random person, except the locked pages. Undo brings the last one back");
        Press(top, "Share", OpenShare, "save");

        var bottom = Add(root, new VBoxContainer { GrowHorizontal = Control.GrowDirection.Both, GrowVertical = Control.GrowDirection.Begin });
        bottom.SetAnchorsPreset(Control.LayoutPreset.CenterBottom);
        (bottom.OffsetLeft, bottom.OffsetRight, bottom.OffsetTop, bottom.OffsetBottom) = (PanelWidth / 2, PanelWidth / 2, -16, -16);
        var one = Add(bottom, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.Center });
        foreach ((string name, Button b) in OneOf(one, [("part", "This part"), ("whole", "Whole"), ("face", "Face"), ("hands", "Your own eyes")], _shot, LookAt)) _shots[name] = b;
        Add(one, new VSeparator());
        OneOf(one, [("morning", "Morning"), ("dusk", "Dusk"), ("firelight", "Firelight")], "morning", s => { _stage.Set(s); _steady.Visible = s == "firelight"; });
        _steady = Toggle(one, "Steady", false, on => _stage.Steady = on, "Stops the fire from flickering");
        _steady.Visible = false;
        var two = Add(bottom, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.Center });
        Press(two, "", () => _turnTo -= Mathf.Pi / 4, "undo", "", "Turn left");
        Toggle(two, "Turntable", false, on => _spin = on);
        Press(two, "", () => _turnTo += Mathf.Pi / 4, "redo", "", "Turn right");
        Add(two, new VSeparator());
        Toggle(two, "Shape by hand", _byHand, on => _byHand = on, "Point at the body or face and drag a mark. Hold Shift to change one side only. Drag beside the person, or with the right button, to turn");
        Toggle(two, "Walk", false, on => { _walking = on; Move(); });
        Toggle(two, "Underwear only", false, on => { _bare = on; Present(); });

        var three = Add(bottom, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.Center });
        OneOf(three, [.. Enum.GetValues<Mood>().Select(m => (m.ToString(), m.ToString()))], nameof(Mood.Calm), m => _view.Feel(Enum.Parse<Mood>(m)));
        Press(three, "Talk", () => _view.Say("Hello there. This is how I look when I speak to you."), "", "", "Only to try the face: moods and speech are not part of the look");

        var middle = Add(root, new CenterContainer { MouseFilter = Control.MouseFilterEnum.Ignore });
        middle.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        middle.OffsetLeft = PanelWidth;
        _share = Add(middle, new PanelContainer { Visible = false });
        _share.AddThemeStyleboxOverride("panel", _look.Framed(20));
        BuildShare(Add(_share, new VBoxContainer { CustomMinimumSize = new Vector2(440, 0) }));
        _undo.Disabled = _redo.Disabled = true;
    }

    private void BuildPanel(VBoxContainer panel)
    {
        panel.AddThemeConstantOverride("separation", 8);
        var tabs = Add(panel, new HBoxContainer());
        foreach ((string name, Button b) in OneOf(tabs, [.. Schema.Sections.Prepend(Start).Select(s => (s, s))], Start, s => Open(s == Start ? Start : Schema.Parts.First(p => p.Section == s).Name)))
        {
            b.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
            _sections[name] = b;
        }
        panel.AddChild(_find);
        _find.TextChanged += text => Open(text.Trim() == "" ? _before : Search);
        var columns = Add(panel, new HBoxContainer { SizeFlagsVertical = Control.SizeFlags.ExpandFill });
        columns.AddThemeConstantOverride("separation", 12);
        columns.AddChild(_parts);
        var right = Add(columns, new VBoxContainer { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        right.AddChild(_title);
        var head = Add(right, new HBoxContainer { CustomMinimumSize = new Vector2(0, 32) });
        _facts.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
        head.AddChild(_facts);
        _lock = Press(head, "", ToggleLock, "", "ChoiceButton");
        _lock.ToggleMode = true;
        _vary = Press(head, "Vary", () => Become(Randomiser.Next(_record, _random.Next(), _current, _locked)), "repeat", "", "New random values for this page only");
        _reset = Press(head, "Reset", () => ResetPart(_current), "undo", "", "This page back to the start");
        right.AddChild(_scroll);
        var margin = Add(_scroll, new MarginContainer { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        margin.AddThemeConstantOverride("margin_right", 12);
        margin.AddThemeConstantOverride("margin_top", 4);
        margin.AddChild(_page);
        _page.AddThemeConstantOverride("separation", 10);
    }

    private string _before = Start;

    /// <summary>Opens a page and turns the camera to it.</summary>
    private void Open(string page)
    {
        if (page != Search && _find.Text != "") _find.Text = "";
        if (_current != Search) _before = _current;
        _current = page;
        if (page != Search) Visit(page);
        _scroll.ScrollVertical = 0;
        Rebuild();
    }

    /// <summary>Writes the open page again, where it was scrolled to.</summary>
    private void Rebuild()
    {
        ShowParts();
        bool fields = Schema.Fields.Any(f => f.Group == _current);
        _title.Text = _current;
        _vary.Visible = _lock.Visible = _reset.Visible = fields;
        _lock.SetPressedNoSignal(_locked.Contains(_current));
        _lock.Icon = _look.Lock(_locked.Contains(_current), 18);
        _lock.TooltipText = _locked.Contains(_current) ? "Locked: random people keep this page" : "Lock this page, so that random people keep it";
        _vary.Disabled = _locked.Contains(_current);
        _refresh.Clear();
        foreach (Node old in _page.GetChildren()) { _page.RemoveChild(old); old.QueueFree(); }
        if (_current == Start) BuildStart();
        else if (_current == Search) BuildSearch();
        else if (_current == "Marks") BuildMarks();
        else BuildPart();
        Refresh();
    }

    private void ShowParts()
    {
        _section = _current == Start ? Start : _current == Search ? "" : Schema.PartOf(_current).Section;
        foreach ((string name, Button tab) in _sections) tab.SetPressedNoSignal(name == _section);
        foreach (Node old in _parts.GetChildren()) { _parts.RemoveChild(old); old.QueueFree(); }
        Part[] rows = [.. Schema.Parts.Where(p => p.Section == _section)];
        _parts.Visible = rows.Length > 0;
        if (rows.Length == 0) return;
        foreach ((string name, Button b) in OneOf(_parts, [.. rows.Select(p => (p.Name, p.Name))], _current, Open))
        {
            b.CustomMinimumSize = new Vector2(142, 34);
            b.Alignment = HorizontalAlignment.Left;
            if (!_locked.Contains(name)) continue;
            b.Icon = _look.Lock(true, 14);
            b.IconAlignment = HorizontalAlignment.Right;
        }
    }

    private void ToggleLock()
    {
        if (!_locked.Remove(_current)) _locked.Add(_current);
        Rebuild();
    }

    private void BuildStart()
    {
        Note("Begin with one of these people and change anything, or press Someone new.");
        var grid = Add(_page, new GridContainer { Columns = 2 });
        for (int i = 0; i < People.All.Count; i++)
        {
            int index = i;
            Button b = Press(grid, People.All[i].Name, () => Become(People.Person(index)));
            b.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
            b.CustomMinimumSize = new Vector2(0, 40);
            b.Alignment = HorizontalAlignment.Left;
        }
    }

    private void Note(string text) => Add(_page, new Label { Text = text, ThemeTypeVariation = "DimLabel", AutowrapMode = TextServer.AutowrapMode.WordSmart });
}
