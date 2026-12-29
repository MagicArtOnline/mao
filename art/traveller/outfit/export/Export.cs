using System.Numerics;
using System.Runtime.InteropServices;
using System.Text.Json;
using MAO.CharacterLab.Model;

// Writes the traveller's body out of the character lab: `dotnet run -- LAB_DATA_FOLDER OUT_FOLDER [key:value ...]`.
// The result is packed by base.py; after that the lab is not needed any more.
string data = args[0], folder = args[1];
Directory.CreateDirectory(folder);
var body = new BodyData(File.ReadAllBytes(Path.Combine(data, "body.bin")), File.ReadAllBytes(Path.Combine(data, "face.bin")));
CharacterRecord record = People.Person(0);
foreach (string pair in args.Skip(2)) record[pair.Split(':')[0]] = int.Parse(pair.Split(':')[1]);
ShapedBody shaped = Shaper.Build(body, record);

void Raw<T>(string name, T[] values) where T : unmanaged => File.WriteAllBytes(Path.Combine(folder, name + ".raw"), MemoryMarshal.AsBytes<T>(values).ToArray());
float[] Flat(IEnumerable<Vector3> v) => [.. v.SelectMany(p => new[] { p.X, p.Y, p.Z })];

var plan = new BodyPlan(body);
Raw("home", Flat(body.Reference));
Raw("rest", Flat(shaped.Points));
Raw("along", body.Reference.Select(plan.Arm).ToArray());
Raw("cloth", body.ClothQuads);
Raw("skin", body.SkinTriangles);
Raw("bone", Enumerable.Range(0, 4 * body.Reference.Length).Select(i => (int)body.BoneIndex[i]).ToArray());
Raw("weight", body.BoneWeight.Take(4 * body.Reference.Length).ToArray());
Raw("paint", body.Paint.Select(b => (int)b).ToArray());
var joints = Enumerable.Range(0, body.Bones.Length).Select(b => shaped.Points[body.JointFirst + b]);
File.WriteAllText(Path.Combine(folder, "about.json"), JsonSerializer.Serialize(new
{
    bones = body.Bones, parents = body.Parents, joints = joints.Select(p => new[] { p.X, p.Y, p.Z }), height = shaped.Height,
    clothFirst = body.ClothFirst, clothCount = body.ClothCount, faceFirst = body.FaceFirst, skinCount = body.SkinCount,
    names = body.Joints, nameAt = body.Joints.Select(n => shaped.Points[body.Joint(n)]).Select(p => new[] { p.X, p.Y, p.Z }),
    record = RecordFormat.ToCode(record),
}));
Console.WriteLine($"{shaped.Height:0.000} m");
