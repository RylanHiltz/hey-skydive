using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;

namespace HeySkydive
{
    internal enum ShortcutState { Missing, Ours, Conflict, Unavailable }

    // Re-read the actual shortcut at each decision. The offer marker never
    // authorizes startup, even if a previous installation was opted in.
    internal sealed class Startup
    {
        internal const string Argument = "--startup";
        internal const string Description = "Open Hey Skydive in the tray with the wake microphone off.";
        readonly string marker, shortcut, executable;
        readonly IShortcutStore store;

        internal Startup(string settingsFolder, string startupFolder, string exe, IShortcutStore links)
        {
            marker = Path.Combine(settingsFolder, "startup-offered.txt");
            shortcut = String.IsNullOrWhiteSpace(startupFolder) ? null : Path.Combine(startupFolder, "Hey Skydive.lnk");
            executable = exe;
            store = links;
        }
        internal static bool TrayLaunch(string[] args)
        {
            return Array.IndexOf(args, Argument) >= 0;
        }
        internal ShortcutState State()
        {
            if (shortcut == null) return ShortcutState.Unavailable;
            try { return store.Inspect(shortcut, executable); }
            catch { return ShortcutState.Unavailable; }
        }
        internal bool Offer(bool trayLaunch)
        {
            return !trayLaunch && !File.Exists(marker) && State() == ShortcutState.Missing;
        }
        internal bool RememberOffer()
        {
            try {
                Directory.CreateDirectory(Path.GetDirectoryName(marker));
                File.WriteAllText(marker, "shown");
                return true;
            } catch { return false; }
        }
        internal bool Change(ShortcutState shown)
        {
            if (shown != ShortcutState.Missing && shown != ShortcutState.Ours) return false;
            if (State() != shown) return false;
            try {
                if (shown == ShortcutState.Missing) {
                    store.Create(shortcut, executable);
                    return State() == ShortcutState.Ours;
                }
                store.Remove(shortcut);
                return State() == ShortcutState.Missing;
            } catch { return false; }
        }
        internal static bool Matches(string target, string args, string description, string exe)
        {
            return String.Equals(target,exe,StringComparison.OrdinalIgnoreCase) &&
                args == Argument && description == Description;
        }
    }

    internal interface IShortcutStore
    {
        ShortcutState Inspect(string path,string exe);
        void Create(string path,string exe);
        void Remove(string path);
    }

    // Native Windows Shell link. No PowerShell, scheduled task, service or registry edits.
    internal sealed class ShellLinks : IShortcutStore
    {
        [ComImport, Guid("00021401-0000-0000-C000-000000000046")]
        class ShellLink {}
        [ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size, IntPtr data, uint flags);
            void GetIDList(out IntPtr list);
            void SetIDList(IntPtr list);
            void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int size);
            void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path, int size);
            void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder text, int size);
            void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string value);
            void GetHotkey(out short value);
            void SetHotkey(short value);
            void GetShowCmd(out int value);
            void SetShowCmd(int value);
            void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder path,int size,out int index);
            void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path,int index);
            void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path,uint reserved);
            void Resolve(IntPtr hwnd,uint flags);
            void SetPath([MarshalAs(UnmanagedType.LPWStr)] string value);
        }

        public ShortcutState Inspect(string path,string exe)
        {
            if (!Directory.Exists(Path.GetDirectoryName(path))) return ShortcutState.Unavailable;
            if (!File.Exists(path)) return ShortcutState.Missing;
            if ((File.GetAttributes(path) & FileAttributes.ReparsePoint)!=0) return ShortcutState.Conflict;
            var link=(IShellLinkW)new ShellLink();
            try {
                ((IPersistFile)link).Load(path,0);
                var target=new StringBuilder(32768);
                var args=new StringBuilder(4096);
                var description=new StringBuilder(1024);
                link.GetPath(target,target.Capacity,IntPtr.Zero,4); // SLGP_RAWPATH, never resolve or execute.
                link.GetArguments(args,args.Capacity);
                link.GetDescription(description,description.Capacity);
                return Startup.Matches(target.ToString(),args.ToString(),description.ToString(),exe)
                    ? ShortcutState.Ours : ShortcutState.Conflict;
            } finally { Marshal.FinalReleaseComObject(link); }
        }

        public void Create(string path,string exe)
        {
            // Verify outside the Startup folder before moving. File.Move never overwrites.
            string dir=Path.GetDirectoryName(Path.GetDirectoryName(path));
            string temp=Path.Combine(dir,"HeySkydive-"+Guid.NewGuid().ToString("N")+".lnk");
            var link=(IShellLinkW)new ShellLink();
            try {
                link.SetPath(exe);
                link.SetArguments(Startup.Argument);
                link.SetWorkingDirectory(Path.GetDirectoryName(exe));
                link.SetDescription(Startup.Description);
                ((IPersistFile)link).Save(temp,true);
                if (Inspect(temp,exe)!=ShortcutState.Ours) throw new IOException();
                File.Move(temp,path);
            } finally {
                Marshal.FinalReleaseComObject(link);
                if (File.Exists(temp)) File.Delete(temp);
            }
        }
        public void Remove(string path) { File.Delete(path); }
    }
}
