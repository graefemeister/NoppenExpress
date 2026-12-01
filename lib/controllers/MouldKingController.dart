// ignore_for_file: file_names
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'dart:convert';
import 'train_controller.dart';

class MouldKingController extends TrainController {
  String _lastLoggedCmd = '';

  MouldKingController(super.config);

  @override
  Future<void> connectAndInitialize() async {
    device = BluetoothDevice.fromId(config.mac);

    attachConnectionStateListener(device!);

    await device!.connect();
    await Future.delayed(const Duration(milliseconds: 500));

    List<BluetoothService> services = await device!.discoverServices();
    for (var service in services) {
      for (var characteristic in service.characteristics) {
        if (characteristic.uuid.toString().toLowerCase().contains("ae3b")) {
          writeCharacteristic = characteristic;
        }
      }
    }

    if (writeCharacteristic != null) {
      List<String> wakeupCmds = ["T041AABBW", "T00EW", "T01F1W", "T00CW"];
      for (var cmd in wakeupCmds) {
        await writeCharacteristic!.write(
          utf8.encode(cmd),
          withoutResponse: true,
        );
        await Future.delayed(const Duration(milliseconds: 100));
      }
      isRunning = true;
      onStatusChanged?.call();
      senderLoop();
    }
  }

  String _powerToHex(int power) {
    if (power == 0) return "0000";
    // Exakt bewährte v1.15.1-Kodierung für Mould King GATT (7FFF vorwärts, 828F bei -2 rückwärts)
    int val = (power.abs() / 100.0 * 32767).toInt().clamp(0, 32767);
    if (power < 0) val += 0x8000;
    return val.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  @override
  void sendHardwareCommand() {}

  @override
  Future<void> senderLoop() async {
    while (isRunning && writeCharacteristic != null) {
      int getAdjustedPower(String port) {
        final cfg = config.portConfigs[port];
        final int power = getPortPower(port);

        if (cfg != null &&
            (cfg.behavior == PortBehavior.directional ||
                cfg.behavior == PortBehavior.polaritySwitch)) {
          final int target = getTargetPortPowerDouble(port).round();
          if (target == 0 && power == 0) return 0;

          // Beim Richtungswechsel ohne Zwischenstufen-Flackern direkt die bewährte
          // Mould-King-Umpolung senden: Vorwärts +maxPower (7FFF bei 100%), Rückwärts -2 (828F)
          if (target < 0) {
            return -2;
          }
          if (target > 0) {
            // Bei Richtungswechsel aus negativer Polung direkt umschalten, beim Einschalten aus 0 normal faden
            return power > 0 ? power : target;
          }
          // Abschalt-Fading auf 0
          return power < 0 ? -2 : power;
        }

        return power;
      }

      String hA = _powerToHex(getAdjustedPower('A'));
      String hB = _powerToHex(getAdjustedPower('B'));
      String hC = _powerToHex(getAdjustedPower('C'));
      String hD = _powerToHex(getAdjustedPower('D'));

      bool is6PortHub =
          config.portConfigs.containsKey('E') ||
          config.portConfigs.containsKey('F') ||
          config.portSettings.containsKey('E') ||
          config.portSettings.containsKey('F');
      String cmdStr;

      if (is6PortHub) {
        String hE = _powerToHex(getAdjustedPower('E'));
        String hF = _powerToHex(getAdjustedPower('F'));
        cmdStr = "T1440$hA$hB$hC$hD$hE${hF}W";
      } else {
        // Die exakte 25-Zeichen-Struktur für deinen 4-Port Hub
        cmdStr = "T1440$hA$hB${hC}000${hD}W";
      }

      if (cmdStr != _lastLoggedCmd) {
        _lastLoggedCmd = cmdStr;
        debugPrint("[MouldKing GATT] TX: $cmdStr");
      }

      try {
        await writeCharacteristic!.write([0x01], withoutResponse: true);
        await writeCharacteristic!.write(
          utf8.encode(cmdStr),
          withoutResponse: true,
        );
      } catch (e) {
        break;
      }

      await Future.delayed(const Duration(milliseconds: 100));
    }
  }
}
