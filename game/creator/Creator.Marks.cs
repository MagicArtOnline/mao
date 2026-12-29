using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>The page of tattoos and scars.</summary>
public partial class Creator
{
    private int _mark;

    private void BuildMarks()
    {
        var add = Add(_page, new HBoxContainer());
        void New(MarkKind kind, int design)
        {
            _record.AddMark(new Mark(kind, design, kind == MarkKind.Tattoo ? 2 : 3, 100, 130, 90, 0, 0, 20));
            _mark = _record.Marks.Count - 1;
            _history.Rest();
            Commit("");
            Rebuild();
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

    /// <summary>Turns the person so that the chosen mark faces the viewer.</summary>
    private void TurnToMark()
    {
        MarkPlacer.Frame f = MarkPlacer.Of(_body, _record.Marks[_mark]);
        float wish = -MathF.Atan2(f.Out.X, f.Out.Z);
        _turnTo = _turn + Mathf.AngleDifference(_turn, wish);
    }

    private void OpenMarks() => Rebuild();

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
}
