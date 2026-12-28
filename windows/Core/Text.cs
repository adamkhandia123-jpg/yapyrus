using System.Text;
using System.Text.RegularExpressions;

namespace Yapyrus;

/// Comparing what was said, without punctuation or capitals getting in the way.
public static class Phrase
{
    public static string[] Parts(string s) =>
        Regex.Split(s.ToLowerInvariant().Replace('’', '\''), @"[^\p{L}\p{N}']+").Where(p => p.Length > 0).ToArray();

    /// The same word, allowing one wrong, missing or extra letter if it's long enough to be sure.
    public static bool Alike(string a, string b)
    {
        if (a == b) return true;
        if (Math.Min(a.Length, b.Length) < 5 || Math.Abs(a.Length - b.Length) > 1) return false;
        int start = 0, shortest = Math.Min(a.Length, b.Length);
        while (start < shortest && a[start] == b[start]) start++;
        int end = 0;
        while (end < shortest - start && a[^(end + 1)] == b[^(end + 1)]) end++;
        return Math.Max(a.Length, b.Length) - start - end <= 1;
    }

    public static int WordCount(string text) => Regex.Matches(text, @"[\p{L}\p{N}]+(?:['’.\-][\p{L}\p{N}]+)*").Count;
}

public static class LiveText
{
    /// The newest word is often half-spoken and guessed wrongly, so it waits until two looks agree on it.
    public static string Steady(string text, string previous)
    {
        var words = text.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        var before = previous.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (words.Length == 0) return "";
        static string Bare(string w) => new(w.ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());
        var agreed = before.Length >= words.Length && Bare(before[words.Length - 1]) == Bare(words[^1]);
        return string.Join(' ', agreed ? words : words[..^1]);
    }

    /// Long dictations only show their end.
    public static string Tail(string text, int most = 80)
    {
        var words = text.Split(' ');
        return words.Length <= most ? text : string.Join(' ', words[^most..]);
    }
}

/// Removes hesitations, stumbles and simple corrections. It only ever takes words away, so it
/// can't invent anything or change what was meant.
public static class TidyUp
{
    static string Swap(string text, string pattern, string with) => Regex.Replace(text, pattern, with, RegexOptions.CultureInvariant);

    public static string Clean(string text)
    {
        var s = text;
        // "Um, so" and "I, uh, think". A comma that belonged to the filler goes with it.
        s = Swap(s, @"(?i),\s+(?:um+|uh+|uhm+|erm+|hmm+)(?:,|(?=[.!?]|$))", "");
        s = Swap(s, @"(?i)(?:(?<=^)|(?<=[\s,.!?]))(?:um+|uh+|uhm+|erm+|hmm+)(?:[,.…]+(?=\s|$)|(?=\s|$|[!?]))\s*", "");
        s = Swap(s, @",\s*(?=[,.!?])", "");
        s = Corrections(s);
        s = Stumbles(s);
        s = Swap(s, @"\s+([,.!?])", "$1");
        s = Swap(s, @"([.!?])(?:\s*[.,])+(?=\s|$)", "$1");
        s = Swap(s, @"\s{2,}", " ").Trim();
        s = Swap(s, @"^[,.]\s*", "");
        return Capitalised(s);
    }

    /// "Meet at 2, actually 3" becomes "Meet at 3", but only when both sides are the same kind of thing.
    static string Corrections(string text)
    {
        const string cue = @",?\s+(?:no,?\s+wait|actually|sorry|I mean|or rather|no)[,]?\s+(?:at\s+|on\s+|in\s+)?";
        const string number = @"(?:\d+(?:[:.]\d+)?\s?(?:am|pm)?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)";
        const string day = "(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day|today|tomorrow|tonight)";
        const string month = "(?:january|february|march|april|may|june|july|august|september|october|november|december)";
        foreach (var kind in new[] { number, day, month }) text = Swap(text, $@"(?i)\b{kind}{cue}({kind})\b", "$1");
        return text;
    }

    static readonly HashSet<string> MeantTwice = ["that", "had", "very", "really", "so", "no", "yes", "bye", "ha", "far",
        "much", "many", "never", "more", "again", "there", "knock", "yeah", "okay"];

    /// "I want to I want to go" becomes "I want to go".
    static string Stumbles(string text)
    {
        var words = text.Split(' ', StringSplitOptions.RemoveEmptyEntries).ToList();
        static string Bare(string w)
        {
            int a = 0, b = w.Length;
            while (a < b && char.IsPunctuation(w[a])) a++;
            while (b > a && char.IsPunctuation(w[b - 1])) b--;
            return w[a..b].ToLowerInvariant();
        }
        foreach (var size in new[] { 4, 3, 2, 1 })
        {
            var i = 0;
            while (i + size * 2 <= words.Count)
            {
                var first = words.GetRange(i, size);
                var second = words.GetRange(i + size, size);
                var same = first.Zip(second).All(p => Bare(p.First) != "" && Bare(p.First) == Bare(p.Second));
                // A full stop between them means it was said on purpose; so do numbers.
                var deliberate = first.Any(w => ".!?".Contains(w[^1])) || first.All(w => w.Any(char.IsDigit))
                    || (size == 1 && MeantTwice.Contains(Bare(first[0])))
                    || (size > 1 && first.Select(Bare).Distinct().Count() == 1);
                if (!same || deliberate) { i++; continue; }
                var capital = char.IsUpper(first[0][0]);
                words.RemoveRange(i, size);
                if (capital) words[i] = char.ToUpperInvariant(words[i][0]) + words[i][1..];
            }
        }
        return string.Join(' ', words);
    }

    static string Capitalised(string text)
    {
        var o = new StringBuilder();
        var start = true;
        var previous = ' ';
        foreach (var c in text)
        {
            if (start && char.IsLetter(c)) { o.Append(char.ToUpperInvariant(c)); start = false; }
            else
            {
                if (char.IsDigit(c)) start = false;
                if (c == ' ' && ".!?".Contains(previous)) start = true;
                o.Append(c);
            }
            previous = c;
        }
        return o.ToString();
    }
}
