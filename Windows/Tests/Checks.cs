using System;
using System.IO;
using HeySkydive;

internal static class Checks
{
    static int count;
    static void Check(bool ok, string message)
    {
        if (!ok) throw new Exception("FAILED: "+message);
        count++;
    }
    static Intent Parse(string text, float confidence=1, bool competing=false, bool enabled=true)
    {
        string tail;
        return Phrases.Parse(text,confidence,competing,enabled,out tail);
    }
    sealed class FakeLinks : IShortcutStore
    {
        internal ShortcutState State=ShortcutState.Missing;
        internal int Writes;
        internal bool Fail, Ignore;
        public ShortcutState Inspect(string path,string exe) {
            if (Fail) throw new IOException();
            return State;
        }
        public void Create(string path,string exe) {
            Check(Path.GetFileName(path)=="Hey Skydive.lnk" && exe==@"C:\Apps\HeySkydive.exe","shortcut scope");
            Writes++;
            if (!Ignore) State=ShortcutState.Ours;
        }
        public void Remove(string path) { Writes++; State=ShortcutState.Missing; }
    }

    static void CheckStartup()
    {
        const string exe=@"C:\Apps\HeySkydive.exe";
        string dir=Path.Combine(Path.GetTempPath(),"hey-startup-"+Guid.NewGuid().ToString("N"));
        string folder=Path.Combine(dir,"mock");
        var links=new FakeLinks();
        var startup=new Startup(dir,folder,exe,links);
        try {
            Check(!Startup.TrayLaunch(new string[0]) && Startup.TrayLaunch(new[]{"--startup"}),"sign-in flag");
            Check(!startup.Offer(true) && startup.Offer(false),"manual launch only");
            Check(startup.RememberOffer(),"remember the prompt");
            startup=new Startup(dir,folder,exe,links);
            Check(!startup.Offer(false) && links.Writes==0,"decline or dismiss never adds or nags");
            Check(startup.Change(ShortcutState.Missing) && links.Writes==1,"explicit opt in");
            Check(!startup.Change(ShortcutState.Missing) && links.Writes==1,"no duplicates");
            Check(startup.Change(ShortcutState.Ours) && links.Writes==2,"explicit opt out");
            Check(!startup.Offer(false) && links.Writes==2,"no auto-repair after removal");
            links.State=ShortcutState.Conflict;
            Check(!startup.Change(ShortcutState.Ours) && !startup.Change(ShortcutState.Missing) &&
                !startup.Change(ShortcutState.Conflict) && links.Writes==2,"do not change a replaced shortcut");
            links.Fail=true;
            Check(startup.State()==ShortcutState.Unavailable && !startup.Change(ShortcutState.Missing),"unreadable folder");
            links.Fail=false; links.State=ShortcutState.Missing; links.Ignore=true;
            Check(!startup.Change(ShortcutState.Missing),"verify shortcut was actually created");
            Check(new Startup(dir,"",exe,links).State()==ShortcutState.Unavailable,"no relative path fallback");
            Check(Startup.Matches(exe.ToLowerInvariant(),"--startup",Startup.Description,exe),"path ownership");
            Check(!Startup.Matches(exe,"",Startup.Description,exe) &&
                !Startup.Matches(exe,"--startup","unrelated",exe) &&
                !Startup.Matches(exe,"--startup",Startup.Description,exe+"2"),"foreign shortcut");
            if (Environment.OSVersion.Platform==PlatformID.Win32NT) {
                // Exercise native Shell links only in a fresh temporary folder.
                Directory.CreateDirectory(folder);
                string own=System.Reflection.Assembly.GetExecutingAssembly().Location;
                var roundtrip=new Startup(dir,folder,own,new ShellLinks());
                Check(roundtrip.Change(ShortcutState.Missing),"native shortcut creation");
                Check(roundtrip.Change(ShortcutState.Ours),"native shortcut removal");
            }
        } finally {
            if (Directory.Exists(dir)) Directory.Delete(dir,true);
        }
    }
    static void Main()
    {
        CheckStartup();
        foreach (var phrase in Phrases.Actions) {
            Check(Parse(phrase.Key)==phrase.Value,phrase.Key);
            Check(Parse(phrase.Key,1,false,false)==Intent.None,"shortcuts off");
            Check(Parse("Do not "+phrase.Key)==Intent.None,"negated");
            Check(Parse(phrase.Key+" tomorrow")==Intent.None,"suffix");
            Check(Parse("Hey Skydive, "+phrase.Key)==Intent.Draft,"request is a draft");
        }
        foreach (var phrase in new[]{"Hey Skydive", "Hay, Sky Dive!", "Hey Sky-Dive.", "HEY SKYDIVE"})
            Check(Parse(phrase,1,false,false)==Intent.Wake,phrase);
        foreach (var s in new[]{"Play Skydive","Hey Sky Drive","Hey skydiver","Hey skydive2",
            "they skydive","Skydive","Skydive mute the video","Skydive on mute","Hey skydiving", "say hey skydive"})
            Check(Parse(s)==Intent.None,s);
        Check(Parse("Skydive un mute")==Intent.Unmute,"split unmute");
        Check(Parse("Skydive unmute",1,true)==Intent.None,"conflicting mute");
        Check(Parse("Sky Dive resume")==Intent.Resume,"resume");
        Check(Parse("End a call")==Intent.Ask && Parse("END THE CALL!")==Intent.Ask,"confirm required");
        Check(Parse("Skydive unmute",.87f)==Intent.None && Parse("Skydive end call",.78f)==Intent.None,"low confidence");
        Check(Parse("Hey Skydive",float.NaN)==Intent.None,"invalid confidence");
        string tail;
        Check(Phrases.Parse("Hey Skydive, write a prompt for Atlas.",1,false,true,out tail)==Intent.Draft &&
            tail=="write a prompt for Atlas.","inline beginning");
        Check(Phrases.Compose(tail,true)==tail+"\r\n\r\n"+Phrases.Instruction,"default instruction");
        Check(Phrases.Compose(tail,false)==tail && Phrases.Compose("  ",true)=="","disabled or empty");
        var idle=new Session {Start=true};
        var active=new Session {StopVoice=true,StopTask=true,Mute=true};
        var paused=new Session {Start=true,StopTask=true};
        var muted=new Session {StopVoice=true,StopTask=true,Unmute=true};
        Check(idle.Button(Intent.Wake)=="Start Voice" && active.Button(Intent.Wake)==null && paused.Button(Intent.Wake)==null,"busy guard");
        Check(idle.Button(Intent.Resume)==null && paused.Button(Intent.Resume)=="Start Voice","resume guard");
        Check(active.Button(Intent.Mute)=="Stop Voice" && paused.Verified(Intent.Mute),"stop voice");
        Check(muted.Button(Intent.Unmute)=="Unmute microphone" && active.Button(Intent.Unmute)==null &&
            active.Verified(Intent.Unmute) && muted.Button(Intent.Resume)==null,"unmute independent");
        Check(idle.Button(Intent.End)==null && active.Button(Intent.End)=="Stop Skydive","stop task guard");
        for (int i=0; i<64; ++i) {
            var state=new Session { Start=(i&1)!=0, StopVoice=(i&2)!=0, StopTask=(i&4)!=0,
                Mute=(i&8)!=0,Unmute=(i&16)!=0, Ambiguous=(i&32)!=0 };
            foreach (Intent action in Enum.GetValues(typeof(Intent))) {
                string label=state.Button(action);
                if (state.Ambiguous || (state.Start && state.StopVoice) || (state.Mute && state.Unmute))
                    Check(label==null,"ambiguous control set");
                if (!state.StopTask && action!=Intent.Wake) Check(label==null,"no active task");
                if (label=="Unmute microphone") Check(action==Intent.Unmute,"unmute only");
                if (label=="Stop Skydive") Check(action==Intent.End || action==Intent.Confirm,"explicit end only");
            }
        }
        var confirm=new Confirmation();
        confirm.Arm("a",0);
        Check(!confirm.Take("b",1) && !confirm.Take("a",2),"changed window");
        confirm.Arm("a",100);
        Check(!confirm.Take("a",10100),"expired");
        confirm.Arm("a",100);
        Check(confirm.Take("a",10099) && !confirm.Take("a",10099),"one use");
        string file=Path.Combine(Path.GetTempPath(), "hey-check-"+Guid.NewGuid().ToString("N")+".txt");
        try {
            var p=Preferences.Load(file);
            Check(p.EndAfter && p.Shortcuts && !p.AllowControl && p.OpenKeys==0,"first launch");
            p.AllowControl=true; p.OpenKeys=0x20020; p.Shortcuts=false; p.EndAfter=false; p.Save(file);
            var read=Preferences.Load(file);
            Check(!read.EndAfter && !read.Shortcuts && read.AllowControl && read.OpenKeys==0x20020,"saved/reloaded");
            Check(File.ReadAllLines(file).Length==5 && !File.ReadAllText(file).Contains(tail),"preferences only");
            p.AllowControl=false; p.Save(file);
            Check(!Preferences.Load(file).AllowControl,"revoked after restart");
            Check(!Preferences.ValidKeys(0x41) && !Preferences.ValidKeys(0x20041) &&
                !Preferences.ValidKeys(0x6000d) && Preferences.ValidKeys(0x60053),"hotkey allowlist");
            File.WriteAllText(file,"v1\n1\n1\n1\n65");
            try { Preferences.Load(file); throw new Exception("unsafe preferences accepted"); }
            catch (InvalidDataException) { Check(true,"invalid prefs"); }
        } finally { if (File.Exists(file)) File.Delete(file); }
        Console.WriteLine("PASS: "+count+" checks. No microphone, UI automation or live Skydive calls.");
    }
}
