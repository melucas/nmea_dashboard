// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.
import 'package:fake_async/fake_async.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';
import 'package:test/test.dart';

void main() {
  test('simulation is explicit, locked, and confirms requests separately', () {
    fakeAsync((clock) {
      final s = PilotSimulation();
      expect(s.enabled, isFalse);
      expect(s.requestMode(SimulatedPilotMode.auto), isFalse);
      s.start();
      expect(s.locked, isTrue);
      expect(s.requestMode(SimulatedPilotMode.auto), isFalse);
      s.unlock();
      expect(s.requestMode(SimulatedPilotMode.track), isFalse);
      expect(s.requestMode(SimulatedPilotMode.auto), isTrue);
      expect(s.mode, SimulatedPilotMode.standby);
      expect(s.pending!.mode, SimulatedPilotMode.auto);
      expect(s.adjust(1), isFalse);
      clock.elapse(const Duration(milliseconds: 750));
      expect(s.mode, SimulatedPilotMode.auto);
      expect(s.pending, isNull);
      expect(s.adjust(1), isTrue);
      expect(s.heading, 180);
      clock.elapse(const Duration(milliseconds: 750));
      expect(s.heading, 181);
      s.dispose();
      expect(clock.nonPeriodicTimerCount, 0);
    });
  });

  test('heading wraps, wind uses a separate angle, track disables adjustment', () {
    fakeAsync((clock) {
      final s = PilotSimulation()
        ..start()
        ..unlock();
      void finish() => clock.elapse(const Duration(milliseconds: 750));
      s.requestMode(SimulatedPilotMode.auto);
      finish();
      for (var i = 0; i < 18; i++) {
        expect(s.adjust(-10), isTrue);
        finish();
      }
      expect(s.heading, 0);
      s.adjust(-1);
      finish();
      expect(s.heading, 359);
      s.adjust(1);
      finish();
      expect(s.heading, 0);
      s.requestMode(SimulatedPilotMode.wind);
      finish();
      s.adjust(-10);
      finish();
      expect(s.windAngle, 35);
      expect(s.heading, 0);
      expect(s.adjust(180), isFalse);
      s.requestMode(SimulatedPilotMode.track);
      finish();
      expect(s.adjust(1), isFalse);
      s.dispose();
    });
  });

  test('rejection, expiry and stop never apply a late reply', () {
    fakeAsync((clock) {
      final s = PilotSimulation()
        ..start()
        ..unlock()
        ..setAutoConfirm(false);
      s.requestMode(SimulatedPilotMode.auto);
      final rejected = s.pending!.id;
      s.reject(rejected);
      expect(s.mode, SimulatedPilotMode.standby);
      expect(s.confirm(rejected), isFalse);
      s.requestMode(SimulatedPilotMode.auto);
      final expired = s.pending!.id;
      clock.elapse(const Duration(seconds: 9));
      expect(s.pending, isNull);
      expect(s.mode, SimulatedPilotMode.standby);
      expect(s.confirm(expired), isFalse);
      s.requestMode(SimulatedPilotMode.auto);
      final stopped = s.pending!.id;
      s.stop();
      s.start();
      s.unlock();
      s.requestMode(SimulatedPilotMode.auto);
      expect(s.confirm(stopped), isFalse);
      expect(s.mode, SimulatedPilotMode.standby);
      s.dispose();
      expect(clock.nonPeriodicTimerCount, 0);
    });
  });

  test('lock and connection loss cancel actions and reconnect never replays them', () {
    fakeAsync((clock) {
      final s = PilotSimulation()
        ..start()
        ..unlock()
        ..setAutoConfirm(false);
      s.requestMode(SimulatedPilotMode.auto);
      final id = s.pending!.id;
      s.lock();
      expect(s.pending, isNull);
      expect(s.confirm(id), isFalse);
      s.unlock();
      s.requestMode(SimulatedPilotMode.auto);
      final lost = s.pending!.id;
      s.setConnected(false);
      expect(s.locked, isTrue);
      expect(s.pending, isNull);
      s.setConnected(true);
      expect(s.locked, isTrue);
      expect(s.confirm(lost), isFalse);
      expect(s.mode, SimulatedPilotMode.standby);
      s.dispose();
    });
  });

  test('Standby can replace a pending request while controls are locked', () {
    fakeAsync((clock) {
      final s = PilotSimulation()
        ..start()
        ..unlock();
      s.requestMode(SimulatedPilotMode.auto);
      final auto = s.pending!.id;
      s.lock();
      expect(s.requestMode(SimulatedPilotMode.standby), isTrue);
      expect(s.confirm(auto), isFalse);
      clock.elapse(const Duration(milliseconds: 750));
      expect(s.mode, SimulatedPilotMode.standby);
      expect(s.locked, isTrue);
      s.dispose();
    });
  });

  test('turn requests require Track and acceptance waits for acknowledgement', () {
    fakeAsync((clock) {
      final s = PilotSimulation()
        ..start()
        ..unlock()
        ..setAutoConfirm(false);
      expect(s.simulateTurn(), isFalse);
      s.requestMode(SimulatedPilotMode.auto);
      s.confirm(s.pending!.id);
      s.requestMode(SimulatedPilotMode.track);
      s.confirm(s.pending!.id);
      expect(s.simulateTurn(), isTrue);
      final turn = s.turn!;
      expect(s.simulateTurn(), isFalse);
      expect(s.heading, 180);
      expect(s.acceptTurn(turn.id + 1), isFalse);
      expect(s.acceptTurn(turn.id), isTrue);
      expect(s.heading, 180);
      expect(s.turn, isNotNull);
      s.confirm(s.pending!.id);
      expect(s.heading, 215);
      expect(s.turn, isNull);
      s.simulateTurn();
      s.cancelTurn(s.turn!.id);
      expect(s.heading, 215);
      s.simulateTurn();
      final old = s.turn!.id;
      clock.elapse(const Duration(seconds: 31));
      expect(s.turn, isNull);
      expect(s.acceptTurn(old), isFalse);
      expect(s.heading, 215);
      s.dispose();
      expect(clock.nonPeriodicTimerCount, 0);
    });
  });
}
