using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Godot;
using MAO.Character;
using MAO.WorldLab.Figure;

namespace MAO.WorldLab.Making;

/// <summary>Looking at the person: where the camera goes, turning and the wheel.</summary>
public partial class Creator
{
    private string _shot = "part", _visited = Start;
    private float _turn = 0.35f, _turnTo = 0.35f, _zoom = 1;
    private bool _spin, _turning, _walking;
    private Vector3 _aim = new(0, 0.9f, 0);
    private float _far = 5.6f, _high = 2.4f;

    /// <summary>Turns the camera to a page's part of the body.</summary>
    private void Visit(string page)
    {
        if (page == _visited) return;
        _visited = page;
        if (page != Start && page != "Marks") _turnTo = _turn + Mathf.AngleDifference(_turn, Schema.PartOf(page).Turn);
        LookAt("part");
    }

    private void LookAt(string shot)
    {
        _shot = shot;
        _zoom = 1;
        foreach ((string name, Button b) in _shots) b.SetPressedNoSignal(name == shot);
        Move();
    }

    /// <summary>The view through your own eyes always holds the hands up; otherwise the walk button decides.</summary>
    private void Move() => _view.Motion = _shot == "hands" ? Motion.Hands : _walking ? Motion.Walk : Motion.Idle;

    public override void _UnhandledInput(InputEvent e)
    {
        if (e is InputEventMouseButton button)
        {
            if (button.ButtonIndex == MouseButton.Left && button.Pressed && Grab(button.Position)) return;
            if (button.ButtonIndex is MouseButton.Left or MouseButton.Right)
            {
                if (!button.Pressed) LetGo();
                _turning = button.Pressed;
            }
            if (button.Pressed && button.ButtonIndex is MouseButton.WheelUp or MouseButton.WheelDown)
                _zoom = Math.Clamp(_zoom * (button.ButtonIndex == MouseButton.WheelUp ? 0.92f : 1.087f), 0.4f, 3f);
        }
        else if (e is InputEventMouseMotion move)
        {
            if (_pull is not null) Drag(move.Position, move.ShiftPressed);
            else if (_turning) _turn = _turnTo += move.Relative.X * 0.008f;
        }
        else if (e.IsActionPressed("ui_cancel") && _share.Visible) CloseShare();
        else if (e is InputEventKey { Pressed: true, Keycode: Key.Z, CtrlPressed: true } key) Replace(key.ShiftPressed ? _history.Redo() : _history.Undo());
    }

    public override void _Process(double delta)
    {
        if (_view?.Meshes is not { } made) return;
        if (_spin && _pull is null) _turnTo += (float)delta * 0.5f;
        _turn = Mathf.Lerp(_turn, _turnTo, 1 - Mathf.Exp(-10 * (float)delta));
        bool own = _shot == "hands";
        _stage.Beside = own;
        _view.FirstPerson = own;
        _view.Rotation = new Vector3(0, own ? 0 : _turn, 0);
        if (own)
        {
            Vector3 head = _view.BonePlace("eye_l") with { X = 0 };
            Lens(2 * Mathf.Tan(Mathf.DegToRad(76f / 2)));
            _camera.LookAtFromPosition(head, head + new Vector3(0, -0.32f, 1));
        }
        else if (_pull is null)
        {
            // while a mark is pulled the camera stands still, or it would run after the hand
            float ease = 1 - Mathf.Exp(-9 * (float)delta), size = made.Body.Height / 1.72f;
            (Vector3 aim, float far, float high) = (new Vector3(0, made.Body.Height * 0.47f, 0), 5.6f, 2.35f * size);
            if (_shot == "face") (aim, far, high) = (new Vector3(0, made.Body.Points[_body.Joint("tip:l-eye")].Y + made.Lift - 0.03f, 0), 1.45f, 0.6f);
            else if (_shot == "part" && _visited != Start)
            {
                Part part = Schema.PartOf(_visited);
                (aim, far, high) = (_view.PlaceOf(part), part.Far, part.High * (part.Section == "Face" ? 1 : size));
            }
            _aim = _aim.Lerp(aim, ease);
            _far = Mathf.Lerp(_far, far, ease);
            _high = Mathf.Lerp(_high, high * _zoom, ease);
            _camera.LookAtFromPosition(_aim + new Vector3(0, 0.05f * _far, _far), _aim);
            Lens(_high / _far);
        }
        ShowGrips();
    }

    /// <summary>A lens shifted sideways, so that the person stands in the middle of the space beside the panel.</summary>
    private void Lens(float highPerMetre)
    {
        Vector2 size = GetViewport().GetVisibleRect().Size;
        float high = _camera.Near * highPerMetre, wide = high * size.X / size.Y;
        _camera.SetFrustum(high, new Vector2(-wide * PanelWidth / size.X / 2, 0), _camera.Near, _camera.Far);
    }
}
