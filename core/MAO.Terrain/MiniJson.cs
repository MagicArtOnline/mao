using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace MAO.Terrain
{
    /// <summary>
    /// Minimal strict JSON reader (no NuGet, no System.Text.Json on netstandard2.1).
    /// Values: Dictionary&lt;string, object?&gt;, List&lt;object?&gt;, string, long, double, bool, null.
    /// </summary>
    internal static class MiniJson
    {
        private const int MaxDepth = 32;

        public static bool TryParse(string text, out object? value)
        {
            value = null;
            try
            {
                var p = new Parser(text);
                p.SkipWs();
                var v = p.ReadValue(0);
                p.SkipWs();
                if (!p.AtEnd) return false;
                value = v;
                return true;
            }
            catch (FormatException) { return false; }
            catch (OverflowException) { return false; }
            catch (ArgumentException) { return false; }
        }

        private sealed class Parser
        {
            private readonly string _s;
            private int _i;
            public Parser(string s) { _s = s; }
            public bool AtEnd => _i >= _s.Length;

            public void SkipWs()
            {
                while (_i < _s.Length && (_s[_i] == ' ' || _s[_i] == '\t' || _s[_i] == '\n' || _s[_i] == '\r')) _i++;
            }

            private char Peek() => _i < _s.Length ? _s[_i] : throw new FormatException();

            public object? ReadValue(int depth)
            {
                if (depth > MaxDepth) throw new FormatException();
                var c = Peek();
                if (c == '{') return ReadObject(depth);
                if (c == '[') return ReadArray(depth);
                if (c == '"') return ReadString();
                if (Match("true")) return true;
                if (Match("false")) return false;
                if (Match("null")) return null;
                return ReadNumber();
            }

            private bool Match(string word)
            {
                if (string.CompareOrdinal(_s, _i, word, 0, word.Length) != 0) return false;
                _i += word.Length;
                return true;
            }

            private Dictionary<string, object?> ReadObject(int depth)
            {
                var d = new Dictionary<string, object?>();
                _i++; SkipWs();
                if (Peek() == '}') { _i++; return d; }
                while (true)
                {
                    SkipWs();
                    if (Peek() != '"') throw new FormatException();
                    var k = ReadString();
                    SkipWs();
                    if (Peek() != ':') throw new FormatException();
                    _i++; SkipWs();
                    if (d.ContainsKey(k)) throw new FormatException();
                    d[k] = ReadValue(depth + 1);
                    SkipWs();
                    var c = Peek(); _i++;
                    if (c == '}') return d;
                    if (c != ',') throw new FormatException();
                }
            }

            private List<object?> ReadArray(int depth)
            {
                var l = new List<object?>();
                _i++; SkipWs();
                if (Peek() == ']') { _i++; return l; }
                while (true)
                {
                    SkipWs();
                    l.Add(ReadValue(depth + 1));
                    SkipWs();
                    var c = Peek(); _i++;
                    if (c == ']') return l;
                    if (c != ',') throw new FormatException();
                }
            }

            private string ReadString()
            {
                _i++;
                var sb = new StringBuilder();
                while (true)
                {
                    var c = Peek(); _i++;
                    if (c == '"') return sb.ToString();
                    if (c < ' ') throw new FormatException();
                    if (c != '\\') { sb.Append(c); continue; }
                    var e = Peek(); _i++;
                    switch (e)
                    {
                        case '"': sb.Append('"'); break;
                        case '\\': sb.Append('\\'); break;
                        case '/': sb.Append('/'); break;
                        case 'b': sb.Append('\b'); break;
                        case 'f': sb.Append('\f'); break;
                        case 'n': sb.Append('\n'); break;
                        case 'r': sb.Append('\r'); break;
                        case 't': sb.Append('\t'); break;
                        case 'u':
                            if (_i + 4 > _s.Length || !int.TryParse(_s.AsSpan(_i, 4), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out var cp)) throw new FormatException();
                            sb.Append((char)cp); _i += 4; break;
                        default: throw new FormatException();
                    }
                }
            }

            private object ReadNumber()
            {
                var start = _i;
                if (Peek() == '-') _i++;
                var digits = 0;
                var firstDigit = _i;
                while (_i < _s.Length && (_s[_i] >= (char)48 && _s[_i] <= (char)57)) { _i++; digits++; }
                if (digits == 0) throw new FormatException();
                if (digits > 1 && _s[firstDigit] == '0') throw new FormatException(); // JSON: no leading zeros
                var isInt = true;
                if (_i < _s.Length && _s[_i] == '.')
                {
                    isInt = false; _i++;
                    var f = 0;
                    while (_i < _s.Length && (_s[_i] >= (char)48 && _s[_i] <= (char)57)) { _i++; f++; }
                    if (f == 0) throw new FormatException();
                }
                if (_i < _s.Length && (_s[_i] == 'e' || _s[_i] == 'E'))
                {
                    isInt = false; _i++;
                    if (_i < _s.Length && (_s[_i] == '+' || _s[_i] == '-')) _i++;
                    var f = 0;
                    while (_i < _s.Length && (_s[_i] >= (char)48 && _s[_i] <= (char)57)) { _i++; f++; }
                    if (f == 0) throw new FormatException();
                }
                var tok = _s.Substring(start, _i - start);
                if (isInt && long.TryParse(tok, NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out var l)) return l;
                var dbl = double.Parse(tok, NumberStyles.Float, CultureInfo.InvariantCulture);
                if (double.IsInfinity(dbl) || double.IsNaN(dbl)) throw new FormatException(); // 1e999 is not a number this reader can hold
                return dbl;
            }
        }
    }
}
