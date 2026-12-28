using Godot;
using MAO.CharacterLab.Model;

namespace MAO.CharacterLab.View;

/// <summary>
/// The creator screen: categories on the left, the person on a turntable on the right. Every control writes one entry of the
/// record; the picture follows. Nothing is locked to a body type, and nothing here changes what a character can do.
/// </summary>
public partial class Creator : Node3D
{
    private const float PanelWidth = 452;
    private static readonly string[] Pages = ["Start", "Body", "Face", "Skin", "Marks", "Eyes", "Hair", "Shirt", "Trousers", "Coat", "Boots"];

    private readonly Look _look = new();
    private readonly Stage _stage = new();
    private readonly Camera3D _camera = new() { Near = 0.05f, Far = 40 };
    private BodyData _body = null!;
    private CharacterView _view = null!;
    private CharacterRecord _record = People.Person(0);
    private History _history = null!;
    private readonly Dictionary<string, Action> _refresh = [];
    private readonly Random _random = new();

    private readonly VBoxContainer _page = new() { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
    private readonly ScrollContainer _scroll = new() { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill, SizeFlagsVertical = Control.SizeFlags.ExpandFill, HorizontalScrollMode = ScrollContainer.ScrollMode.Disabled, FollowFocus = true };
    private readonly Dictionary<string, Button> _tabs = [];
    private readonly Label _title = new() { ThemeTypeVariation = "TitleLabel", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill }, _facts = new() { ThemeTypeVariation = "SmallLabel" }, _said = new() { AutowrapMode = TextServer.AutowrapMode.WordSmart };
    private readonly LineEdit _code = new() { Editable = false, SelectAllOnFocus = true }, _paste = new() { PlaceholderText = "MAOC1. ..." };
    private Button _vary = null!, _undo = null!, _redo = null!, _use = null!, _steady = null!;
    private PanelContainer _share = null!;
    private CharacterRecord? _guest;

    private string _current = "Start", _shot = "whole";
    private int _mark;
    private float _turn = 0.35f, _turnTo = 0.35f, _zoom = 1;
    private bool _spin, _drag, _bare;
    private Vector3 _aim = new(0, 0.9f, 0);
    private float _far = 5.6f;

    public override async void _Ready()
    {
        _body = new BodyData(Godot.FileAccess.GetFileAsBytes("res://data/body.bin"));
        _view = new CharacterView(_body);
        _history = new History(_record);
        AddChild(_stage);
        AddChild(_view);
        AddChild(_camera);
        _stage.Set("morning");
        GetViewport().Msaa3D = Viewport.Msaa.Msaa4X;
        BuildScreen();
        _view.Changed += ShowFacts;
        _view.Show(_record);
        ShowFacts();
        Open("Start");
        string? folder = OS.GetCmdlineUserArgs().FirstOrDefault(a => a.StartsWith("pages="))?[6..];
        if (folder is null) return;
        try { await TakePages(folder); }
        catch (Exception e) { GD.PrintErr(e); GetTree().Quit(1); }
    }

    // --- the record --------------------------------------------------------------------------------------------------

    /// <summary>Everything that changes the person goes through here: shown at once, and one step to undo.</summary>
    private void Commit(string what)
    {
        _history.Push(_record, what);
        Present();
    }

    private void Present()
    {
        CharacterRecord seen = (_guest ?? _record).Copy();
        if (_bare) seen["top"] = seen["legs_on"] = seen["coat"] = seen["boots"] = 0;
        _view.ShowSoon(seen);
        _undo.Disabled = !_history.CanUndo;
        _redo.Disabled = !_history.CanRedo;
    }

    private void Replace(CharacterRecord record)
    {
        _record = record.Copy();
        Present();
        if (_current == "Marks") Open("Marks");
        else foreach (Action refresh in _refresh.Values) refresh();
    }

    private void ShowFacts() => _facts.Text = _view.Meshes is not { } made ? "" :
        $"{made.Body.Height * 100:0} cm" + (made.Body.Softened.Count == 0 ? "" : "   eased: " + string.Join(", ", made.Body.Softened));

    // --- the screen --------------------------------------------------------------------------------------------------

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
    private void OneOf(Node parent, (string Name, string Text)[] options, string start, Action<string> pick)
    {
        var group = new ButtonGroup();
        foreach ((string name, string text) in options)
        {
            Button b = Press(parent, text, () => pick(name), "", "ChoiceButton");
            b.ToggleMode = true;
            b.ButtonGroup = group;
            b.SetPressedNoSignal(name == start);
        }
    }

    private void BuildScreen()
    {
        var layer = Add(this, new CanvasLayer());
        var root = Add(layer, new Control { Theme = _look.Theme, MouseFilter = Control.MouseFilterEnum.Ignore });
        root.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);

        var left = Add(root, new PanelContainer());
        left.AddThemeStyleboxOverride("panel", _look.Framed(14));
        left.SetAnchorsPreset(Control.LayoutPreset.LeftWide);
        (left.OffsetLeft, left.OffsetTop, left.OffsetRight, left.OffsetBottom) = (12, 12, PanelWidth, -12);
        var columns = Add(left, new HBoxContainer());
        columns.AddThemeConstantOverride("separation", 14);
        var names = Add(columns, new VBoxContainer());
        var group = new ButtonGroup();
        foreach (string page in Pages)
        {
            Button b = Press(names, page, () => Open(page), "", "ChoiceButton");
            b.CustomMinimumSize = new Vector2(92, 36);
            b.Alignment = HorizontalAlignment.Left;
            b.ToggleMode = true;
            b.ButtonGroup = group;
            _tabs[page] = b;
        }
        var right = Add(columns, new VBoxContainer { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        var head = Add(right, new HBoxContainer());
        head.AddChild(_title);
        _vary = Press(head, "Vary", () => { _record = Randomiser.Next(_record, _random.Next(), _current); _history.Rest(); Commit(""); Replace(_record); }, "repeat", "", "New random values for this page only");
        right.AddChild(_facts);
        right.AddChild(_scroll);
        var margin = Add(_scroll, new MarginContainer { SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        margin.AddThemeConstantOverride("margin_right", 12);
        margin.AddThemeConstantOverride("margin_top", 4);
        margin.AddChild(_page);
        _page.AddThemeConstantOverride("separation", 9);

        var top = Add(root, new HBoxContainer { GrowHorizontal = Control.GrowDirection.Begin });
        top.SetAnchorsPreset(Control.LayoutPreset.TopRight);
        (top.OffsetTop, top.OffsetRight, top.OffsetLeft) = (16, -16, -16);
        _undo = Press(top, "Undo", () => Replace(_history.Undo()), "undo");
        _redo = Press(top, "Redo", () => Replace(_history.Redo()), "redo");
        Press(top, "Someone new", () => { _record = Randomiser.Next(_record, _random.Next()); _history.Rest(); Commit(""); Replace(_record); }, "repeat", "", "A whole new random person; undo brings the last one back");
        Press(top, "Share", OpenShare, "save");

        var bottom = Add(root, new VBoxContainer { GrowHorizontal = Control.GrowDirection.Both, GrowVertical = Control.GrowDirection.Begin });
        bottom.SetAnchorsPreset(Control.LayoutPreset.CenterBottom);
        (bottom.OffsetLeft, bottom.OffsetRight, bottom.OffsetTop, bottom.OffsetBottom) = (PanelWidth / 2, PanelWidth / 2, -16, -16);
        var one = Add(bottom, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.Center });
        OneOf(one, [("whole", "Whole"), ("face", "Face"), ("hands", "Your own eyes")], "whole", s => { _shot = s; _zoom = 1; Move(); });
        Add(one, new VSeparator());
        OneOf(one, [("morning", "Morning"), ("dusk", "Dusk"), ("firelight", "Firelight")], "morning", s => { _stage.Set(s); _steady.Visible = s == "firelight"; });
        _steady = Press(one, "Steady", () => _stage.Steady = _steady.ButtonPressed, "", "ChoiceButton", "Stops the fire from flickering");
        _steady.ToggleMode = true;
        _steady.Visible = false;
        var two = Add(bottom, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.Center });
        Press(two, "", () => _turnTo -= Mathf.Pi / 4, "undo", "", "Turn left");
        Toggle(two, "Turntable", on => _spin = on);
        Press(two, "", () => _turnTo += Mathf.Pi / 4, "redo", "", "Turn right");
        Add(two, new VSeparator());
        Toggle(two, "Walk", on => { _walking = on; Move(); });
        Toggle(two, "Underwear only", on => { _bare = on; Present(); });

        var middle = Add(root, new CenterContainer { MouseFilter = Control.MouseFilterEnum.Ignore });
        middle.SetAnchorsAndOffsetsPreset(Control.LayoutPreset.FullRect);
        middle.OffsetLeft = PanelWidth;
        _share = Add(middle, new PanelContainer { Visible = false });
        _share.AddThemeStyleboxOverride("panel", _look.Framed(20));
        BuildShare(Add(_share, new VBoxContainer { CustomMinimumSize = new Vector2(440, 0) }));
        _undo.Disabled = _redo.Disabled = true;
    }

    private void Toggle(Node parent, string text, Action<bool> set)
    {
        Button b = Press(parent, text, () => { }, "", "ChoiceButton");
        b.ToggleMode = true;
        b.Toggled += on => set(on);
    }

    private void Open(string page)
    {
        _current = page;
        foreach ((string name, Button tab) in _tabs) tab.SetPressedNoSignal(name == page);
        _title.Text = page;
        _vary.Visible = Schema.Fields.Any(f => f.Group == page);
        _refresh.Clear();
        foreach (Node old in _page.GetChildren()) { _page.RemoveChild(old); old.QueueFree(); }
        _scroll.ScrollVertical = 0;
        if (page == "Start") BuildStart();
        else if (page == "Marks") BuildMarks();
        else foreach (Field f in Schema.Fields.Where(f => f.Group == page)) AddField(f);
    }

    private void BuildStart()
    {
        Add(_page, new Label { Text = "Begin with one of these people and change anything, or press Someone new.", ThemeTypeVariation = "DimLabel", AutowrapMode = TextServer.AutowrapMode.WordSmart });
        var grid = Add(_page, new GridContainer { Columns = 2 });
        for (int i = 0; i < People.All.Count; i++)
        {
            int index = i;
            Button b = Press(grid, People.All[i].Name, () => { _record = People.Person(index); _history.Rest(); Commit(""); Replace(_record); });
            b.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
            b.CustomMinimumSize = new Vector2(0, 40);
            b.Alignment = HorizontalAlignment.Left;
        }
    }

    // --- one entry ---------------------------------------------------------------------------------------------------

    private void AddField(Field f)
    {
        if (f.Kind == FieldKind.Slider) { _refresh[f.Key] = AddSlider(f.Label, f.Low, f.High, () => _record[f.Key], v => { _record[f.Key] = v; Commit(f.Key); }, f.Key == "tone"); return; }
        Func<int, Color>? colour = f.Key switch
        {
            "iris_left" => i => Iris(i),
            "iris_right" => i => i == 0 ? Iris(_record["iris_left"]) : Iris(i - 1),
            "hair_colour" => i => Palette.HairBase(i).ToColor(),
            "hair_roots" => i => Palette.HairBase(i == 0 ? _record["hair_colour"] : i - 1).ToColor(),
            _ when f.Key.EndsWith("_dye") || f.Key.EndsWith("_dye2") => i => Palette.Dye(i).ToColor(),
            _ => null,
        };
        _refresh[f.Key] = AddChoice(f.Label, f.Options, colour, () => _record[f.Key], v => { _record[f.Key] = v; _history.Rest(); Commit(f.Key); });
    }

    private static Color Iris(int i)
    {
        var r = new CharacterRecord { ["iris_left"] = i };
        (System.Numerics.Vector3 outer, System.Numerics.Vector3 inner) = Palette.IrisOf(r, true);
        return ((outer + inner) / 2).ToColor();
    }

    private Action AddSlider(string label, string low, string high, Func<int> get, Action<int> set, bool tone = false)
    {
        var box = Add(_page, new VBoxContainer());
        box.AddThemeConstantOverride("separation", 1);
        Add(box, new Label { Text = label });
        var slider = Add(box, new HSlider { MinValue = 0, MaxValue = Schema.SliderMax, Step = 1, CustomMinimumSize = new Vector2(0, 22), Value = get(), TooltipText = "Drag, or use the arrow keys" });
        if (tone)
        {
            var ramp = new Gradient { Offsets = [.. Enumerable.Range(0, 8).Select(i => i / 7f)], Colors = [.. Enumerable.Range(0, 8).Select(i => Palette.Skin(new CharacterRecord { ["tone"] = i * 200 / 7 }).ToColor())] };
            slider.AddThemeStyleboxOverride("slider", new StyleBoxTexture { Texture = new GradientTexture1D { Gradient = ramp }, ContentMarginTop = 7, ContentMarginBottom = 7 });
            slider.AddThemeStyleboxOverride("grabber_area", new StyleBoxEmpty());
            slider.AddThemeStyleboxOverride("grabber_area_highlight", new StyleBoxEmpty());
        }
        var ends = Add(box, new HBoxContainer());
        Add(ends, new Label { Text = low, ThemeTypeVariation = "SmallLabel", SizeFlagsHorizontal = Control.SizeFlags.ExpandFill });
        Add(ends, new Label { Text = high, ThemeTypeVariation = "SmallLabel" });
        // the wheel scrolls the page; a slider that also took it would change the person by accident
        slider.Scrollable = false;
        slider.ValueChanged += v => set((int)v);
        slider.DragEnded += _ => _history.Rest();
        return () => slider.SetValueNoSignal(get());
    }

    private Action AddChoice(string label, string[] options, Func<int, Color>? colour, Func<int> get, Action<int> set)
    {
        var box = Add(_page, new VBoxContainer());
        var head = Add(box, new Label());
        var flow = Add(box, new HFlowContainer());
        var group = new ButtonGroup();
        var buttons = new List<Button>();
        for (int i = 0; i < options.Length; i++)
        {
            int value = i;
            Button b = Press(flow, colour is null ? options[i] : "", () => set(value), "", colour is null ? "ChoiceButton" : "", options[i]);
            b.ToggleMode = true;
            b.ButtonGroup = group;
            if (colour is not null) b.CustomMinimumSize = new Vector2(36, 32);
            buttons.Add(b);
        }
        void Refresh()
        {
            buttons[get()].SetPressedNoSignal(true);
            for (int i = 0; i < buttons.Count; i++)
            {
                if (i != get()) buttons[i].SetPressedNoSignal(false);
                if (colour is null) continue;
                foreach (string state in new[] { "normal", "hover", "pressed", "hover_pressed" })
                {
                    bool on = i == get();
                    var swatch = new StyleBoxFlat { BgColor = colour(i), BorderColor = on ? _look.Token("paper_raised") : state == "hover" ? _look.Token("accent") : new Color(_look.Token("line"), 0.8f) };
                    swatch.SetBorderWidthAll(on ? 3 : 1);
                    swatch.SetCornerRadiusAll(4);
                    buttons[i].AddThemeStyleboxOverride(state, swatch);
                }
            }
            head.Text = colour is null ? label : $"{label}: {options[get()]}";
        }
        Refresh();
        foreach (Button b in buttons) b.Pressed += () => { foreach (Action refresh in _refresh.Values) refresh(); };
        return Refresh;
    }

    // --- tattoos and scars -------------------------------------------------------------------------------------------

    private void BuildMarks()
    {
        var add = Add(_page, new HBoxContainer());
        void New(MarkKind kind, int design)
        {
            _record.AddMark(new Mark(kind, design, kind == MarkKind.Tattoo ? 2 : 3, 100, 130, 90, 0, 0, 20));
            _mark = _record.Marks.Count - 1;
            _history.Rest();
            Commit("");
            Open("Marks");
        }
        Button tattoo = Press(add, "Add tattoo", () => New(MarkKind.Tattoo, 1), "new"), scar = Press(add, "Add scar", () => New(MarkKind.Scar, 0), "new");
        tattoo.Disabled = scar.Disabled = _record.Marks.Count == CharacterRecord.MaxMarks;
        _mark = Math.Clamp(_mark, 0, Math.Max(0, _record.Marks.Count - 1));
        if (_record.Marks.Count == 0)
        {
            Add(_page, new Label { Text = "No tattoos or scars yet. Up to eight can lie on the skin, also over each other.", ThemeTypeVariation = "DimLabel", AutowrapMode = TextServer.AutowrapMode.WordSmart });
            return;
        }
        AddChoice("Which one", [.. _record.Marks.Select((m, i) => $"{i + 1} {(m.Kind == MarkKind.Tattoo ? "tattoo" : "scar")}")], null, () => _mark, v => { _mark = v; CallDeferred(nameof(OpenMarks)); });
        Mark mark = _record.Marks[_mark];
        void Change(Func<Mark, Mark> change, string what)
        {
            _record.ReplaceMark(_mark, change(_record.Marks[_mark]));
            Commit($"mark{_mark}{what}");
        }
        TurnToMark();
        IReadOnlyList<Design> designs = mark.Kind == MarkKind.Tattoo ? Designs.Tattoos : Designs.Scars;
        Add(_page, new Label { Text = "Picture" });
        var flow = Add(_page, new HFlowContainer());
        for (int i = 0; i < designs.Count; i++)
        {
            int design = i;
            bool own = mark.Kind == MarkKind.Tattoo && i == Designs.Own;
            Button b = Press(flow, "", () => { _history.Rest(); Change(m => m with { Design = design }, "design"); CallDeferred(nameof(OpenMarks)); }, "", "ChoiceButton", own ? "your own drawing" : designs[i].Name);
            b.ToggleMode = true;
            b.SetPressedNoSignal(i == mark.Design);
            b.CustomMinimumSize = new Vector2(56, 56);
            b.ExpandIcon = true;
            if (own && _record.Drawing.Count == 0) b.Text = "Draw";
            else b.Icon = DrawPad.Picture(own ? _record.Drawing : designs[i].Lines, Colors.White, new Color(1, 1, 1, 0));
        }
        if (mark.Kind == MarkKind.Tattoo && mark.Design == Designs.Own) AddPad();
        AddChoice("Place", Mark.Places, null, () => _record.Marks[_mark].Place, v => { _history.Rest(); Change(m => m with { Place = v }, "place"); TurnToMark(); });
        AddSlider("Along", "up", "down", () => _record.Marks[_mark].Along, v => Change(m => m with { Along = v }, "along"));
        AddSlider("Around", "one way", "other way", () => _record.Marks[_mark].Around, v => { Change(m => m with { Around = v }, "around"); TurnToMark(); });
        AddSlider("Size", "small", "large", () => _record.Marks[_mark].Size, v => Change(m => m with { Size = v }, "size"));
        AddSlider("Turn", "", "", () => _record.Marks[_mark].Turn, v => Change(m => m with { Turn = v }, "turn"));
        if (mark.Kind == MarkKind.Tattoo) AddChoice("Ink", Mark.Inks, i => Palette.Ink(i).ToColor(), () => _record.Marks[_mark].Ink, v => { _history.Rest(); Change(m => m with { Ink = v }, "ink"); CallDeferred(nameof(OpenMarks)); });
        AddSlider("Age", "fresh", "faded", () => _record.Marks[_mark].Fade, v => Change(m => m with { Fade = v }, "fade"));
        Press(_page, "Remove", () => { _record.RemoveMark(_mark); _history.Rest(); Commit(""); CallDeferred(nameof(OpenMarks)); }, "close");
    }

    private bool _walking;

    /// <summary>The hands view always holds the hands up; otherwise the walk button decides.</summary>
    private void Move() => _view.Motion = _shot == "hands" ? Motion.Hands : _walking ? Motion.Walk : Motion.Idle;

    /// <summary>Turns the person so that the chosen mark faces the viewer.</summary>
    private void TurnToMark()
    {
        MarkPlacer.Frame f = MarkPlacer.Of(_body, _record.Marks[_mark]);
        float wish = -MathF.Atan2(f.Out.X, f.Out.Z);
        _turnTo = _turn + Mathf.AngleDifference(_turn, wish);
    }

    private void OpenMarks() => Open("Marks");

    private void AddPad()
    {
        Add(_page, new Label { Text = "Draw with the mouse", ThemeTypeVariation = "DimLabel" });
        var row = Add(_page, new HBoxContainer());
        var pad = Add(row, new DrawPad());
        pad.SetLines(_record.Drawing);
        var side = Add(row, new VBoxContainer());
        var note = Add(_page, new Label { ThemeTypeVariation = "DimLabel", AutowrapMode = TextServer.AutowrapMode.WordSmart, Visible = false });
        void Keep()
        {
            try { _record.SetDrawing(pad.Lines); note.Visible = false; }
            catch (RecordException e)
            {
                pad.SetLines(_record.Drawing);
                note.Text = $"That line was not kept: {e.Message}.";
                note.Visible = true;
                return;
            }
            _history.Rest();
            Commit("");
        }
        pad.Drawn += Keep;
        OneOf(side, [("4", "Fine"), ("8", "Middle"), ("16", "Broad")], "8", s => pad.PenWidth = int.Parse(s));
        Press(side, "Last line", () => { pad.SetLines(pad.Lines.SkipLast(1).ToList()); Keep(); }, "undo", "", "Takes the last line away");
        Press(side, "Clear", () => { pad.SetLines([]); Keep(); }, "close");
    }

    // --- share -------------------------------------------------------------------------------------------------------

    private void BuildShare(VBoxContainer box)
    {
        box.AddThemeConstantOverride("separation", 10);
        Add(box, new Label { Text = "Share this look", ThemeTypeVariation = "TitleLabel" });
        Add(box, new Label { Text = "The code holds only the look: no name and nothing about you.", ThemeTypeVariation = "DimLabel" });
        var mine = Add(box, new HBoxContainer());
        _code.SizeFlagsHorizontal = _paste.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
        mine.AddChild(_code);
        Press(mine, "Copy", () => { DisplayServer.ClipboardSet(_code.Text); Say("Copied.", "good"); }, "ok");
        Add(box, new Label { Text = "Or look at a code from someone else" });
        var theirs = Add(box, new HBoxContainer());
        theirs.AddChild(_paste);
        _paste.MaxLength = RecordFormat.MaxText;
        _paste.TextSubmitted += _ => Read();
        Press(theirs, "Look", Read, "find");
        box.AddChild(_said);
        var end = Add(box, new HBoxContainer { Alignment = BoxContainer.AlignmentMode.End });
        _use = Press(end, "Use this person", () =>
        {
            if (_guest is null) return;
            _record = _guest;
            _guest = null;
            _history.Rest();
            Commit("");
            CloseShare();
        }, "ok");
        Press(end, "Close", CloseShare, "close");
    }

    private void OpenShare()
    {
        _code.Text = RecordFormat.ToCode(_record);
        _paste.Text = "";
        _guest = null;
        _use.Visible = false;
        Say("", "text_dim");
        _share.Visible = true;
        _paste.GrabFocus();
    }

    /// <summary>Shows the person of a code without taking anything over.</summary>
    private void Read()
    {
        try
        {
            _guest = RecordFormat.FromCode(_paste.Text.Trim());
            Say("This is the person behind the code. Your own is kept until you choose.", "good");
        }
        catch (RecordException e)
        {
            _guest = null;
            Say($"Not taken: {e.Message}.", "refused");
        }
        _use.Visible = _guest is not null;
        Present();
    }

    private void CloseShare()
    {
        _guest = null;
        _share.Visible = false;
        Replace(_record);
    }

    private void Say(string text, string colour)
    {
        _said.Text = text;
        _said.AddThemeColorOverride("font_color", _look.Token(colour));
    }

    // --- looking at the person ---------------------------------------------------------------------------------------

    public override void _UnhandledInput(InputEvent e)
    {
        if (e is InputEventMouseButton button)
        {
            if (button.ButtonIndex == MouseButton.Left) _drag = button.Pressed;
            if (button.Pressed && button.ButtonIndex is MouseButton.WheelUp or MouseButton.WheelDown)
                _zoom = Math.Clamp(_zoom * (button.ButtonIndex == MouseButton.WheelUp ? 0.92f : 1.087f), 0.45f, 1.3f);
        }
        else if (e is InputEventMouseMotion move && _drag) _turn = _turnTo += move.Relative.X * 0.008f;
        else if (e.IsActionPressed("ui_cancel") && _share.Visible) CloseShare();
        else if (e is InputEventKey { Pressed: true, Keycode: Key.Z, CtrlPressed: true } key) Replace(key.ShiftPressed ? _history.Redo() : _history.Undo());
    }

    public override void _Process(double delta)
    {
        if (_view?.Meshes is not { } made) return;
        if (_spin) _turnTo += (float)delta * 0.5f;
        _turn = Mathf.Lerp(_turn, _turnTo, 1 - Mathf.Exp(-10 * (float)delta));
        bool own = _shot == "hands";
        _stage.Beside = own;
        _view.FirstPerson = own;
        _view.Rotation = new Vector3(0, own ? 0 : _turn, 0);
        float ease = 1 - Mathf.Exp(-9 * (float)delta);
        if (own)
        {
            Vector3 head = _view.BonePlace("eye_l") with { X = 0 };
            Aim(76);
            _camera.LookAtFromPosition(head, head + new Vector3(0, -0.32f, 1));
            return;
        }
        float eyes = made.Body.Points[_body.Joint("tip:l-eye")].Y + made.Lift;
        _aim = _aim.Lerp(new Vector3(0, _shot == "face" ? eyes - 0.03f : made.Body.Height * 0.47f, 0), ease);
        _far = Mathf.Lerp(_far, (_shot == "face" ? 1.45f : 5.6f) * _zoom, ease);
        Aim(24);
        _camera.LookAtFromPosition(_aim + new Vector3(0, 0.05f * _far, _far), _aim);
    }

    /// <summary>A lens shifted sideways, so that the person stands in the middle of the space beside the panel.</summary>
    private void Aim(float fov)
    {
        Vector2 size = GetViewport().GetVisibleRect().Size;
        float high = 2 * _camera.Near * Mathf.Tan(Mathf.DegToRad(fov / 2)), wide = high * size.X / size.Y;
        _camera.SetFrustum(high, new Vector2(-wide * PanelWidth / size.X / 2, 0), _camera.Near, _camera.Far);
    }

    // --- pictures of every page for review ---------------------------------------------------------------------------

    private async Task TakePages(string folder)
    {
        async Task Shoot(string name)
        {
            for (int i = 0; i < 14 || _view.Busy; i++) await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);
            await ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
            GetViewport().GetTexture().GetImage().SavePng($"{folder}/{name}.png");
        }
        await Shoot("0_start");
        foreach (string page in new[] { "Body", "Skin", "Hair", "Coat" })
        {
            if (page == "Skin") _shot = "face";
            if (page == "Coat") { _shot = "whole"; Replace(People.Person(1)); }
            Open(page);
            await Shoot(page.ToLowerInvariant());
        }
        Replace(People.Person(4));
        Open("Marks");
        await Shoot("marks");
        _record.ReplaceMark(0, _record.Marks[0] with { Design = Designs.Own });
        _record.SetDrawing([new PenLine(10, [(40, 200), (90, 60), (130, 190), (170, 60), (215, 200)])]);
        Commit("");
        Open("Marks");
        await Shoot("draw");
        _shot = "hands";
        Move();
        await Shoot("own_eyes");
        OpenShare();
        _paste.Text = "MAOC7.AAAA";
        Read();
        await Shoot("share");
        CloseShare();
        GetTree().Quit();
    }
}
