/// <summary>Counter for one named section of new checks (the original 24 keep their own counter in Program.cs).</summary>
sealed class Harness
{
    private readonly string _name;
    public int Total { get; private set; }
    public int Failures { get; private set; }
    public Harness(string name) { _name = name; }

    public void Check(bool ok, string label)
    {
        Total++;
        Console.WriteLine($"{(ok ? "PASS" : "FAIL")} {label}");
        if (!ok) Failures++;
    }

    public bool Report()
    {
        Console.WriteLine($"{_name} {Total - Failures}/{Total} checks passed");
        return Failures == 0;
    }
}
