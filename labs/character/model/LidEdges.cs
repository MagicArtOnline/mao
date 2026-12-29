using System.Numerics;

namespace MAO.CharacterLab.Model;

/// <summary>Where the edges of one person's lids are while the face moves. The same sums as in shaders/face.gdshaderinc, for the few points the eyes need.</summary>
public sealed class LidEdges
{
    public const int Steps = 9;

    private readonly FaceData _face;
    private readonly Vector4[] _eyes;
    private readonly Vector3[] _rest;
    private readonly float[] _blink;
    private readonly int[][] _rows;
    private readonly Vector3[][] _moves;
    private readonly bool[] _isBlink;

    public LidEdges(BodyData body, ShapedBody shaped)
    {
        (_face, _eyes) = (body.Face, shaped.Eyes);
        _rest = [.. _face.LidColumns.Select(c => shaped.Points[body.FaceFirst + c.Edge])];
        float[] shares = FaceShaper.BlinkShares(_face, shaped.Points, body.FaceFirst);
        _blink = [.. _face.LidColumns.Select(c => _face.AlongLids(c.Edge, shares))];
        // left upper, left lower, right upper, right lower
        _rows = [.. from left in new[] { true, false } from upper in new[] { true, false }
                    select Enumerable.Range(0, _rest.Length).Where(i => _face.LidColumns[i].Left == left && _face.LidColumns[i].Upper == upper).OrderBy(i => Math.Abs(_face.Home[_face.LidColumns[i].Edge].X)).ToArray()];
        _moves = [.. _face.Expressions.Select(e => _face.LidColumns.Select(c => _face.Expression(e)[c.Edge]).ToArray())];
        _isBlink = [.. _face.Expressions.Select(e => e.StartsWith("eyeBlink"))];
    }

    /// <summary>Height of the four edges at places across the eye from -1 to 1, in eye radii.</summary>
    public Vector4[] At(float[] weights, Vector3 leftFront, Vector3 rightFront)
    {
        var now = (Vector3[])_rest.Clone();
        for (int e = 0; e < weights.Length; e++)
        {
            if (weights[e] <= 0) continue;
            for (int i = 0; i < now.Length; i++) now[i] += _moves[e][i] * (weights[e] * (_isBlink[e] ? _blink[i] : 1));
        }
        for (int i = 0; i < now.Length; i++) now[i] = Over(_eyes[_face.LidColumns[i].Left ? 0 : 1], _face.LidColumns[i].Left ? leftFront : rightFront, _rest[i], now[i]);
        var result = new Vector4[Steps];
        for (int row = 0; row < 4; row++)
        {
            Vector3[] edge = [.. _rows[row].Select(i => now[i])];
            Vector4 eye = _eyes[row / 2];
            for (int s = 0; s < Steps; s++) result[s][row] = Lids.Height(edge, eye.AsVector3(), eye.W, 2f * s / (Steps - 1) - 1);
        }
        return result;
    }

    private static Vector3 Over(Vector4 ball, Vector3 front, Vector3 rest, Vector3 moved)
    {
        Vector3 centre = ball.AsVector3(), way = moved - centre;
        float before = Vector3.Distance(rest, centre) - ball.W, now = way.Length(), ahead = Vector3.Dot(way / now, front);
        float raised = ahead > 0 ? 0.055f * MathF.Pow(Math.Max(0, 1 - (1 - ahead * ahead) / 0.27f), 1.2f) : 0;
        return centre + way / now * Math.Max(now, ball.W * (1 + raised) + Math.Min(before, 0.0010f));
    }
}
