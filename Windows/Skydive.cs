using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Automation;

namespace HeySkydive
{
    // Called on a worker thread, never on the WinForms message loop.
    internal static class Skydive
    {
        internal sealed class Result
        {
            internal readonly string Message, AskTarget;
            internal Result(string message, string askTarget = null) { Message = message; AskTarget = askTarget; }
        }
        sealed class Window
        {
            internal IntPtr Handle;
            internal int Pid;
            internal long Started;
            internal string Id { get { return Pid + "/" + Started + "/" + Handle; } }
        }

        delegate bool Enumerator(IntPtr hwnd, IntPtr param);
        [DllImport("user32")] static extern bool EnumWindows(Enumerator callback, IntPtr param);
        [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32")] static extern bool IsIconic(IntPtr h);
        [DllImport("user32")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder text, int max);
        [DllImport("user32")] static extern uint GetWindowThreadProcessId(IntPtr h, out int id);
        [DllImport("user32")] static extern short GetAsyncKeyState(int key);
        [DllImport("user32")] static extern uint SendInput(uint count, Input[] inputs, int size);
        // Size the union for MOUSEINPUT as well as KEYBDINPUT on x86 and x64.
        [StructLayout(LayoutKind.Sequential)] struct Input { public uint type; public Payload payload; }
        [StructLayout(LayoutKind.Explicit)] struct Payload {
            [FieldOffset(0)] public ushort key;
            [FieldOffset(4)] public uint flags;
            [FieldOffset(0)] public MouseSize size;
        }
        [StructLayout(LayoutKind.Sequential)] struct MouseSize { public int x,y,data,flags,time; public IntPtr extra; }
        static Input Key(int key, bool up) {
            return new Input { type=1, payload=new Payload { key=(ushort)key, flags=up ? 2u : 0u } };
        }
        static bool SendOpen(int code)
        {
            if (!Preferences.ValidKeys(code)) return false;
            foreach (var key in new[] {16,17,18,91,92,code & 65535})
                if (GetAsyncKeyState(key) < 0) return false;
            var keys = new List<int>();
            if ((code & 0x20000)!=0) keys.Add(17);
            if ((code & 0x40000)!=0) keys.Add(18);
            if ((code & 0x10000)!=0) keys.Add(16);
            keys.Add(code & 65535);
            var input = new List<Input>();
            foreach (var k in keys) input.Add(Key(k,false));
            keys.Reverse();
            foreach (var k in keys) input.Add(Key(k,true));
            return SendInput((uint)input.Count,input.ToArray(),Marshal.SizeOf(typeof(Input))) == input.Count;
        }
        static bool Running()
        {
            bool found = false;
            foreach (string name in new[]{"ChatGPT","Skydive"})
                foreach (var p in Process.GetProcessesByName(name)) using (p) { found = true; }
            return found;
        }
        static Window Find(bool sidebar=false)
        {
            var matches = new List<Window>();
            bool complete = EnumWindows(delegate(IntPtr h,IntPtr param) {
                if (!IsWindowVisible(h)) return true;
                var title = new StringBuilder(256);
                GetWindowText(h,title,title.Capacity);
                if (!title.ToString().Trim().Equals(sidebar?"ChatGPT":"Skydive",StringComparison.OrdinalIgnoreCase)) return true;
                int pid;
                GetWindowThreadProcessId(h,out pid);
                try {
                    using (var p = Process.GetProcessById(pid)) {
                        if ((!sidebar && String.Equals(p.ProcessName,"Skydive",StringComparison.OrdinalIgnoreCase)) ||
                            String.Equals(p.ProcessName,"ChatGPT",StringComparison.OrdinalIgnoreCase))
                            matches.Add(new Window { Handle=h, Pid=pid, Started=p.StartTime.ToUniversalTime().Ticks });
                    }
                } catch (Exception) { return false; }
                return true;
            },IntPtr.Zero);
            if (!complete || matches.Count > 1) throw new InvalidOperationException();
            return matches.Count == 1 ? matches[0] : null;
        }

        // Fallback when the user hasn't supplied a shortcut. Only the exact
        // sidebar action in a dedicated ChatGPT window may open Skydive.
        static bool OpenSidebar(Func<bool> allowed)
        {
            var host=Find(true);
            if (host==null || IsIconic(host.Handle)) return false;
            var root=AutomationElement.FromHandle(host.Handle);
            if (root.Current.ProcessId!=host.Pid) return false;
            var options=root.FindAll(TreeScope.Descendants,new OrCondition(
                new PropertyCondition(AutomationElement.NameProperty,"Skydive"),
                new PropertyCondition(AutomationElement.NameProperty,"Stop Skydive")));
            AutomationElement button=null;
            foreach (AutomationElement element in options) {
                var c=element.Current;
                if (!c.IsEnabled || c.ProcessId!=host.Pid) continue;
                if (c.Name=="Stop Skydive") return false;
                if (c.IsOffscreen || c.ControlType!=ControlType.Button) continue;
                if (button!=null) return false;
                button=element;
            }
            object invoke;
            if (button==null || !button.TryGetCurrentPattern(InvokePattern.Pattern,out invoke) ||
                button.Current.Name!="Skydive" || Find()!=null || !allowed()) return false;
            ((InvokePattern)invoke).Invoke();
            return true;
        }

        sealed class Snapshot
        {
            internal Session State = new Session();
            internal Dictionary<string,AutomationElement> Buttons =
                new Dictionary<string,AutomationElement>(StringComparer.OrdinalIgnoreCase);
            internal AutomationElement Editor;
            internal Snapshot(Window window, bool editor)
            {
                if (IsIconic(window.Handle)) throw new InvalidOperationException();
                var root = AutomationElement.FromHandle(window.Handle);
                if (root.Current.ProcessId != window.Pid) throw new InvalidOperationException();
                var controls = root.FindAll(TreeScope.Descendants, new OrCondition(
                    new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button),
                    new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.MenuItem),
                    new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Edit)));
                foreach (AutomationElement element in controls) {
                    var c = element.Current;
                    if (c.ProcessId != window.Pid || c.IsOffscreen || !c.IsEnabled) continue;
                    if (c.ControlType == ControlType.Edit) {
                        if (editor && c.HasKeyboardFocus && !c.IsPassword) {
                            if (Editor != null) State.Ambiguous = true;
                            Editor = element;
                        }
                        continue;
                    }
                    string name = c.Name.Trim();
                    if (String.Equals(name,"Stop",StringComparison.OrdinalIgnoreCase)) name="Stop Skydive";
                    if (!IsTarget(name)) continue;
                    if (Buttons.ContainsKey(name)) State.Ambiguous = true;
                    Buttons[name] = element;
                }
                State.Start=Buttons.ContainsKey("Start Voice");
                State.StopVoice=Buttons.ContainsKey("Stop Voice");
                State.StopTask=Buttons.ContainsKey("Stop Skydive");
                State.Mute=Buttons.ContainsKey("Mute microphone");
                State.Unmute=Buttons.ContainsKey("Unmute microphone");
                State.Ambiguous |= (State.Start && State.StopVoice) || (State.Mute && State.Unmute);
                // A bare Stop label by itself could refer to another operation.
                if (State.StopTask && Buttons["Stop Skydive"].Current.Name.Trim().Equals("Stop",StringComparison.OrdinalIgnoreCase)
                    && !(State.Start || State.StopVoice || State.Mute || State.Unmute)) State.Ambiguous = true;
            }
            static bool IsTarget(string text)
            {
                switch (text.ToLowerInvariant()) {
                    case "start voice": case "stop voice": case "stop skydive":
                    case "mute microphone": case "unmute microphone": return true;
                    default: return false;
                }
            }
        }

        internal static Result Run(Intent action, int openKeys, string draft, Confirmation confirmation, Func<long> now, Func<bool> allowed)
        {
            if (!allowed()) return new Result("Skydive control is off.");
            var window = Find();
            if (window == null && (action==Intent.Wake || action==Intent.Draft)) {
                if (!Running()) return new Result("Open ChatGPT and set up Skydive first.");
                if (openKeys==0) {
                    if (!OpenSidebar(allowed)) return new Result("Open Skydive in ChatGPT or configure its shortcut.");
                } else if (!allowed() || !SendOpen(openKeys)) return new Result("Open shortcut unavailable. Check it in ChatGPT.");
                for (int i=0;i<20 && allowed() && window==null;i++) { Thread.Sleep(100); window=Find(); }
                // Let the control tree settle after the window first appears.
                if (window!=null) Thread.Sleep(200);
            }
            if (window == null) return new Result("No dedicated Skydive window found. Open Skydive in ChatGPT.");
            if (IsIconic(window.Handle)) return new Result("Restore Skydive to expose its controls.");
            var snapshot = new Snapshot(window,action==Intent.Draft);
            var state = snapshot.State;
            if (action==Intent.Check) return new Result(state.State);
            if (action==Intent.Ask) {
                if (state.Active && state.StopVoice) return new Result("End this task? Say “Skydive confirm” within 10 seconds.", window.Id);
                return new Result("No live voice task verified.");
            }
            if (action==Intent.Draft) {
                object value;
                var edit = snapshot.Editor;
                if (state.Ambiguous || state.Active || edit==null || GetForegroundWindow()!=window.Handle ||
                    !edit.TryGetCurrentPattern(ValuePattern.Pattern,out value))
                    return new Result("Copy it to Skydive and review before sending.");
                var pattern = (ValuePattern)value;
                if (pattern.Current.IsReadOnly || !String.IsNullOrEmpty(pattern.Current.Value) || !allowed() ||
                    !edit.Current.HasKeyboardFocus || GetForegroundWindow()!=window.Handle)
                    return new Result("Editor unavailable or occupied. Use Copy draft.");
                pattern.SetValue(draft);
                return new Result(pattern.Current.Value==draft ? "Draft placed. Review in Skydive and press Enter yourself." :
                    "Could not verify placement. Check Skydive before pasting.");
            }
            string label = state.Button(action);
            if (label == null) return new Result(state.State + ". No safe action available.");
            var again = Find();
            if (again == null || again.Id != window.Id) return new Result("Skydive window changed. No action taken.");
            var fresh = new Snapshot(again,false);
            if (fresh.State.Button(action)!=label || !Automation.Compare(snapshot.Buttons[label],fresh.Buttons[label]))
                return new Result("Control changed. No action taken.");
            object invoke;
            if (!fresh.Buttons[label].TryGetCurrentPattern(InvokePattern.Pattern,out invoke))
                return new Result(label+" is not accessible.");
            if (action==Intent.Confirm && (!fresh.State.StopVoice || !confirmation.Take(window.Id,now())))
                return new Result("Confirmation expired or task changed.");
            if (!allowed()) return new Result("Control canceled.");
            ((InvokePattern)invoke).Invoke();
            for (int i=0;i<8 && allowed();i++) {
                Thread.Sleep(150);
                var next=Find();
                if (next==null || next.Id!=window.Id) break;
                var after=new Snapshot(next,false).State;
                if (after.Verified(action)) return new Result(after.State);
            }
            return new Result(label+" requested once. Check the result in Skydive.");
        }
    }
}
