using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>Passing a look on as a line of text, and looking at one from somebody else.</summary>
public partial class Creator
{
    private readonly Label _said = new() { AutowrapMode = TextServer.AutowrapMode.WordSmart };
    private readonly LineEdit _code = new() { Editable = false, SelectAllOnFocus = true }, _paste = new() { PlaceholderText = RecordFormat.CodeStart + " ..." };
    private Button _use = null!;
    private PanelContainer _share = null!;
    private CharacterRecord? _guest;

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
}
