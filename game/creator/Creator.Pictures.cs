using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>Pictures of the screen for review: pages=folder.</summary>
public partial class Creator
{
    private async Task TakePages(string folder)
    {
        async Task Settle()
        {
            for (int i = 0; i < 24 || _view.Busy; i++) await ToSignal(GetTree(), SceneTree.SignalName.ProcessFrame);
        }
        async Task Shoot(string name)
        {
            await Settle();
            await ToSignal(RenderingServer.Singleton, RenderingServer.SignalName.FramePostDraw);
            GetViewport().GetTexture().GetImage().SavePng($"{folder}/{name}.png");
        }
        // time runs slowly on a software renderer; the camera must still arrive
        Engine.TimeScale = 6;
        await Shoot("01_start");
        Open("Build");
        await Shoot("02_build");
        _locked.Add("Nose");
        _more.Add("Nose");
        Open("Nose");
        await Shoot("03_nose_detail");
        _split.Add("eye_height");
        _record["eye_height_right"] = 135;
        _record["eye_size"] = 140;
        Commit("");
        Open("Eyes");
        await Shoot("04_eyes_left_right");

        Open("Jaw and chin");
        await Settle();
        (Handle Handle, bool Right, Vector2 At) chin = InSight().First(g => g.Handle.Name == "Chin");
        if (!Grab(chin.At)) throw new InvalidOperationException("the chin cannot be taken hold of");
        int before = _record["chin"];
        Drag(chin.At + new Vector2(0, 60), false);
        await Shoot("05_shape_by_hand");
        Vector2 after = _camera.UnprojectPosition(_view.PointPlace(PointOf(chin.Handle, false)));
        GD.Print($"pulled the chin 60 pixels down: chin {before} to {_record["chin"]}, the place moved {after.Y - chin.At.Y:0} pixels");
        LetGo();

        _find.Text = "lip";
        Open(Search);
        Visit("Mouth");
        await Shoot("06_search");
        Replace(People.Person(12));
        Open("Arms");
        await Shoot("07_arms");
        Replace(People.Person(1));
        Open("Coat");
        await Shoot("08_coat");
        _record["hair_roots"] = 7;
        _record["beard"] = 3;
        Commit("");
        Open("Hair");
        _scroll.ScrollVertical = 10_000;
        await Settle();
        _scroll.ScrollVertical = 10_000;
        await Shoot("13_hair_beard");
        Replace(People.Person(4));
        Open("Marks");
        await Shoot("09_marks");
        _record.ReplaceMark(0, _record.Marks[0] with { Design = Designs.Own });
        _record.SetDrawing([new PenLine(10, [(40, 200), (90, 60), (130, 190), (170, 60), (215, 200)])]);
        Commit("");
        Rebuild();
        await Shoot("10_draw");
        LookAt("hands");
        await Shoot("11_own_eyes");
        LookAt("whole");
        OpenShare();
        _paste.Text = "MAOC7.AAAA";
        Read();
        await Shoot("12_share");
        CloseShare();
        GetTree().Quit();
    }
}
