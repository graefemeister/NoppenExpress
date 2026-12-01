// ignore_for_file: file_names
import 'package:flutter/foundation.dart';               
import 'package:flutter_blue_plus/flutter_blue_plus.dart'; 
import 'train_controller.dart';
import 'dart:async';

class LegoHubController extends TrainController {
  final String serviceUuid = "00001623-1212-efde-1623-785feabcd123";
  final String charUuid = "00001624-1212-efde-1623-785feabcd123";

  // Tiefpassfilter & Last-Einbruch-Schutz für AAA-Batterien / Akkus
  double? _filteredBatteryLevel;
  DateTime _lastBatteryUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<List<int>>? _notifySubscription;
  int _ledPort = 0x32; // Standard-Port der internen RGB-LED (City Hub 88009 / Technic Hub)

  LegoHubController(super.config);

  @override
  Future<void> connectAndInitialize() async {
    device = BluetoothDevice.fromId(config.mac);

    attachConnectionStateListener(
      device!,
      onDisconnected: () {
        _filteredBatteryLevel = null;
        _notifySubscription?.cancel();
        _notifySubscription = null;
      },
    );

    try {
      // 1. Sanfter Start: Erstmal alles stoppen
      try { await FlutterBluePlus.stopScan(); } catch (_) {}
      try { await device!.disconnect(); } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 800));

      // 2. Verbinden ohne AutoConnect (wichtig für Android)
      await device!.connect(timeout: const Duration(seconds: 5), autoConnect: false);
      
      // 3. WICHTIG: Services entdecken, aber 2a05 ignorieren!
      List<BluetoothService> services = await device!.discoverServices(
        subscribeToServicesChanged: false 
      );
      
      for (var service in services) {
        if (service.uuid.toString().toLowerCase() == serviceUuid) {
          for (var characteristic in service.characteristics) {
            if (characteristic.uuid.toString().toLowerCase() == charUuid) {
              writeCharacteristic = characteristic;
            }
          }
        }
      }
      
      if (writeCharacteristic != null) {
        isRunning = true;

        // --- TELEMETRIE: LWP3 BATTERIE-STATUS ABONNIEREN ---
        try {
          await writeCharacteristic!.setNotifyValue(true);
          await _notifySubscription?.cancel();
          _notifySubscription = writeCharacteristic!.onValueReceived.listen((data) {
            // LWP3 Hub Property Message: Byte 2 = 0x01 (Hub Properties), Byte 3 = 0x06 (Battery), Byte 4 = 0x06 (Update)
            if (data.length >= 6 && data[2] == 0x01 && data[3] == 0x06 && data[4] == 0x06) {
              _updateBatteryLevel(data[5]);
            }
            // LWP3 Hub Attached I/O: Byte 2 = 0x04, Byte 4 = 0x01 (Attached), Byte 5..6 = 0x17 0x00 (RGB Light)
            if (data.length >= 7 && data[2] == 0x04 && data[4] == 0x01 && data[5] == 0x17 && data[6] == 0x00) {
              _ledPort = data[3];
              applyHubLedColor();
            }
          });
          // LWP3 Hub Property Updates aktivieren (0x02) und sofortigen Stand anfordern (0x05)
          writeCharacteristic!.write([0x05, 0x00, 0x01, 0x06, 0x02], withoutResponse: true);
          writeCharacteristic!.write([0x05, 0x00, 0x01, 0x06, 0x05], withoutResponse: true);
        } catch (e) {
          debugPrint("LegoHub Battery Telemetrie Fehler: $e");
        }

        // Zugfarbe auf die interne Hub-LED anwenden (falls konfiguriert)
        if (_effectiveLedColor != null) {
          await Future.delayed(const Duration(milliseconds: 100));
          applyHubLedColor();
        }

        onStatusChanged?.call();
        // Keine senderLoop() mehr nötig, da "On-Demand" gefunkt wird!
      } else {
        await device!.disconnect();
      }
    } catch (e) {
      debugPrint("LEGO Hub Verbindungsfehler: $e");
      isRunning = false;
      onStatusChanged?.call();
    }
  }

  void _updateBatteryLevel(int rawValue) {
    int raw = rawValue.clamp(0, 100);

    // Initialisierung beim ersten empfangenen Messwert
    if (_filteredBatteryLevel == null) {
      _filteredBatteryLevel = raw.toDouble();
      batteryLevel = raw;
      _lastBatteryUpdate = DateTime.now();
      onStatusChanged?.call();
      return;
    }

    final bool isMoving = currentSpeed != 0 || targetSpeed != 0;

    // Last-Einbruch (Voltage Sag) bei AAA-Batterien / Akkus unter Motorlast abfangen:
    if (isMoving) {
      // Wenn der Ruhezustand noch über 20% lag und unter Last plötzlich <= 10% gemeldet wird,
      // handelt es sich um einen transienten Last-Einbruch durch den Innenwiderstand -> verwerfen!
      if ((_filteredBatteryLevel! > 20 && raw <= 10) || (_filteredBatteryLevel! > 10 && raw <= 3)) {
        return;
      }
      if (raw < _filteredBatteryLevel! - 15) {
        // Starker, plötzlicher Abfall unter Last: nur minimal mitziehen
        _filteredBatteryLevel = _filteredBatteryLevel! * 0.98 + raw * 0.02;
      } else {
        // Normales Fahren: gedämpfter Tiefpassfilter
        _filteredBatteryLevel = _filteredBatteryLevel! * 0.95 + raw * 0.05;
      }
    } else {
      // Im Stillstand: Echte Leerlaufspannung ohne Laststrom -> zügig nachführen
      _filteredBatteryLevel = _filteredBatteryLevel! * 0.80 + raw * 0.20;
    }

    // Drosselung: Weitergabe an UI & TrainController maximal alle 3 Sekunden
    final now = DateTime.now();
    if (now.difference(_lastBatteryUpdate).inSeconds >= 3) {
      final int rounded = _filteredBatteryLevel!.round().clamp(0, 100);
      if (batteryLevel == null || (rounded - batteryLevel!).abs() >= 1) {
        batteryLevel = rounded;
        _lastBatteryUpdate = now;
        debugPrint("[LegoHub] Geglätteter Akkustand: $batteryLevel% (Rohwert: $raw%, Speed: $currentSpeed)");
        onStatusChanged?.call();
      }
    }
  }

  // --- ZUGFARBE AUF INTERNE HUB-LED ANWENDEN ---
  int? get _effectiveLedColor => config.trainColor ?? consistMaster?.config.trainColor;

  void applyHubLedColor({bool resetToDefaultIfNull = false}) {
    if (!isRunning || writeCharacteristic == null) return;
    final int? colorCode = _effectiveLedColor;
    if (colorCode == null && !resetToDefaultIfNull) return;

    final int safeColor = (colorCode ?? 10).clamp(1, 10); // 10 = Weiß (Hub-Standard)
    try {
      writeCharacteristic!.write(
        [0x08, 0x00, 0x81, _ledPort, 0x11, 0x51, 0x00, safeColor],
        withoutResponse: true,
      );
    } catch (e) {
      debugPrint("LegoHub LED-Farbe Fehler: $e");
    }
  }

  @override
  void updateConfig(TrainConfig newConfig) {
    final int? previousColor = _effectiveLedColor;
    super.updateConfig(newConfig);
    applyHubLedColor(resetToDefaultIfNull: previousColor != null && _effectiveLedColor == null);
    for (final slave in coupledControllers) {
      if (slave is LegoHubController) {
        slave.applyHubLedColor(resetToDefaultIfNull: previousColor != null && slave._effectiveLedColor == null);
      }
    }
  }

  // --- HILFSMETHODE FÜR DAS LEGO PROTOKOLL ---
  void _sendPortPower(int portIndex, int power) {
    if (writeCharacteristic == null || !isRunning) return;
    
    // Die Power kommt bereits fertig berechnet (-100 bis +100) aus der Basisklasse
    int finalPower = power.clamp(-100, 100);

    List<int> cmd = [
      0x08, 0x00, 0x81, portIndex, 0x11, 0x51, 0x00, finalPower.toUnsigned(8)
    ];
    writeCharacteristic!.write(cmd, withoutResponse: true);
  }

  // --- DIE HARDWARE-METHODE DER BASISKLASSE ---
  @override
  void sendHardwareCommand() {
    // Wird automatisch vom Ramping-Timer oder den Buttons aufgerufen
    if (!isRunning || writeCharacteristic == null) return;
    
    // Der LEGO PU Hub hat die physischen Ports A (0x00) und B (0x01)
    Map<String, int> hubPorts = {'A': 0x00, 'B': 0x01};

    hubPorts.forEach((portName, portIndex) {
      if (config.portConfigs.containsKey(portName)) {
        int power = getPortPower(portName);
        _sendPortPower(portIndex, power);
      } else {
        // Zur Sicherheit Strom wegnehmen, wenn der Port ungenutzt ist
        _sendPortPower(portIndex, 0);
      }
    });
  }

  // --- DIE ALTE SENDER-LOOP WIRD ARBEITSLOS ---
  @override
  Future<void> senderLoop() async {
    // Bleibt komplett leer, da das Lego-Protokoll keinen ständigen Heartbeat benötigt.
    // Alles läuft super effizient On-Demand!
  }

  @override
  Future<void> disconnect() async {
    await _notifySubscription?.cancel();
    _notifySubscription = null;
    _filteredBatteryLevel = null;
    await super.disconnect();
  }
}