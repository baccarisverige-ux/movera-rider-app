// An answered resync is told once: by itself on a line that never was down,
// else by the connection that comes back (the kept cancel listens to both).
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';

import 'banner_server.dart';

void main() {
  void told(String what, int alone, int back, void Function(ProofServer s) go) {
    test(what, () {
      fakeAsync((async) {
        final s = ProofServer(async)..openHealthy();
        var byItself = 0;
        var cameBack = 0;
        var down = false;
        s.connection.resyncs.listen((_) => byItself++);
        s.connection.states.listen((state) {
          if (state != RealtimeState.connected) {
            down = true;
          } else if (down) {
            down = false;
            cameBack++;
          }
        });
        go(s);
        async.elapse(const Duration(minutes: 2));
        expect((byItself, cameBack), (alone, back));
        s.close();
      });
    });
  }

  told('healthy line', 1, 0, (s) => s.rt.reconnectAndResync('trp_1'));

  told('the first read drops, the next one answers', 0, 1, (s) {
    s.script.add(Read(ms(300), drop: true));
    s.rt.reconnectAndResync('trp_1');
  });

  told('the line was lost', 0, 1, (s) {
    s.line!.close();
    s.usual = Read(ms(100), drop: true);
    s.streamDown = true;
    s.async.elapse(const Duration(seconds: 12));
    s.usual = Read(ms(300));
    s.streamDown = false;
    s.rt.reconnectAndResync('trp_1');
  });
}
