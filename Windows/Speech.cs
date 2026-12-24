using System;
using System.Linq;
using System.Speech.Recognition;

namespace HeySkydive
{
    internal sealed class LocalSpeech : IDisposable
    {
        SpeechRecognitionEngine engine;
        internal void Start(Action<string,float,bool> heard, Action failed)
        {
            var info = SpeechRecognitionEngine.InstalledRecognizers().FirstOrDefault(r =>
                r.Culture.Name.Equals("en-US", StringComparison.OrdinalIgnoreCase) &&
                r.Id.StartsWith("MS-", StringComparison.OrdinalIgnoreCase));
            if (info == null) throw new NotSupportedException("No Microsoft English (US) desktop speech recognizer found.");
            var active = engine = new SpeechRecognitionEngine(info);
            var phrases = new GrammarBuilder { Culture = info.Culture };
            phrases.Append(new Choices(Phrases.Wakes.Concat(Phrases.Actions.Keys).ToArray()));
            active.LoadGrammar(new Grammar(phrases));
            var request = new GrammarBuilder { Culture = info.Culture };
            request.Append(new Choices(Phrases.Wakes));
            request.AppendDictation();
            active.LoadGrammar(new Grammar(request));
            // Ordinary conversation must also have a grammar so it can lose the shortcut match.
            active.LoadGrammar(new DictationGrammar());
            active.EndSilenceTimeout = TimeSpan.FromMilliseconds(550);
            active.EndSilenceTimeoutAmbiguous = TimeSpan.FromMilliseconds(850);
            active.SpeechRecognized += delegate(object sender, SpeechRecognizedEventArgs e) {
                if (engine != active) return;
                var r = e.Result;
                bool competing = r.Alternates.Any(a => Phrases.Shortcut(a.Text) == Intent.Mute);
                heard(r.Text, r.Confidence, competing);
            };
            active.RecognizeCompleted += delegate { if (engine == active) failed(); };
            active.SetInputToDefaultAudioDevice();
            active.RecognizeAsync(RecognizeMode.Multiple);
        }
        public void Dispose()
        {
            var active = engine;
            engine = null;
            if (active == null) return;
            try { active.RecognizeAsyncCancel(); } catch (InvalidOperationException) {}
            active.Dispose();
        }
    }
}
