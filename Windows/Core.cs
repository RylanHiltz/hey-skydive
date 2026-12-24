using System;
using System.Collections.Generic;
using System.IO;
using System.Text.RegularExpressions;

namespace HeySkydive
{
    internal enum Intent { None, Wake, Draft, Mute, Unmute, Resume, End, Ask, Confirm, Show, Quiet, Check }

    internal static class Phrases
    {
        internal const string Instruction = "Complete the requested task, then end this Skydive session. Do not wait for a follow-up.";
        internal static readonly string[] Wakes = { "hey skydive", "hey sky dive" };
        internal static readonly Dictionary<string, Intent> Actions = new Dictionary<string, Intent> {
            {"skydive mute", Intent.Mute}, {"skydive unmute", Intent.Unmute},
            {"skydive resume", Intent.Resume}, {"skydive end call", Intent.End},
            {"end a call", Intent.Ask}, {"end the call", Intent.Ask}, {"skydive confirm", Intent.Confirm},
            {"skydive show controls", Intent.Show}, {"skydive stop listening", Intent.Quiet}
        };
        static readonly Regex wake = new Regex(@"^h[ea]y[\s,.:!?–—-]+sky[\s,.:!?–—-]*dive(?![\p{L}\p{N}_])",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        internal static Intent Shortcut(string text)
        {
            var s = Regex.Replace(text.ToLowerInvariant().Trim().TrimEnd('.', '!'), @"[\s,–—-]+", " ");
            if (s.StartsWith("sky dive ", StringComparison.Ordinal)) s = "skydive " + s.Substring(9);
            if (s == "skydive un mute") s = "skydive unmute";
            Intent result;
            return Actions.TryGetValue(s, out result) ? result : Intent.None;
        }
        // Only final recognition results enter this method. Never execute a command in a wake tail.
        internal static Intent Parse(string text, float confidence, bool competingMute, bool shortcuts, out string tail)
        {
            tail = "";
            if (String.IsNullOrWhiteSpace(text) || !(confidence >= 0.65f)) return Intent.None;
            text = text.Trim();
            var match = wake.Match(text);
            if (match.Success) {
                tail = text.Substring(match.Length).TrimStart(' ', '\t', '\r', '\n', ',', '.', ':', '!', '?', '-', '–', '—').Trim();
                return tail.Length == 0 ? Intent.Wake : Intent.Draft;
            }
            if (!shortcuts || confidence < 0.78f) return Intent.None;
            var action = Shortcut(text);
            if (action == Intent.Unmute && competingMute) return Intent.None;
            if ((action == Intent.End || action == Intent.Confirm || action == Intent.Unmute || action == Intent.Resume)
                && confidence < 0.89f) return Intent.None;
            return action;
        }
        internal static string Compose(string tail, bool end)
        {
            return String.IsNullOrWhiteSpace(tail) ? "" : tail.Trim() + (end ? "\r\n\r\n" + Instruction : "");
        }
    }

    internal sealed class Preferences
    {
        internal bool EndAfter = true, Shortcuts = true, AllowControl;
        internal int OpenKeys;
        // Only Ctrl+Space or a Ctrl/Alt modified chord chosen explicitly by the user.
        internal static bool ValidKeys(int value)
        {
            int key = value & 65535, mods = value >> 16;
            if (mods < 2 || mods > 7) return false;
            if (key == 32) return true;
            return (mods == 3 || mods == 5 || mods == 6 || mods == 7) &&
                ((key >= 65 && key <= 90) || (key >= 112 && key <= 123));
        }
        internal static Preferences Load(string file)
        {
            if (!File.Exists(file)) return new Preferences();
            var fields = File.ReadAllLines(file);
            int code;
            if (fields.Length != 5 || fields[0] != "v1" || !Int32.TryParse(fields[4], out code) ||
                (code != 0 && !ValidKeys(code))) throw new InvalidDataException();
            for (int i=1; i<=3; ++i)
                if (fields[i] != "1" && fields[i] != "0") throw new InvalidDataException();
            return new Preferences {EndAfter=fields[1]=="1", Shortcuts=fields[2]=="1",
                AllowControl=fields[3]=="1", OpenKeys=code};
        }
        internal void Save(string file)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            string tmp = file + ".tmp";
            File.WriteAllLines(tmp, new[] {"v1", EndAfter?"1":"0", Shortcuts?"1":"0", AllowControl?"1":"0", OpenKeys.ToString()});
            if (File.Exists(file)) File.Replace(tmp, file, null);
            else File.Move(tmp, file);
        }
    }

    // Each flag represents one enabled, visible action in the same dedicated window.
    internal sealed class Session
    {
        internal bool Start, StopVoice, StopTask, Mute, Unmute, Ambiguous;
        internal bool Active { get { return !Ambiguous && StopTask; } }
        internal string State {
            get {
                if (Ambiguous) return "Ambiguous controls";
                if (Active) return "Task active" + (StopVoice ? " · Voice on" : Start ? " · Voice off" : "") +
                    (Mute ? " · Mic on" : Unmute ? " · Mic muted" : "");
                return Start ? "Start Voice available" : "Session state unknown";
            }
        }
        internal string Button(Intent action)
        {
            if (Ambiguous || (Start && StopVoice) || (Mute && Unmute)) return null;
            switch (action) {
                case Intent.Wake: return Start && !StopTask && !Mute && !Unmute ? "Start Voice" : null;
                case Intent.Mute: return Active && StopVoice ? "Stop Voice" : null;
                case Intent.Unmute: return Active && Unmute ? "Unmute microphone" : null;
                case Intent.Resume: return Active && Start ? "Start Voice" : null;
                case Intent.End: case Intent.Confirm: return Active ? "Stop Skydive" : null;
                default: return null;
            }
        }
        internal bool Verified(Intent action)
        {
            if (Ambiguous) return false;
            switch (action) {
                case Intent.Mute: return Active && Start && !StopVoice;
                case Intent.Unmute: return Active && Mute && !Unmute;
                case Intent.Resume: case Intent.Wake: return StopVoice && !Start;
                case Intent.End: case Intent.Confirm: return !Active && Start && !StopVoice;
                default: return false;
            }
        }
    }

    internal sealed class Confirmation
    {
        string target;
        long until;
        internal bool Pending(long now) { return target != null && now < until; }
        internal void Clear() { target = null; }
        internal void Arm(string id, long now) { target = id; until = now + 10000; }
        internal bool Take(string id, long now)
        {
            bool ok = Pending(now) && target == id;
            Clear();
            return ok;
        }
    }
}
