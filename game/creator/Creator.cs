using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>
/// The creator screen: parts of the person on the left, the person on a turntable on the right. Every control writes entries of
/// the record; the picture follows. The pages come from the rows in Schema. Nothing is locked to a body type, and nothing here
/// changes what a character can do. The other files of this class: Screen (layout), Controls, Marks, Share, Camera, Pull
/// (shaping by hand) and Pictures (for review).
/// </summary>
public partial class Creator : Node3D
{
    private const string Start = "Start", Search = "Search";

    private readonly Look _look = new();
    private readonly Stage _stage = new();
    private readonly Camera3D _camera = new() { Near = 0.05f, Far = 40 };
    private BodyData _body = null!;
    private CharacterView _view = null!;
    private CharacterRecord _record = People.Person(0);
    private History _history = null!;
    private readonly Random _random = new();

    private string _current = Start;
    private bool _bare;
    /// <summary>Pages that random people leave alone.</summary>
    private readonly HashSet<string> _locked = [];

    public override async void _Ready()
    {
        _body = new BodyData(Godot.FileAccess.GetFileAsBytes("res://body/data/body.bin"), Godot.FileAccess.GetFileAsBytes("res://body/data/face.bin"));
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
        Open(Start);
        string? folder = OS.GetCmdlineUserArgs().FirstOrDefault(a => a.StartsWith("pages="))?[6..];
        if (folder is null) return;
        try { await TakePages(folder); }
        catch (Exception e) { GD.PrintErr(e); GetTree().Quit(1); }
    }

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

    /// <summary>Another person, or an earlier state: the page is written again.</summary>
    private void Replace(CharacterRecord record)
    {
        _record = record.Copy();
        Present();
        Rebuild();
    }

    /// <summary>A change of many entries at once, as one step.</summary>
    private void Become(CharacterRecord record)
    {
        _history.Rest();
        _record = record;
        Commit("");
        Replace(_record);
    }

    /// <summary>Puts a whole page back to how a new record has it.</summary>
    private void ResetPart(string part)
    {
        CharacterRecord next = _record.Copy();
        foreach (Field f in Schema.Fields.Where(f => f.Group == part)) next[f.Key] = f.Default;
        Become(next);
    }

    private void ShowFacts()
    {
        _facts.Text = _view.Meshes is not { } made ? "" :
        $"{made.Body.Height * 100:0} cm" + (made.Body.Softened.Count == 0 ? "" : "   eased: " + string.Join(", ", made.Body.Softened));
        _facts.TooltipText = _facts.Text;
    }
}
