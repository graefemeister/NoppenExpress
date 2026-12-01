import 'package:flutter_test/flutter_test.dart';
import 'package:noppenexpress_ble/controllers/handset_manager.dart';
import 'package:noppenexpress_ble/controllers/train_controller.dart';
import 'package:noppenexpress_ble/mould_king_40_protocol.dart';

class _TestTrainController extends TrainController {
  int hardwareCommandCalls = 0;

  _TestTrainController(super.config);

  @override
  Future<void> connectAndInitialize() async {
    isRunning = true;
  }

  @override
  void sendHardwareCommand() {
    hardwareCommandCalls++;
  }

  @override
  Future<void> senderLoop() async {}
}

void main() {
  group('PortConfig Datenmodell & Serialisierung', () {
    test('toJson / fromJson Roundtrip inkl. Grenzen (1-100%, 0-2000ms)', () {
      const original = PortConfig(
        behavior: PortBehavior.toggle,
        customName: 'Führerstand',
        iconKey: 'cabin',
        inverted: true,
        maxPower: 1,
        fadeDurationMs: 600,
      );

      final json = original.toJson();
      final restored = PortConfig.fromJson(json);

      expect(restored, equals(original));
      expect(restored.maxPower, 1);
      expect(restored.fadeDurationMs, 600);
      expect(restored.autoOffMs, isNull);
    });

    test('Clamping von ungültigen Werten in fromJson und copyWith', () {
      final fromLow = PortConfig.fromJson({
        'behavior': 'toggle',
        'customName': 'Dimmer',
        'iconKey': 'lightbulb',
        'maxPower': 0,
        'fadeDurationMs': -50,
      });
      expect(fromLow.maxPower, 1);
      expect(fromLow.fadeDurationMs, 0);

      final fromHigh = PortConfig.fromJson({
        'behavior': 'momentary',
        'customName': 'Entkuppler',
        'iconKey': 'bolt',
        'maxPower': 150,
        'fadeDurationMs': 5000,
        'autoOffMs': 3000,
      });
      expect(fromHigh.maxPower, 100);
      expect(fromHigh.fadeDurationMs, 2000);
      expect(fromHigh.autoOffMs, 3000);

      final cleared = fromHigh.copyWith(clearAutoOffMs: true);
      expect(cleared.autoOffMs, isNull);
    });
  });

  group('Abwärtskompatibilität & Datenmigration (TrainConfig.fromMap)', () {
    test('Migriert motor, light, directional_light und oldInverted verlustfrei', () {
      final legacyMap = {
        'id': 'loco_1',
        'name': 'BR 218',
        'mac': 'AA:BB:CC:DD:EE:FF',
        'protocol': 'buwizz2',
        'gears': {'0': 0, '1': 25, '2': 50, '3': 75, '4': 100},
        'inverted': true,
        'portSettings': {
          'A': 'motor',
          'B': 'light',
          'C': 'directional_light',
          'D': 'none',
        },
      };

      final cfg = TrainConfig.fromMap(legacyMap);

      expect(cfg.portConfigs['A']?.behavior, PortBehavior.motor);
      expect(cfg.portConfigs['A']?.inverted, isTrue);

      expect(cfg.portConfigs['B']?.behavior, PortBehavior.toggle);
      expect(cfg.portConfigs['B']?.customName, 'Licht');
      expect(cfg.portConfigs['B']?.iconKey, 'lightbulb');
      expect(cfg.portConfigs['B']?.maxPower, 100);
      expect(cfg.portConfigs['B']?.fadeDurationMs, 0);

      expect(cfg.portConfigs['C']?.behavior, PortBehavior.directional);
      expect(cfg.portConfigs['C']?.customName, 'Spitzensignal');
      expect(cfg.portConfigs['C']?.iconKey, 'headlight');
      expect(cfg.portConfigs['C']?.maxPower, 100);
      expect(cfg.portConfigs['C']?.fadeDurationMs, 0);
      expect(cfg.portConfigs['C']?.inverted, isTrue);

      expect(cfg.portConfigs.containsKey('D'), isFalse);
    });

    test('Migriert bisherige Rollen light_static, light_dir_inv, door, smoke', () {
      final legacyMap = {
        'id': 'loco_2',
        'name': 'Dampflok',
        'mac': '11:22:33:44:55:66',
        'protocol': 'mould_king',
        'gears': {'0': 0, '1': 25, '2': 50, '3': 75, '4': 100},
        'portSettings': {
          'A': 'motor',
          'B': 'light_dir_inv',
          'C': 'door',
          'D': 'smoke',
        },
        'portMaxPower': {'B': 45},
        'lightFadeMs': 500,
      };

      final cfg = TrainConfig.fromMap(legacyMap);

      expect(cfg.portConfigs['B']?.behavior, PortBehavior.directional);
      expect(cfg.portConfigs['B']?.inverted, isTrue);
      expect(cfg.portConfigs['B']?.maxPower, 45);
      expect(cfg.portConfigs['B']?.fadeDurationMs, 500);

      expect(cfg.portConfigs['C']?.behavior, PortBehavior.polaritySwitch);
      expect(cfg.portConfigs['C']?.customName, 'Tür');

      expect(cfg.portConfigs['D']?.behavior, PortBehavior.toggle);
      expect(cfg.portConfigs['D']?.customName, 'Dampf');
      expect(cfg.portConfigs['D']?.iconKey, 'smoke');
    });
  });

  group('TrainController: 5 Presets, 1%-Dimmer & Double-Fading-Engine', () {
    test('Toggle mit 1% maxPower und Double-Fading-Formel', () {
      final cfg = TrainConfig(
        id: 't1',
        name: 'Test',
        mac: '00:00',
        protocol: 'lego_hub',
        portConfigs: {
          'A': const PortConfig(behavior: PortBehavior.motor),
          'B': const PortConfig(
            behavior: PortBehavior.toggle,
            customName: 'Licht',
            maxPower: 1,
            fadeDurationMs: 0,
          ),
          'C': const PortConfig(
            behavior: PortBehavior.toggle,
            customName: 'Kabine',
            maxPower: 60,
            fadeDurationMs: 300,
          ),
        },
      );
      final ctrl = _TestTrainController(cfg)..isRunning = true;

      // 1% sofort ohne Fading
      ctrl.setTogglePort('B', true);
      expect(ctrl.getPortPower('B'), 1);

      // 60% mit 300ms Fading bei 30ms Tick -> stepPerTick = 60 / (300/30) = 6.0
      ctrl.setTogglePort('C', true);
      expect(ctrl.getTargetPortPowerDouble('C'), 60.0);
      expect(ctrl.getCurrentPortPowerDouble('C'), 0.0);

      final bool done1 = ctrl.stepFadeTick(30);
      expect(done1, isFalse);
      expect(ctrl.getCurrentPortPowerDouble('C'), closeTo(6.0, 0.001));
      expect(ctrl.getPortPower('C'), 6);

      for (int i = 0; i < 9; i++) {
        ctrl.stepFadeTick(30);
      }
      expect(ctrl.getCurrentPortPowerDouble('C'), closeTo(60.0, 0.001));
      expect(ctrl.getPortPower('C'), 60);

      ctrl.emergencyStop();
      expect(ctrl.getPortPower('B'), 0);
      expect(ctrl.getPortPower('C'), 0);
    });

    test('Momentary: Sofort maxPower, sofort 0 bei Loslassen & Auto-Stopp', () async {
      final cfg = TrainConfig(
        id: 't2',
        name: 'Test',
        mac: '00:00',
        protocol: 'sbrick',
        portConfigs: {
          'B': const PortConfig(
            behavior: PortBehavior.momentary,
            customName: 'Entkuppler',
            maxPower: 80,
            autoOffMs: 80,
          ),
        },
      );
      final ctrl = _TestTrainController(cfg)..isRunning = true;

      ctrl.activateMomentaryPort('B');
      expect(ctrl.isMomentaryPortActive('B'), isTrue);
      expect(ctrl.getPortPower('B'), 80);

      ctrl.deactivateMomentaryPort('B');
      expect(ctrl.isMomentaryPortActive('B'), isFalse);
      expect(ctrl.getPortPower('B'), 0);

      // Auto-Stopp Timer testen
      ctrl.activateMomentaryPort('B');
      expect(ctrl.getPortPower('B'), 80);
      await Future.delayed(const Duration(milliseconds: 140));
      expect(ctrl.isMomentaryPortActive('B'), isFalse);
      expect(ctrl.getPortPower('B'), 0);

      await ctrl.disconnect();
    });

    test('Directional: keepOnAtStop=true (Standard) leuchtet bei Halt & wechselt im Stand per setDirection', () async {
      final cfg = TrainConfig(
        id: 't3',
        name: 'Test',
        mac: '00:00',
        protocol: 'buwizz2',
        portConfigs: {
          'A': const PortConfig(behavior: PortBehavior.motor),
          'B': const PortConfig(
            behavior: PortBehavior.directional,
            customName: 'Spitzensignal',
            maxPower: 70,
            fadeDurationMs: 0,
            keepOnAtStop: true,
          ),
          'C': const PortConfig(
            behavior: PortBehavior.directional,
            customName: 'Fahrt-Effekt',
            maxPower: 60,
            fadeDurationMs: 0,
            keepOnAtStop: false,
          ),
        },
      );
      final ctrl = _TestTrainController(cfg)..isRunning = true;

      // Beim Verbinden syncDirectionalPorts() -> B leuchtet vorwärts (+70), C bleibt 0%
      ctrl.syncDirectionalPorts();
      expect(ctrl.isDirectionalPortEnabled('B'), isTrue);
      expect(ctrl.getPortPower('B'), 70);
      expect(ctrl.getPortPower('C'), 0);

      // Richtungswechsel im Stand -> B wechselt sofort auf -70, C bleibt 0
      ctrl.setDirection(false);
      expect(ctrl.getPortPower('B'), -70);
      expect(ctrl.getPortPower('C'), 0);

      // Vorwärts anfahren -> beide positiv
      ctrl.setTargetSpeed(50, forward: true);
      expect(ctrl.getPortPower('B'), 70);
      expect(ctrl.getPortPower('C'), 60);

      // Rückwärts -> beide negativ
      ctrl.setTargetSpeed(50, forward: false);
      expect(ctrl.getPortPower('B'), -70);
      expect(ctrl.getPortPower('C'), -60);

      // Sanfter Halt (Ziel 0, Ist 0) -> B bleibt in letzter Richtung (-70), C geht auf 0
      ctrl.currentSpeed = 0;
      ctrl.setTargetSpeed(0, forward: false);
      expect(ctrl.getPortPower('B'), -70);
      expect(ctrl.getPortPower('C'), 0);

      // Automatik deaktivieren -> 0%
      ctrl.setDirectionalPortEnabled('B', false);
      expect(ctrl.getPortPower('B'), 0);

      // Wieder aktivieren -> -70%
      ctrl.setDirectionalPortEnabled('B', true);
      expect(ctrl.getPortPower('B'), -70);

      // Nothalt -> sofort 0%
      ctrl.emergencyStop();
      expect(ctrl.getPortPower('B'), 0);
      expect(ctrl.getPortPower('C'), 0);

      await ctrl.disconnect();
    });

    test('PolaritySwitch: -maxPower / 0 / +maxPower inkl. inverted', () {
      final cfg = TrainConfig(
        id: 't4',
        name: 'Test',
        mac: '00:00',
        protocol: 'buwizz2',
        portConfigs: {
          'C': const PortConfig(
            behavior: PortBehavior.polaritySwitch,
            customName: 'Pantograph',
            maxPower: 55,
            inverted: true,
          ),
        },
      );
      final ctrl = _TestTrainController(cfg)..isRunning = true;

      ctrl.setPolarityPort('C', 1);
      expect(ctrl.getPortPower('C'), -55);

      ctrl.setPolarityPort('C', -1);
      expect(ctrl.getPortPower('C'), 55);

      ctrl.setPolarityPort('C', 0);
      expect(ctrl.getPortPower('C'), 0);
    });
  });

  group('Multi-Hub-Gruppierung in Doppeltraktion', () {
    test('Gruppiert Ports mit gleichem PortBehavior und customName (case-insensitive getrimmt) über Hubs', () {
      final lok = _TestTrainController(
        TrainConfig(
          id: 'lok_1',
          name: 'Lok',
          mac: '01',
          protocol: 'lego_hub',
          portConfigs: {
            'A': const PortConfig(behavior: PortBehavior.motor),
            'B': const PortConfig(
              behavior: PortBehavior.toggle,
              customName: 'Innenlicht',
              iconKey: 'cabin',
            ),
          },
          coupledUnits: [CoupledUnit(locoId: 'wagen_1')],
        ),
      );

      final wagen = _TestTrainController(
        TrainConfig(
          id: 'wagen_1',
          name: 'Waggon',
          mac: '02',
          protocol: 'circuit_cube',
          portConfigs: {
            'A': const PortConfig(
              behavior: PortBehavior.toggle,
              customName: '  innenlicht  ',
              iconKey: 'lightbulb',
            ),
            'B': const PortConfig(
              behavior: PortBehavior.directional,
              customName: 'Innenlicht',
              iconKey: 'headlight',
            ),
          },
        ),
      );

      lok.coupledControllers = [wagen];

      final groups = lok.buildPortActionGroups();
      // 1 gemeinsame Toggle-Gruppe ("Innenlicht") + 1 separate Directional-Gruppe ("Innenlicht")
      expect(groups.length, 2);

      final toggleGroup = groups.firstWhere((g) => g.behavior == PortBehavior.toggle);
      expect(toggleGroup.displayName, 'Innenlicht');
      expect(toggleGroup.targets.length, 2);
      expect(toggleGroup.targets[0].controller.config.id, 'lok_1');
      expect(toggleGroup.targets[0].portKey, 'B');
      expect(toggleGroup.targets[1].controller.config.id, 'wagen_1');
      expect(toggleGroup.targets[1].portKey, 'A');

      final dirGroup = groups.firstWhere((g) => g.behavior == PortBehavior.directional);
      expect(dirGroup.targets.length, 1);
      expect(dirGroup.targets.first.controller.config.id, 'wagen_1');
    });

    test('MouldKing40Protocol skaliert 1% nicht auf 0 herunter', () {
      final stopPacket = MouldKing40Protocol.getDrive(0, 0, 0, 0);
      final dim1Packet = MouldKing40Protocol.getDrive(0, 1, 0, 0);
      expect(dim1Packet, isNot(equals(stopPacket)));
    });
  });

  group('Verbindungsabbruch-Erkennung (onConnectionLost)', () {
    test('Workshop-Update, Nothalt (Offline-Slave) und manuelles disconnect lösen kein onConnectionLost aus', () async {
      int lostMaster = 0;
      int lostSlave = 0;

      final master = _TestTrainController(
        TrainConfig(
          id: 'm1',
          name: 'Master',
          mac: '01',
          protocol: 'lego_hub',
          coupledUnits: [CoupledUnit(locoId: 's1')],
        ),
      );
      final slave = _TestTrainController(
        TrainConfig(
          id: 's1',
          name: 'Slave',
          mac: '02',
          protocol: 'sbrick',
        ),
      );
      master.coupledControllers = [slave];
      master.onConnectionLost = () => lostMaster++;
      slave.onConnectionLost = () => lostSlave++;

      // 1. Workshop-Update im Offline-Zustand
      master.updateConfig(master.config);
      expect(lostMaster, 0);

      // 2. Master online, Slave offline -> Nothalt darf beim Offline-Slave keinen Abbruch melden
      master.isRunning = true;
      master.emergencyStop();
      expect(lostMaster, 0);
      expect(lostSlave, 0);

      // 3. Absichtliches Trennen -> kein onConnectionLost
      await master.disconnect();
      expect(master.isRunning, isFalse);
      expect(lostMaster, 0);
    });

    test('Unerwarteter Verbindungsabbruch löst onConnectionLost genau einmal aus und setzt Ports auf 0', () {
      int lostCount = 0;
      final ctrl = _TestTrainController(
        TrainConfig(
          id: 'm2',
          name: 'BR 103',
          mac: '03',
          protocol: 'sbrick',
          portConfigs: {
            'A': const PortConfig(behavior: PortBehavior.motor),
            'B': const PortConfig(
              behavior: PortBehavior.toggle,
              customName: 'Licht',
              maxPower: 80,
            ),
          },
        ),
      );
      ctrl.onConnectionLost = () => lostCount++;
      ctrl.isRunning = true;
      ctrl.setTogglePort('B', true);
      expect(ctrl.getPortPower('B'), 80);

      // Echter Verbindungsabbruch (true -> false)
      ctrl.handleUnexpectedDisconnect();
      expect(ctrl.isRunning, isFalse);
      expect(ctrl.getPortPower('B'), 0);
      expect(lostCount, 1);

      // Wiederholtes Disconnected-Event darf NICHT erneut feuern
      ctrl.handleUnexpectedDisconnect();
      expect(lostCount, 1);
    });
  });

  group('Zugfarbe (LWP3 LED-Farbe für Hub & Fernbedienung)', () {
    test('TrainConfig toMap/fromMap speichert trainColor und sanitisiert ungültige Werte', () {
      final cfg = TrainConfig(
        id: 'c1',
        name: 'ICE',
        mac: 'AA:BB',
        protocol: 'lego_hub',
        trainColor: 6, // Grün
      );

      final restored = TrainConfig.fromMap(cfg.toMap());
      expect(restored.trainColor, 6);
      expect(TrainLedColors.byCode(restored.trainColor)?.nameDe, 'Grün');

      // Alte Config ohne trainColor -> null (Automatisch)
      final legacyMap = Map<String, dynamic>.from(cfg.toMap())..remove('trainColor');
      expect(TrainConfig.fromMap(legacyMap).trainColor, isNull);

      // Ungültige Farbcodes -> null
      expect(TrainLedColors.sanitize(0), isNull);
      expect(TrainLedColors.sanitize(11), isNull);
      expect(TrainLedColors.sanitize(9), 9);
    });

    test('HandsetManager nutzt die Zugfarbe des fokussierten Zuges und fällt sonst auf Index-Farbe zurück', () {
      final hm = HandsetManager.instance;
      hm.updateTrains([]);
      expect(hm.resolveLedColorCode(), 9); // Keine Züge aktiv -> Rot

      final zug1 = _TestTrainController(
        TrainConfig(
          id: 'z1',
          name: 'Güterzug',
          mac: '01',
          protocol: 'lego_hub',
          trainColor: 8, // Orange
        ),
      )..isRunning = true;

      final zug2 = _TestTrainController(
        TrainConfig(
          id: 'z2',
          name: 'Regio',
          mac: '02',
          protocol: 'lego_hub',
          trainColor: null, // Automatisch
        ),
      )..isRunning = true;

      hm.updateTrains([zug1, zug2]);
      expect(hm.resolveLedColorCode(), 8); // Fokus auf zug1 -> Orange (8)

      hm.focusTrain(zug2);
      expect(hm.resolveLedColorCode(), HandsetManager.trainColors[1]); // Fallback Index 1 -> Gelb (7)

      zug2.config.trainColor = 2; // Lila
      hm.updateTrains([zug1, zug2]);
      expect(hm.resolveLedColorCode(), 2); // Fokus bleibt auf zug2 -> Lila (2)

      hm.updateTrains([]);
    });
  });
}
