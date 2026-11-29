import 'dart:js_interop';

@JS('eval')
external JSAny? _jsEval(String code);

void playNewOrderChime() {
  try {
    _jsEval('''
      (function() {
        var Ctx = window.AudioContext || window.webkitAudioContext;
        if (!Ctx) return;
        var ctx = new Ctx();
        var now = ctx.currentTime;
        [660, 880].forEach(function(freq, idx) {
          var osc = ctx.createOscillator();
          var gain = ctx.createGain();
          osc.type = 'sine';
          osc.frequency.setValueAtTime(freq, now + idx * 0.14);
          gain.gain.setValueAtTime(0.18, now + idx * 0.14);
          gain.gain.exponentialRampToValueAtTime(0.001, now + idx * 0.14 + 0.25);
          osc.connect(gain);
          gain.connect(ctx.destination);
          osc.start(now + idx * 0.14);
          osc.stop(now + idx * 0.14 + 0.26);
        });
      })();
    ''');
  } catch (_) {}
}
