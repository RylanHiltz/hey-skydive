using Microsoft.Win32;
using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace HeySkydive
{
    internal sealed class Tray : Form
    {
        [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr handle);
        static readonly Color ink=Color.FromArgb(21,39,56), accent=Color.FromArgb(0,113,102);
        static Icon MicIcon(Color color, bool slash)
        {
            using (var image=new Bitmap(32,32))
            using (var g=Graphics.FromImage(image))
            using (var bg=new SolidBrush(color))
            using (var pen=new Pen(Color.White,2.4f)) {
                g.SmoothingMode=SmoothingMode.AntiAlias;
                g.FillEllipse(bg,0,0,32,32);
                g.FillEllipse(Brushes.White,12,5,8,8);
                g.FillRectangle(Brushes.White,12,9,8,6);
                g.FillEllipse(Brushes.White,12,11,8,8);
                g.DrawArc(pen,8,6,16,16,0,180);
                g.DrawLine(pen,16,22,16,26);
                g.DrawLine(pen,11,26,21,26);
                if (slash) {
                    using(var border=new Pen(color,6)) g.DrawLine(border,6,6,26,26);
                    g.DrawLine(pen,6,6,26,26);
                }
                var ptr=image.GetHicon();
                try { using(var source=Icon.FromHandle(ptr)) return (Icon)source.Clone(); }
                finally { DestroyIcon(ptr); }
            }
        }

        readonly string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Hey Skydive","preferences.txt");
        readonly Icon off=MicIcon(ink,true), on=MicIcon(accent,false), test=MicIcon(Color.DarkOrange,false);
        readonly NotifyIcon tray=new NotifyIcon();
        readonly ContextMenuStrip menu=new ContextMenuStrip();
        readonly Stopwatch clock=Stopwatch.StartNew();
        readonly System.Windows.Forms.Timer timer=new System.Windows.Forms.Timer {Interval=200};
        readonly Confirmation confirm=new Confirmation();
        readonly Startup startup;
        readonly Panel startupCard=new Panel();
        readonly Label startupQuestion=new Label(), startupDetails=new Label();
        readonly Button changeStartup=new Button(), dismissStartup=new Button();
        ShortcutState offeredState;
        Preferences prefs;
        Label micState, status, saved;
        Button listen, trial, cancel;
        TextBox draft, shortcut;
        ToolStripItem toggle;
        LocalSpeech speech;
        long testUntil, resumeAt;
        bool testing, busy, exiting;
        volatile int generation;

        [STAThread] static void Main(string[] args)
        {
            bool automatic=Startup.TrayLaunch(args);
            bool first;
            using (var guard=new Mutex(true,@"Local\HeySkydive.Tray.v1",out first)) {
                if (!first) {
                    if (!automatic) MessageBox.Show("Hey Skydive is already running. Open its microphone icon by the clock or in hidden icons.");
                    return;
                }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                // A sign-in launch creates only the tray icon. Never show then hide a panel.
                using (var window=new Tray()) {
                    window.FormClosed+=delegate { Application.ExitThread(); };
                    // The hidden handle receives callbacks even if the panel was never opened.
                    var handle=window.Handle;
                    if (!automatic) window.OpenPanel();
                    if (window.startup.Offer(automatic)) window.ShowStartup();
                    Application.Run();
                }
                GC.KeepAlive(guard);
            }
        }
        Label TextLine(string text,int x,int y,int w,int h,float size,bool bold)
        {
            var l=new Label {Text=text, Bounds=new Rectangle(x,y,w,h), Font=new Font("Segoe UI",size,bold?FontStyle.Bold:FontStyle.Regular),
                TextAlign=ContentAlignment.MiddleLeft, ForeColor=ink, UseMnemonic=false};
            Controls.Add(l); return l;
        }
        Button Command(string text,int x,int y,int w,Action action,bool primary=false)
        {
            var b=new Button {Text=text,Bounds=new Rectangle(x,y,w,34),FlatStyle=FlatStyle.Flat,
                BackColor=primary?accent:Color.White, ForeColor=primary?Color.White:ink,Cursor=Cursors.Hand};
            b.FlatAppearance.BorderColor=primary?accent:Color.FromArgb(194,205,210);
            b.Click+=delegate {action();};
            Controls.Add(b);return b;
        }
        void Option(string name,int x,int y,int w,bool value,Action<bool> update)
        {
            var box=new CheckBox {Text=name,Checked=value,Bounds=new Rectangle(x,y,w,28)};
            box.CheckedChanged+=delegate {update(box.Checked); SaveOptions();};
            Controls.Add(box);
        }
        void SaveOptions()
        {
            try { prefs.Save(path); saved.Text="Preferences saved on this PC"; }
            catch { saved.Text="Save failed. Changes apply only until exit."; }
        }
        void OpenPanel()
        {
            Rectangle area=Screen.FromPoint(Cursor.Position).WorkingArea;
            Location=new Point(Math.Max(area.Left,area.Right-Width-12),Math.Max(area.Top,area.Bottom-Height-12));
            Show(); Activate();
        }
        void CopyText(string value)
        {
            if (String.IsNullOrEmpty(value)) { Report("No draft to copy."); return; }
            try { Clipboard.SetText(value); Report("Copied to the Windows clipboard."); }
            catch { Report("Clipboard unavailable. Try again."); }
        }
        void Report(string text)
        {
            status.Text=text;
            if (!Visible && !exiting) tray.ShowBalloonTip(3000,"Hey Skydive",text,ToolTipIcon.Info);
        }

        void SetupStartupCard()
        {
            startupCard.Bounds=new Rectangle(16,350,400,172);
            startupCard.BackColor=Color.White;
            startupCard.Visible=false;
            startupQuestion.Bounds=new Rectangle(12,8,376,26);
            startupQuestion.Font=new Font("Segoe UI",11,FontStyle.Bold);
            startupDetails.Bounds=new Rectangle(12,39,376,84);
            changeStartup.Bounds=new Rectangle(12,125,181,34);
            dismissStartup.Bounds=new Rectangle(205,125,181,34);
            dismissStartup.Click+=delegate { startupCard.Hide(); };
            changeStartup.Click+=delegate {
                bool adding=offeredState==ShortcutState.Missing;
                bool success=startup.Change(offeredState);
                startupCard.Hide();
                saved.Text=success ? (adding?"Startup shortcut added for your Windows account.":"Startup shortcut removed.") :
                    "Change unverified. Check shell:startup in File Explorer.";
            };
            startupCard.Controls.AddRange(new Control[]{startupQuestion,startupDetails,changeStartup,dismissStartup});
            Controls.Add(startupCard);
            startupCard.BringToFront();
        }
        void ShowStartup()
        {
            offeredState=startup.State();
            bool adding=offeredState==ShortcutState.Missing;
            bool ours=offeredState==ShortcutState.Ours;
            changeStartup.Visible=adding || ours;
            changeStartup.Text=adding?"Add startup shortcut":"Remove shortcut";
            dismissStartup.Text=adding?"No thanks":ours?"Keep shortcut":"Close";
            startupQuestion.Text=adding?"Start Hey Skydive when you sign in?":
                ours?"Startup shortcut installed":"Check your Startup folder";
            startupDetails.Text=adding?
                "Adds a shortcut for your Windows account. Only the tray icon starts. The mic stays off. This won’t open Skydive. Change this anytime under Startup.":
                ours?"Windows can start the tray icon with the mic off. Windows Startup settings can override the shortcut. Removing it leaves this session running.":
                "The folder is unavailable or a shortcut belongs to another copy. Nothing was changed. Open shell:startup in File Explorer to review it.";
            startupCard.Show();
            dismissStartup.Focus();
            if (adding && !startup.RememberOffer()) saved.Text="Could not save this prompt preference.";
        }

        Tray()
        {
            startup=new Startup(Path.GetDirectoryName(path),Environment.GetFolderPath(Environment.SpecialFolder.Startup),
                Application.ExecutablePath,new ShellLinks());
            bool invalid=false;
            try { prefs=Preferences.Load(path); }
            catch { prefs=new Preferences(); invalid=true; }
            Font=new Font("Segoe UI",9.5f);
            Text="Hey Skydive"; Icon=off; ShowInTaskbar=false; MaximizeBox=false; MinimizeBox=false;
            StartPosition=FormStartPosition.Manual; FormBorderStyle=FormBorderStyle.FixedSingle;
            AutoScaleDimensions=new SizeF(96,96); AutoScaleMode=AutoScaleMode.Dpi;
            ClientSize=new Size(432,616);
            BackColor=Color.FromArgb(245,248,250); ForeColor=ink;
            TextLine("Hey Skydive",18,9,170,36,17,true);
            Command("Startup",193,12,94,ShowStartup);
            Command("Mic privacy",294,12,120,delegate {
                try {Process.Start(new ProcessStartInfo("ms-settings:privacy-microphone"){UseShellExecute=true});}
                catch {Report("Open Windows Settings → Privacy & security → Microphone.");}
            });
            micState=TextLine("",19,51,395,26,11,true);
            listen=Command("",18,82,199,Toggle,true);
            trial=Command("Test locally · 15s",226,82,188,delegate { Start(true); });
            TextLine("SKYDIVE",18,127,105,23,9,true);
            Option("Allow Skydive control",122,124,190,prefs.AllowControl,delegate(bool enabled) {
                CancelWork(); prefs.AllowControl=enabled;
                Report(enabled?"Control allowed. Use Recheck to inspect Skydive.":"Control off. Drafts stay local.");
            });
            Command("Recheck",319,120,95,delegate { Dispatch(Intent.Check); });
            status=TextLine(prefs.AllowControl?"Open Skydive in ChatGPT, then recheck.":"Control off. Local drafts and tests are available.",
                19,157,395,50,9.5f,false);
            Command("Start Voice",18,213,119,delegate {Dispatch(Intent.Wake);});
            Command("Stop Voice",144,213,123,delegate {Dispatch(Intent.Mute);});
            Command("Unmute mic",274,213,140,delegate {Dispatch(Intent.Unmute);});
            TextLine("Open Skydive shortcut",19,254,180,26,9.5f,true);
            shortcut=new TextBox {ReadOnly=true,BackColor=Color.White,Bounds=new Rectangle(199,255,215,25),
                AccessibleName="Press the shortcut configured in ChatGPT, or Backspace to clear"};
            shortcut.KeyDown+=CaptureKeys;
            var presets=new ContextMenuStrip();
            foreach (var keys in new[] {Keys.Control|Keys.Space,Keys.Control|Keys.Shift|Keys.Space,
                Keys.Control|Keys.Alt|Keys.Space,Keys.Control|Keys.Alt|Keys.S,Keys.None}) {
                var choice=keys;
                presets.Items.Add(keys==Keys.None?"Clear":new KeysConverter().ConvertToString(choice),null,
                    delegate {SetKeys((int)choice);});
            }
            shortcut.ContextMenuStrip=presets;
            Controls.Add(shortcut);
            KeyLabel();
            TextLine("Match ChatGPT’s shortcut. Right-click for presets or to clear.",19,283,402,24,8.7f,false);
            Option("End after task",18,314,156,prefs.EndAfter,delegate(bool value) {prefs.EndAfter=value;});
            Option("Voice shortcuts",183,314,151,prefs.Shortcuts,delegate(bool value) {
                prefs.Shortcuts=value; CancelWork();
            });
            Command("Phrases",332,310,82,ShowHelp);
            TextLine("LAST REQUEST",18,355,206,25,9,true);
            TextLine("In memory only",294,355,120,25,9,false);
            draft=new TextBox {Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Vertical,BackColor=Color.White,
                Bounds=new Rectangle(18,385,396,89), AccessibleName="Last request"};
            Controls.Add(draft);
            Command("Copy draft",18,483,113,delegate { CopyText(draft.Text); });
            Command("Clear",138,483,76,delegate { CancelWork(); draft.Clear(); });
            Command("Copy default instruction",221,483,193,delegate { CopyText(Phrases.Instruction); });
            cancel=Command("Cancel end request",18,528,189,delegate { confirm.Clear(); Report("Kept the task running."); Render(); });
            Command("Hide to tray",225,528,189,Hide);
            saved=TextLine(invalid?"Could not read preferences. Control is off.":"Close hides this panel. Right-click the tray icon to quit.",19,571,398,30,9,false);
            SetupStartupCard();

            menu.Items.Add("Show controls",null,delegate { OpenPanel(); });
            toggle=menu.Items.Add("Turn wake mic on",null,delegate { Toggle(); });
            menu.Items.Add("Test locally",null,delegate { OpenPanel(); Start(true); });
            menu.Items.Add("Startup…",null,delegate { OpenPanel(); ShowStartup(); });
            menu.Items.Add("Privacy and data",null,delegate {
                OpenPanel();
                MessageBox.Show(this,
                    "Starting the tray icon does not start the microphone or open Skydive.\n\n"+
                    "When you turn listening on, Windows recognizes nearby speech locally. Hey Skydive keeps the last draft in memory. It saves settings and whether you saw the startup offer, with no audio or transcript log.\n\n"+
                    "Allow Skydive control lets the app open Skydive, operate voice and task controls, and place draft text there for review. Skydive processes its own voice sessions separately. Copy buttons put text on the Windows clipboard.",
                    "Hey Skydive · Privacy and data",MessageBoxButtons.OK,MessageBoxIcon.Information);
            });
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("Quit Hey Skydive",null,delegate { exiting=true; Close(); });
            tray.ContextMenuStrip=menu;
            tray.MouseClick+=delegate(object sender,MouseEventArgs e) {
                if (e.Button==MouseButtons.Left) { if (Visible) Hide(); else OpenPanel(); }
            };
            Render();
            tray.Visible=true;
            FormClosing+=delegate(object sender,FormClosingEventArgs e) {
                if (!exiting && e.CloseReason==CloseReason.UserClosing) { e.Cancel=true; Hide(); }
            };
            FormClosed+=delegate {
                exiting=true; SystemEvents.SessionSwitch-=SessionChanged; SystemEvents.PowerModeChanged-=PowerChanged;
                timer.Stop(); Stop(); tray.Visible=false; tray.Dispose(); menu.Dispose(); presets.Dispose(); timer.Dispose();
                off.Dispose(); on.Dispose(); test.Dispose();
            };
            SystemEvents.SessionSwitch+=SessionChanged;
            SystemEvents.PowerModeChanged+=PowerChanged;
            timer.Tick+=delegate {
                long now=clock.ElapsedMilliseconds;
                if (testing && now>=testUntil) {Stop(); Report("Local test finished. Wake mic off.");}
                if (resumeAt!=0 && now>=resumeAt && !busy) Start(false);
                if (cancel.Enabled && !confirm.Pending(now)) { confirm.Clear(); Report("Confirmation expired. Task unchanged."); Render(); }
            };
        }
        void KeyLabel()
        {
            shortcut.Text=prefs.OpenKeys==0?"Optional · press keys here":
                new KeysConverter().ConvertToString((Keys)prefs.OpenKeys);
        }
        void CaptureKeys(object sender, KeyEventArgs e)
        {
            if (e.KeyCode==Keys.Tab) return;
            e.SuppressKeyPress=true;
            if (e.KeyCode==Keys.ShiftKey || e.KeyCode==Keys.Menu || e.KeyCode==Keys.ControlKey) return;
            SetKeys(e.KeyCode==Keys.Back ? 0 : (int)e.KeyData);
        }
        void SetKeys(int code)
        {
            if (code!=0 && !Preferences.ValidKeys(code)) {
                Report("Use Ctrl+Space or two modifiers with a letter or function key.");return;
            }
            CancelWork(); prefs.OpenKeys=code; KeyLabel(); SaveOptions();
        }
        void ShowHelp()
        {
            MessageBox.Show(this,"Hey Skydive   •   Start Voice if available\nHey Skydive, write a prompt for Atlas   •   Draft for review\n\n"+
                "Skydive mute   •   Stop Voice, keep the task\nSkydive resume   •   Restart Voice in an active task\nSkydive unmute   •   Unmute the Skydive mic only\n"+
                "Skydive end call   •   End the task immediately\nEnd a call   •   Ask before ending\nSkydive confirm   •   Confirm within 10 seconds\n"+
                "Skydive show controls   •   Open this panel\nSkydive stop listening   •   Turn off the local mic\n\n"+
                "Say shortcuts on their own. Nearby voices can trigger actions. Test locally never controls Skydive.",
                "Wake and shortcuts");
        }
        void SessionChanged(object sender,SessionSwitchEventArgs e)
        {
            if (e.Reason==SessionSwitchReason.SessionLock || e.Reason==SessionSwitchReason.SessionLogoff ||
                e.Reason==SessionSwitchReason.ConsoleDisconnect || e.Reason==SessionSwitchReason.RemoteDisconnect) Post(Stop);
        }
        void PowerChanged(object sender,PowerModeChangedEventArgs e) { if (e.Mode==PowerModes.Suspend) Post(Stop); }
        void Post(Action callback)
        {
            try { if (!exiting && IsHandleCreated) BeginInvoke(new Action(delegate {if (!exiting) callback();})); }
            catch (InvalidOperationException) {}
        }
        void Render()
        {
            bool enabled=speech!=null || resumeAt!=0;
            string state=testing?"Testing locally":speech!=null?"Listening locally":resumeAt!=0?"Paused · rearming":"Wake microphone off";
            micState.Text=state; micState.ForeColor=enabled?accent:ink;
            tray.Icon=testing?test:speech!=null?on:off;
            tray.Text="Hey Skydive · "+state;
            listen.Text=toggle.Text=enabled?"Turn wake mic off":"Turn wake mic on";
            trial.Enabled=!testing && !busy;
            cancel.Enabled=confirm.Pending(clock.ElapsedMilliseconds);
            timer.Enabled=testing || resumeAt!=0 || cancel.Enabled;
        }
        void CancelWork() { generation++; confirm.Clear(); Render(); }
        void Release()
        {
            var old=speech; speech=null;
            if (old!=null) old.Dispose();
        }
        void Stop() { testing=false; resumeAt=0; CancelWork(); Release(); Render(); }
        void Toggle() { if (speech!=null || resumeAt!=0) Stop(); else Start(false); }
        void Start(bool testMode)
        {
            if (busy) {Report("Wait for the pending check to finish.");return;}
            Stop();
            var local=speech=new LocalSpeech();
            try {
                local.Start(delegate(string text, float confidence, bool competing) {
                    Post(delegate { if (speech==local) Heard(text,confidence,competing); });
                },delegate {
                    Post(delegate { if (speech==local) {Stop(); Report("Local speech stopped. Check input and try again.");} });
                });
                testing=testMode; testUntil=clock.ElapsedMilliseconds+15000;
                if (testing) Report("Say Hey Skydive or a shortcut. No action will run.");
            } catch (NotSupportedException e) { Stop(); Report(e.Message); }
            catch (Exception) { Stop(); Report("Cannot start speech. Check Mic privacy, your input device and US English speech."); }
            Render();
        }
        void Heard(string text,float confidence,bool competing)
        {
            if (busy) return;
            string tail;
            var action=Phrases.Parse(text,confidence,competing,testing || prefs.Shortcuts,out tail);
            if (action==Intent.None) return;
            if (testing) { Stop(); Report("Detected "+action+". Test complete. No action performed."); return; }
            if (action==Intent.Quiet) {Stop();Report("Wake mic off. Resume from the tray.");return;}
            if (action==Intent.Show) {OpenPanel();return;}
            if (action==Intent.Draft) { startupCard.Hide(); draft.Text=Phrases.Compose(tail,prefs.EndAfter); }
            Dispatch(action);
        }
        async void Dispatch(Intent action)
        {
            if (busy || testing) return;
            if (action!=Intent.Confirm && action!=Intent.Check) confirm.Clear();
            if (action==Intent.Confirm && !confirm.Pending(clock.ElapsedMilliseconds)) return;
            if (!prefs.AllowControl) {
                Report(action==Intent.Draft?"Draft ready. Open controls and copy it.":"Skydive control is off. Enable it in the panel.");
                Render(); return;
            }
            if ((action==Intent.Wake || action==Intent.Draft) && speech!=null) {
                Release(); resumeAt=long.MaxValue;
            }
            busy=true;
            int ticket=generation, chord=prefs.OpenKeys;
            string copy=action==Intent.Draft?draft.Text:null;
            status.Text="Checking Skydive…"; Render();
            try {
                var result=await Task.Run(delegate {return Skydive.Run(action,chord,copy,confirm,
                    delegate {return clock.ElapsedMilliseconds;},delegate {return ticket==generation;});});
                if (exiting || ticket!=generation) return;
                if (result.AskTarget!=null) {
                    confirm.Arm(result.AskTarget,clock.ElapsedMilliseconds); OpenPanel();
                }
                if (action==Intent.Draft && !result.Message.StartsWith("Draft placed",StringComparison.Ordinal))
                    Report("Draft ready. "+result.Message);
                else Report(result.Message);
            } catch (Exception) {
                if (!exiting && ticket==generation) Report("Cannot verify Skydive. Check its controls directly.");
            } finally {
                busy=false;
                if (!exiting) {
                    if (resumeAt!=0) resumeAt=clock.ElapsedMilliseconds+2000;
                    Render();
                }
            }
        }
    }
}
