using Godot;
using System;
// Voxel Tools is a GDExtension: no typed C# API exists; everything goes through ClassDB/Call/Get/Set.
public partial class Smoke : Node3D
{
    const int ZOff = 8;
    int checks, fails;
    void Check(bool ok, string label) { checks++; if (ok) GD.Print("PASS ", label); else { fails++; GD.Print("FAIL ", label); } }
    float? RayZ()
    {
        var q = PhysicsRayQueryParameters3D.Create(new Vector3(7.5f, 2.5f, 12f + ZOff), new Vector3(7.5f, 2.5f, 2f + ZOff));
        var hit = GetWorld3D().DirectSpaceState.IntersectRay(q);
        if (hit.Count == 0) return null;
        return ((Vector3)hit["position"]).Z - ZOff;
    }
    public override async void _Ready()
    {
        GD.Print("C# smoke, Godot ", Engine.GetVersionInfo()["string"]);
        var lib = (GodotObject)ClassDB.Instantiate("VoxelBlockyLibrary");
        var air = ClassDB.Instantiate("VoxelBlockyModelEmpty"); var cube = ClassDB.Instantiate("VoxelBlockyModelCube");
        lib.Call("add_model", air); lib.Call("add_model", cube); lib.Call("bake");
        var mesher = (GodotObject)ClassDB.Instantiate("VoxelMesherBlocky"); mesher.Set("library", lib);
        var gen = (GodotObject)GD.Load<GDScript>("res://game/ridge_generator.gd").New().AsGodotObject();
        var terrain = (Node)ClassDB.Instantiate("VoxelTerrain");
        terrain.Set("mesher", mesher); terrain.Set("generator", gen);
        terrain.Set("bounds", new Aabb(new Vector3(0, 0, ZOff), new Vector3(16, 8, 16)));
        terrain.Set("max_view_distance", 64);
        AddChild(terrain);
        var viewer = (Node3D)ClassDB.Instantiate("VoxelViewer"); viewer.Set("view_distance", 64); AddChild(viewer);
        viewer.GlobalPosition = new Vector3(8, 4, 16);
        var tool = (GodotObject)terrain.Call("get_voxel_tool"); tool.Set("channel", 0);
        var area = new Aabb(new Vector3(0, 0, ZOff), new Vector3(16, 8, 16));
        ulong t0 = Time.GetTicksMsec();
        while (!(bool)terrain.Call("is_area_meshed", area) && Time.GetTicksMsec() - t0 < 30000) await ToSignal(GetTree(), SceneTree.SignalName.PhysicsFrame);
        for (int i = 0; i < 4; i++) await ToSignal(GetTree(), SceneTree.SignalName.PhysicsFrame);
        var z0 = RayZ();
        Check(z0.HasValue && Mathf.IsEqualApprox(z0.Value, 11f), "C#: ray hits ridge at z=11 via reflection API");
        for (int z = 10; z > 6; z--) tool.Call("set_voxel", new Vector3I(7, 2, z + ZOff), 0);
        t0 = Time.GetTicksMsec(); float? z1 = null;
        while (Time.GetTicksMsec() - t0 < 30000) { z1 = RayZ(); if (z1.HasValue && Mathf.IsEqualApprox(z1.Value, 7f)) break; await ToSignal(GetTree(), SceneTree.SignalName.PhysicsFrame); }
        Check(z1.HasValue && Mathf.IsEqualApprox(z1.Value, 7f), "C#: ray reaches z=7 after four digs across seam");
        GD.Print($"RESULT {checks - fails}/{checks} C# smoke checks passed");
        GetTree().Quit(fails == 0 ? 0 : 1);
    }
}
