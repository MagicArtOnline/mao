using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using Godot;
using MAO.WorldGen;
using GDictionary = Godot.Collections.Dictionary;

namespace MAO.WorldLab;

/// <summary>
/// Shows the generated world around the viewer. Worker threads make the chunks; the main thread only hands them to the engine, for at
/// most Budget milliseconds a frame.
///
/// The picture changes as a whole: a plan names every chunk around the viewer, its pieces are made and handed over hidden, and when the
/// last one is there they are shown in one frame. Until then the old picture stays, so there is never a hole nor a seam between two
/// levels of detail. New pieces fade in over the old ones, and only then do the old ones fade out.
///
/// What the player walks into is made separately, near the player and first of all. Holds says when it is not there yet.
///
/// The scene stays near its own origin: Origin says which place of the world lies there. It moves in steps of Shift metres, after which
/// every pattern of the shaders repeats, so nothing on the ground moves.
/// </summary>
public partial class LandStream : Node3D
{
    /// <summary>Metres the origin moves at a time, and the distance from it at which it does.</summary>
    public const int Shift = 10_000;
    private const double ShiftAt = 7_500;
    /// <summary>The player walks into land this near, and it is kept until it is this far away.</summary>
    private const float SolidNear = 44, SolidFar = 76;
    /// <summary>Metres below a body where the ground has to be there, and from the edge of the drawn land where a body waits.</summary>
    private const float GroundBelow = 8, EdgeMargin = 100;
    private const float CloseNear = 16, CloseFar = 28;
    /// <summary>The picture is planned anew when the viewer is this far from the middle of the last plan, and a plan is given up at this.</summary>
    private const double Stale = 12, Lost = 220;
    /// <summary>Metres from which the inside of a cave is drawn.</summary>
    private const float CaveReach = 140;
    private const float FadeSeconds = 0.25f;
    /// <summary>The finest level of the first picture, so that something is there at once, and of one in the fastest flight.</summary>
    private const int Coarsest = 4;

    /// <summary>Metres of land in every direction.</summary>
    public double Reach { get; set; } = 1900;
    /// <summary>Milliseconds a frame for handing pieces to the engine.</summary>
    public double Budget { get; set; } = 2;

    private World _world = null!;
    private ILandDress _dress = null!;
    private LandWorkers? _workers;
    private Node3D _warm = null!;
    private Rect2 _hole;
    private double _level;
    private long _originX, _originZ;

    private sealed record Plan(double X, double Y, double Z, HashSet<ChunkRequest> Chunks, int Finest, double Reach);
    private Plan? _shownPlan, _nextPlan;
    private int _finest = Coarsest;
    private long _planned;
    private double _planSeconds = 1;
    // null for a chunk without anything in it
    private Dictionary<ChunkRequest, LandPiece?> _shown = [];
    private readonly Dictionary<ChunkRequest, LandPiece?> _ready = [], _solid = [], _close = [];
    private readonly List<LandPiece> _coming = [], _going = [];
    private float _fade = 1;

    private readonly Queue<(LandPiece Piece, int Size, Action Do)> _urgentSteps = new(), _steps = new();
    private readonly Queue<LandPiece> _leaving = new();
    private readonly Stack<LandPiece> _spare = new();
    private double _sizeCost = 0.0005; // milliseconds per unit of size, learned while running
    private Vector3 _viewer, _facing, _velocity;
    private double _sinceAsked = 1;
    private bool _failed;

    private int _frames, _late, _swaps, _shifts, _held;
    private double _worst, _spent, _worstStep, _worstPlan;

    /// <summary>
    /// dress is the look's ILandDress. hole is the rectangle of the world, seen from above, that the hand-made place covers itself.
    /// </summary>
    public void Setup(long seed, GodotObject dress, Rect2 hole)
    {
        _world = new World(new WorldSpec((ulong)seed, WorldSpec.EarthHalfSize, Station.Site));
        _level = _world.LevelOf(Station.Site);
        _dress = (ILandDress)dress;
        _hole = hole;
        // leave most of the machine to the game
        WarmUp();
        _workers = new LandWorkers(Math.Clamp(System.Environment.ProcessorCount / 2 - 1, 1, 4), (job, cancel) => MadeLand.Of(_world, _dress, job, _hole, cancel));
    }

    /// <summary>
    /// Shows one of everything deep under the ground until the first picture, so the graphics card's programs are made while the lab
    /// loads and not in the middle of a walk. They stay, hidden, so that the engine always holds the materials itself.
    /// </summary>
    private void WarmUp()
    {
        _warm = new Node3D { Position = new Vector3(0, -900, 0) };
        AddChild(_warm);
        var corner = new Godot.Collections.Array();
        corner.Resize((int)Mesh.ArrayType.Max);
        corner[(int)Mesh.ArrayType.Vertex] = new[] { Vector3.Zero, Vector3.Right, Vector3.Back };
        corner[(int)Mesh.ArrayType.Normal] = new[] { Vector3.Up, Vector3.Up, Vector3.Up };
        corner[(int)Mesh.ArrayType.Index] = new[] { 0, 1, 2 };
        var water = corner.Duplicate();
        corner[(int)Mesh.ArrayType.Custom0] = corner[(int)Mesh.ArrayType.Custom1] = new byte[12];
        water[(int)Mesh.ArrayType.Color] = new[] { Colors.White, Colors.White, Colors.White };
        water[(int)Mesh.ArrayType.TexUV] = new Vector2[3];
        var one = new LandPiece();
        one.SetGround(corner.Duplicate(), _dress.Ground, true, 0);
        one.SetWater(water, _dress.Water);
        var row = new float[] { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0 };
        foreach (var kind in _dress.Kinds) one.AddPatch(new LandPatch(0, kind.Custom ? row : row[..12], new Aabb(-Vector3.One, Vector3.One * 2)), kind);
        var fading = new LandPiece();
        fading.SetGround(corner, _dress.GroundFading, true, 0);
        foreach (var piece in new[] { one, fading })
        {
            piece.Root.Visible = true;
            _warm.AddChild(piece.Root);
        }
    }

    public override void _ExitTree()
    {
        _workers?.Dispose();
        foreach (var piece in _spare) piece.Root.Free();
        _spare.Clear();
    }

    // ---- places ----

    /// <summary>Height of the generated ground in the scene, at a place of the scene.</summary>
    public float HeightAt(float x, float z) => (float)(_world.Ground(x + (double)_originX, z + (double)_originZ) - _level);

    /// <summary>The region that shapes a place of the scene most: "hills", "swamp", "ridge" or "glass".</summary>
    public string RegionAt(float x, float z) => _world.RegionsAt(x + (double)_originX, z + (double)_originZ).Strongest.ToString().ToLowerInvariant();

    /// <summary>What the generated ground is made of at a place of the scene: a name of look/station/regions.gd GROUNDS.</summary>
    public string GroundAt(float x, float z)
    {
        var (wx, wz) = (x + (double)_originX, z + (double)_originZ);
        return _world.MaterialAt(wx, _world.Ground(wx, wz), wz).ToString().ToLowerInvariant();
    }

    /// <summary>Height of the water surface in the scene at a place of the scene, or minus infinity on dry land.</summary>
    public float WaterAt(float x, float z) =>
        _world.At(x + (double)_originX, z + (double)_originZ).Water is { } water ? (float)(water - _level) : float.NegativeInfinity;

    /// <summary>The middles of the three lands around the station, by region, in metres of the world (x, z).</summary>
    public GDictionary OpeningLands()
    {
        var lands = new GDictionary();
        foreach (var (region, x, z) in _world.OpeningLands()) lands[region.ToString().ToLowerInvariant()] = new Vector2((float)x, (float)z);
        return lands;
    }

    /// <summary>The world's metres (x, z) at the scene's origin.</summary>
    public Vector2I Origin() => new((int)_originX, (int)_originZ);

    /// <summary>
    /// Moves the origin when a place of the scene is too far from it. Returns what to add to every position of the scene that is not
    /// the stream's own; zero almost always.
    /// </summary>
    public Vector3 Recentre(Vector3 at)
    {
        long Step(double v) => Math.Abs(v) <= ShiftAt ? 0 : (long)Math.Round(v / Shift) * Shift;
        long dx = Step(at.X), dz = Step(at.Z);
        if (dx == 0 && dz == 0) return Vector3.Zero;
        Move(dx, dz);
        return new Vector3(-dx, 0, -dz);
    }

    /// <summary>Puts the origin back where the hand-made place is.</summary>
    public void ReturnHome()
    {
        if (_originX != 0 || _originZ != 0) Move(-_originX, -_originZ);
    }

    private void Move(long dx, long dz)
    {
        _originX += dx;
        _originZ += dz;
        foreach (var pieces in new[] { _shown, _ready, _solid, _close })
            foreach (var piece in pieces.Values)
                if (piece != null) Put(piece);
        foreach (var piece in _going) Put(piece);
        _viewer -= new Vector3(dx, 0, dz);
        _shifts++;
    }

    private void Put(LandPiece piece) => piece.Root.Position = new Vector3((float)(piece.X - _originX), (float)(piece.Y - _level), (float)(piece.Z - _originZ));

    /// <summary>
    /// True while the ground that a body at this place could touch in the next moment, or that lies just below it, is not there yet, and
    /// at the edge of the land that is drawn. However slow the machine is, nobody gets ahead of the world; they wait for it.
    /// </summary>
    public bool Holds(Vector3 at, Vector3 velocity)
    {
        var box = new Aabb(at - new Vector3(1, 1.6f, 1), new Vector3(2, 3.2f, 2)).Expand(at + velocity * 0.15f).Expand(at + Vector3.Down * GroundBelow);
        var ground = new Rect2(box.Position.X + _originX, box.Position.Z + _originZ, box.Size.X, box.Size.Z);
        if (_hole.Encloses(ground)) return false;
        if (_shownPlan is { } shown && Math.Max(Math.Abs(at.X + _originX - shown.X), Math.Abs(at.Z + _originZ - shown.Z)) > shown.Reach - EdgeMargin)
        {
            _held++;
            return true;
        }
        foreach (var id in Around(box.Position, box.End))
        {
            if (_solid.TryGetValue(id, out var piece) && (piece == null || (piece.Missing == 0 && (piece.Since == ulong.MaxValue || Engine.GetPhysicsFrames() >= piece.Since + 2)))) continue;
            _held++;
            return true;
        }
        return false;
    }

    /// <summary>The finest chunks that touch a box of the scene.</summary>
    private IEnumerable<ChunkRequest> Around(Vector3 low, Vector3 high)
    {
        const int size = ChunkId.Cells;
        static int At(double v) => (int)Math.Floor((v - 0.5) / size);
        for (var x = At(low.X + (double)_originX); x <= At(high.X + (double)_originX); x++)
            for (var z = At(low.Z + (double)_originZ); z <= At(high.Z + (double)_originZ); z++)
                for (var y = At(low.Y + _level); y <= At(high.Y + _level); y++)
                    yield return new ChunkRequest(new ChunkId(x, y, z, 0), 0);
    }

    // ---- every frame ----

    /// <summary>Tells the stream where the viewer is, which way they look and how they move.</summary>
    public void Follow(Vector3 at, Vector3 facing, Vector3 velocity) => (_viewer, _facing, _velocity) = (at, facing, velocity);

    public override void _Process(double delta)
    {
        if (_workers == null) return;
        var clock = Stopwatch.StartNew();
        Fade((float)delta);
        Collect();
        HandOver(clock);
        if (Complete() && _fade >= 1 && clock.Elapsed.TotalMilliseconds < Budget * 0.5) ShowNext();
        _sinceAsked += delta;
        if (_sinceAsked >= 0.1 && clock.Elapsed.TotalMilliseconds < Budget * 0.5)
        {
            var before = clock.Elapsed.TotalMilliseconds;
            _sinceAsked = 0;
            Ask();
            _worstPlan = Math.Max(_worstPlan, clock.Elapsed.TotalMilliseconds - before);
        }
        _frames++;
        _spent += clock.Elapsed.TotalMilliseconds;
        _worst = Math.Max(_worst, clock.Elapsed.TotalMilliseconds);
        if (clock.Elapsed.TotalMilliseconds > Budget * 2) _late++;
        if (_workers.Failure is { } failure && !_failed)
        {
            _failed = true;
            GD.PushError($"land: {failure}");
        }
    }

    /// <summary>Turns finished jobs into steps for the engine, each small enough for one frame.</summary>
    private void Collect()
    {
        while (_workers!.Done.TryDequeue(out var done))
        {
            var (job, made) = (done.Job, (MadeLand)done.Result);
            var pieces = job.Layer switch { LandLayer.Picture => _ready, LandLayer.Solid => _solid, _ => _close };
            if (pieces.ContainsKey(job.Request)) continue;
            if (job.Layer == LandLayer.Picture && (_nextPlan?.Chunks.Contains(job.Request) != true || _shown.ContainsKey(job.Request))) continue;
            if (made.Ground == null && made.Water == null && made.Faces.Count == 0 && made.Patches.Count == 0)
            {
                pieces.Add(job.Request, null);
                continue;
            }
            var piece = _spare.Count > 0 ? _spare.Pop() : New();
            piece.Place(job.Request.Id);
            Put(piece);
            pieces.Add(job.Request, piece);
            var steps = job.Layer == LandLayer.Picture ? _steps : _urgentSteps;
            void Step(int size, Action act)
            {
                piece.Missing++;
                steps.Enqueue((piece, size, act));
            }
            foreach (var faces in made.Faces) Step(faces.Length, () => piece.AddFaces(faces));
            if (made.Ground != null) Step(made.GroundVertices * 2, () => piece.SetGround(made.Ground, _dress.Ground, made.Shadow, made.Buried ? CaveReach : 0));
            if (made.Water != null) Step(made.WaterVertices, () => piece.SetWater(made.Water, _dress.Water));
            foreach (var patch in made.Patches) Step(patch.Rows.Length / 16, () => piece.AddPatch(patch, _dress.Kinds[patch.Kind]));
            // the picture is shown as a whole; the rest as soon as it is there
            if (job.Layer != LandLayer.Picture) Step(0, () => piece.Root.Visible = true);
        }
    }

    private LandPiece New()
    {
        var piece = new LandPiece();
        AddChild(piece.Root);
        return piece;
    }

    private void HandOver(Stopwatch clock)
    {
        var any = false;
        while (true)
        {
            var steps = _urgentSteps.Count > 0 ? _urgentSteps : _steps;
            if (steps.Count == 0) break;
            var (piece, size, act) = steps.Peek();
            var now = clock.Elapsed.TotalMilliseconds;
            // one step a frame is always taken, or a slow machine would never get on
            if (any && now + size * _sizeCost > Budget) return;
            steps.Dequeue();
            act();
            piece.Missing--;
            any = true;
            var took = clock.Elapsed.TotalMilliseconds - now;
            if (size > 200) _sizeCost += (Math.Min(took / size, _sizeCost * 4) - _sizeCost) * 0.05; // a hiccup of the machine says nothing
            _worstStep = Math.Max(_worstStep, took);
        }
        while (_leaving.Count > 0 && clock.Elapsed.TotalMilliseconds < Budget)
        {
            var piece = _leaving.Dequeue();
            piece.Clear();
            if (_spare.Count < 256) _spare.Push(piece);
            else piece.Root.Free();
        }
    }

    private bool Complete()
    {
        if (_nextPlan == null) return false;
        foreach (var request in _nextPlan.Chunks)
            if (!_shown.ContainsKey(request) && (!_ready.TryGetValue(request, out var piece) || piece?.Missing > 0)) return false;
        return true;
    }

    /// <summary>The next picture takes the place of the old one.</summary>
    private void ShowNext()
    {
        var before = _shown;
        _shown = [];
        var kept = before.Keys.Select(r => r.Id).ToHashSet();
        foreach (var request in _nextPlan!.Chunks)
        {
            if (!before.Remove(request, out var piece) && _ready.Remove(request, out piece) && piece != null)
            {
                // the same chunk with another border looks the same, so it changes without a fade
                if (!kept.Contains(request.Id) && _shownPlan != null) _coming.Add(piece);
                piece.Root.Visible = true;
            }
            _shown.Add(request, piece);
        }
        var stay = _shown.Keys.Select(r => r.Id).ToHashSet();
        foreach (var (request, piece) in before)
        {
            if (piece == null) continue;
            if (stay.Contains(request.Id)) _leaving.Enqueue(piece);
            else _going.Add(piece);
            if (stay.Contains(request.Id)) piece.Root.Visible = false;
        }
        foreach (var piece in _coming) See(piece, 0);
        _fade = 0;
        _shownPlan = _nextPlan;
        // one that took long because it was the first or the machine was busy should not send the next one far ahead
        _planSeconds = Math.Min(Stopwatch.GetElapsedTime(_planned).TotalSeconds, 10);
        if (_velocity.Length() * _planSeconds < Lost * 0.4) _finest = _velocity.Length() < 1 ? 0 : Math.Max(_finest - 1, 0);
        _nextPlan = null;
        _warm.Visible = false;
        _swaps++;
        _sinceAsked = 1;
        Drop(_ready, _ => true); // left over from a plan that was given up
    }

    /// <summary>First the new pieces come in over the old ones, then the old ones go: at every moment one of the two is whole.</summary>
    private void Fade(float delta)
    {
        if (_fade >= 1) return;
        var before = _fade;
        _fade = Math.Min(1, _fade + delta / (2 * FadeSeconds));
        if (before < 0.5f)
            foreach (var piece in _coming) See(piece, Math.Min(1, _fade * 2));
        if (_fade >= 0.5f)
            foreach (var piece in _going) See(piece, 2 - _fade * 2);
        if (_fade < 1) return;
        foreach (var piece in _going)
        {
            piece.Root.Visible = false;
            _leaving.Enqueue(piece);
        }
        _going.Clear();
        _coming.Clear();
    }

    private void See(LandPiece piece, float seen)
    {
        if (piece.Ground?.Mesh == null) return;
        var material = seen >= 1 ? _dress.Ground : _dress.GroundFading;
        if (piece.Ground.MaterialOverride != material) piece.Ground.MaterialOverride = material;
        piece.Ground.SetInstanceShaderParameter("seen", seen);
    }

    /// <summary>Decides what should be there and asks the workers for what is missing.</summary>
    private void Ask()
    {
        double x = _viewer.X + (double)_originX, y = _viewer.Y + _level, z = _viewer.Z + (double)_originZ;
        // where the viewer will be when the next picture is ready
        var ahead = _velocity * (float)Math.Clamp(_planSeconds, 0.5, 3);
        // the coarsest picture is only given up when the viewer would leave it: starting it over again and again would never end
        if (_nextPlan != null && Far(_nextPlan) > (_nextPlan.Finest == Coarsest ? Reach / 2 : Lost))
        {
            // too fast for this much detail: what is made already is kept, and the next picture is a coarser one; far too fast, the
            // coarsest at once, because every picture given up on the way costs land that the old one still has ahead
            _finest = _velocity.Length() * _planSeconds > Lost * 2 ? Coarsest : Math.Min(_finest + 1, Coarsest);
            _nextPlan = null;
        }
        if (_nextPlan != null && _nextPlan.Reach != Reach) _nextPlan = null; // another reach was asked for while running
        if (_nextPlan == null && (_shownPlan == null || _shownPlan.Reach != Reach || _shownPlan.Finest > _finest || Far(_shownPlan) > Stale))
        {
            double px = x + ahead.X, py = y + ahead.Y, pz = z + ahead.Z;
            _nextPlan = new Plan(px, py, pz, [.. ChunkLayout.Around(px, py, pz, Reach, _finest)], _finest, Reach);
            _planned = Stopwatch.GetTimestamp();
            var chunks = _nextPlan.Chunks;
            foreach (var (request, piece) in _ready.ToArray())
                if (!chunks.Contains(request)) Remove(_ready, request, piece);
        }

        var wanted = new Dictionary<LandJob, float>();
        if (_nextPlan != null)
            foreach (var request in _nextPlan.Chunks)
                if (!_shown.ContainsKey(request) && !_ready.ContainsKey(request)) wanted.Add(new LandJob(LandLayer.Picture, request), Urgency(request.Id, ahead));
        Near(LandLayer.Solid, _solid, SolidNear, SolidFar, -2000);
        Near(LandLayer.Close, _close, CloseNear, CloseFar, -1000);
        _workers!.Ask(wanted);

        double Far(Plan plan) => Math.Max(Math.Max(Math.Abs(plan.X - x - ahead.X), Math.Abs(plan.Z - z - ahead.Z)), Math.Abs(plan.Y - y - ahead.Y));

        void Near(LandLayer layer, Dictionary<ChunkRequest, LandPiece?> pieces, float near, float far, float first)
        {
            var reach = Vector3.One * near;
            foreach (var place in new[] { _viewer, _viewer + ahead })
                foreach (var request in Around(place - reach, place + reach))
                    if (!pieces.ContainsKey(request)) wanted[new LandJob(layer, request)] = first + Urgency(request.Id, ahead);
            Drop(pieces, id => Distance(id) > far);
        }
    }

    /// <summary>Takes the pieces out that should go. A piece still being handed over stays until it is whole.</summary>
    private void Drop(Dictionary<ChunkRequest, LandPiece?> pieces, Predicate<ChunkId> goes)
    {
        foreach (var (request, piece) in pieces.ToArray())
            if (goes(request.Id)) Remove(pieces, request, piece);
    }

    private void Remove(Dictionary<ChunkRequest, LandPiece?> pieces, ChunkRequest request, LandPiece? piece)
    {
        if (piece?.Missing > 0) return;
        pieces.Remove(request);
        if (piece == null) return;
        piece.Root.Visible = false;
        _leaving.Enqueue(piece);
    }

    private Vector3 Towards(ChunkId id)
    {
        float Gap(double low, double viewer) => (float)(viewer < low ? low - viewer : viewer > low + id.Size ? low + id.Size - viewer : 0);
        return new Vector3(Gap(id.X * (double)id.Size + 0.5, _viewer.X + (double)_originX), Gap(id.Y * (double)id.Size + 0.5, _viewer.Y + _level), Gap(id.Z * (double)id.Size + 0.5, _viewer.Z + (double)_originZ));
    }

    private float Distance(ChunkId id)
    {
        var gap = Towards(id).Abs();
        return Math.Max(gap.X, Math.Max(gap.Y, gap.Z));
    }

    /// <summary>Near first; at the same distance what the viewer looks at, then what lies ahead of the movement.</summary>
    private float Urgency(ChunkId id, Vector3 ahead)
    {
        var way = Towards(id);
        var distance = way.Length();
        if (distance < 1) return 0;
        way /= distance;
        return distance * (1.5f - 0.6f * way.Dot(_facing) - 0.3f * way.Dot(ahead.LimitLength(20) / 20));
    }

    // ---- what the tests and the overlay ask ----

    /// <summary>True when everything around the viewer is there and nothing is being made.</summary>
    public bool Settled() => _shownPlan?.Finest == 0 && _nextPlan == null && _fade >= 1 && _workers!.Pending == 0 && _steps.Count + _urgentSteps.Count + _leaving.Count == 0 && _workers.Done.IsEmpty && _sinceAsked < 0.1;

    /// <summary>How much of the first full picture is there, 0 to 1, for a loading screen. The coarse picture that comes first counts for a tenth.</summary>
    public float Arrived()
    {
        if (_shownPlan?.Finest == 0) return 1;
        if (_nextPlan == null || _nextPlan.Chunks.Count == 0) return _shownPlan == null ? 0 : 0.1f;
        var there = _nextPlan.Chunks.Count(r => _shown.ContainsKey(r) || (_ready.TryGetValue(r, out var piece) && !(piece?.Missing > 0)));
        var share = there / (float)_nextPlan.Chunks.Count;
        return _shownPlan == null ? share * 0.1f : 0.1f + share * 0.9f;
    }

    /// <summary>
    /// Chunks that the picture around a place of the scene lacks: 0 when every place within reach is covered exactly once by what is shown.
    /// </summary>
    public int MissingAround(Vector3 at, float reach)
    {
        if (_shownPlan == null) return -1;
        var missing = 0;
        var pieces = _shown.ToLookup(pair => pair.Key.Id, pair => pair.Value);
        foreach (var request in Around(at - Vector3.One * reach, at + Vector3.One * reach))
        {
            var owners = 0;
            for (var id = request.Id; ; id = new ChunkId(id.X >> 1, id.Y >> 1, id.Z >> 1, id.Level + 1))
            {
                foreach (var shown in pieces[id]) if (shown == null || shown.Root.Visible) owners++;
                if (id.Level == ChunkId.MaxLevel) break;
            }
            if (owners != 1) missing++;
        }
        return missing;
    }

    public GDictionary Stats()
    {
        var nodes = 1;
        foreach (Node child in GetChildren()) nodes += child.GetChildCount() + 1;
        return new GDictionary
        {
            ["frames"] = _frames, ["late"] = _late, ["mean_ms"] = _spent / Math.Max(_frames, 1), ["worst_ms"] = _worst, ["worst_step_ms"] = _worstStep, ["worst_plan_ms"] = _worstPlan,
            ["job_ms"] = _workers!.BusyMilliseconds / Math.Max(_workers.Finished, 1), ["jobs"] = _workers.Finished, ["cancelled"] = _workers.Cancelled, ["pending"] = _workers.Pending, ["threads"] = _workers.Count,
            ["pictures"] = _swaps, ["shifts"] = _shifts, ["held"] = _held, ["shown"] = _shown.Count(p => p.Value != null), ["solid"] = _solid.Count, ["nodes"] = nodes, ["cached"] = _world.CachedItems,
            ["finest"] = _finest,
            ["gc_pause_ms"] = GC.GetTotalPauseDuration().TotalMilliseconds,
            ["failed"] = _workers.Failure?.ToString() ?? "",
        };
    }

    /// <summary>Starts the times and counts of Stats again.</summary>
    public void ResetStats() => (_frames, _late, _spent, _worst, _worstStep, _worstPlan, _held) = (0, 0, 0, 0, 0, 0, 0);
}
