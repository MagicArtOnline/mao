using System.Text.Json.Nodes;

/// <summary>Adapter between the scenario runner (JSON) and MAO.Core. Stub until the graph runtime exists.</summary>
sealed class ScenarioHost
{
    public void Reset(JsonNode? initial) => throw new NotImplementedException("graph runtime");
    public void BeginStep() => throw new NotImplementedException();
    public JsonNode StepState() => throw new NotImplementedException();
    public JsonNode Cast(JsonNode graph, string? target, bool contact, bool reaction) => throw new NotImplementedException();
    public JsonNode Advance(int beat, bool contact, bool reaction) => throw new NotImplementedException();
    public JsonNode TakeSnapshot(string name) => throw new NotImplementedException();
    public JsonNode NewModel() => throw new NotImplementedException();
    public JsonNode RestoreNamed(string name) => throw new NotImplementedException();
    public JsonNode Restore(JsonNode snapshot) => throw new NotImplementedException();
}
