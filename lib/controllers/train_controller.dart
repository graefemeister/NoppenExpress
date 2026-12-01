import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter/material.dart';
import '../models/pfx_action.dart';
import '../models/port_config.dart';
import '../models/train_color.dart';

export '../models/port_config.dart';
export '../models/train_color.dart';

// --- 0. GEKOPPELTE EINHEIT (DOPPELTRAKTION) ---
class CoupledUnit {
  final String locoId;
  final bool isReversed; // true = Rücken an Rücken (Fahrtrichtung umkehren)
  int trim; // Trimmung in Prozent (-50 bis +50, Standard 0)

  CoupledUnit({
    required this.locoId,
    this.isReversed = false,
    this.trim = 0,
  });

  Map<String, dynamic> toMap() => {
    'locoId': locoId,
    'isReversed': isReversed,
    'trim': trim,
  };

  factory CoupledUnit.fromMap(Map<String, dynamic> map) => CoupledUnit(
    locoId: map['locoId'] as String,
    isReversed: map['isReversed'] as bool? ?? false,
    trim: (map['trim'] as num?)?.toInt() ?? 0,
  );
}

// --- 1. DIE DATENSTRUKTUR ---
class TrainConfig {
  final String id;
  String mac;
  String protocol;
  int? channel;
  String name;
  String notes;
  Map<int, double> gears;
  int rampStep;
  int rampStep2;
  int brakeStep;
  int brakeStep2;
  int vMin;
  int vMax;
  Map<String, String> portSettings;
  Map<String, int> portMaxPower;
  Map<String, PortConfig> portConfigs;
  int lightFadeMs;
  int deltaStep;
  int rampDelay;
  int rampDelay2;
  bool isManualMode;
  bool useRampingProfile2;
  String imagePath;
  int? trainColor; // LWP3 LED-Farbcode (1..10), null = Automatisch
  int buWizzPowerMode;
  int lowBatteryCutoff;
  List<PFxAction> pfxActions = [];
  List<CoupledUnit> coupledUnits = [];

  TrainConfig({
    required this.id,
    required this.name,
    required this.mac,
    required this.protocol,
    this.channel = 1,
    this.imagePath = "",
    this.trainColor,
    this.notes = "",
    this.gears = const {0: 0, 1: 25, 2: 50, 3: 75, 4: 100},
    this.rampStep = 2,
    this.rampStep2 = 1,
    this.brakeStep = 3,
    this.brakeStep2 = 1,
    this.vMin = 25,
    this.vMax = 100,
    Map<String, String>? portSettings,
    Map<String, int>? portMaxPower,
    Map<String, PortConfig>? portConfigs,
    this.lightFadeMs = 300,
    this.deltaStep = 10,
    this.rampDelay = 100,
    this.rampDelay2 = 250,
    this.isManualMode = false,
    this.useRampingProfile2 = false,
    this.buWizzPowerMode = 2, // Standard-Fallback ist immer Normal (2)
    int? lowBatteryCutoff,
    List<PFxAction>? pfxActions, // Optional im Konstruktor
    List<CoupledUnit>? coupledUnits,
  }) : pfxActions = pfxActions ?? [],
       coupledUnits = coupledUnits ?? [],
       lowBatteryCutoff = lowBatteryCutoff ?? (protocol.toLowerCase() == 'lego_hub' ? 0 : 10),
       portSettings = portSettings != null
           ? Map<String, String>.from(portSettings)
           : {'A': 'motor', 'B': 'light_dir'},
       portMaxPower = portMaxPower != null ? Map<String, int>.from(portMaxPower) : {},
       portConfigs = portConfigs != null
           ? Map<String, PortConfig>.from(portConfigs)
           : _migrateLegacyPortSettings(
               portSettings ?? const {'A': 'motor', 'B': 'light_dir'},
               legacyMaxPower: portMaxPower ?? const {},
               legacyFadeMs: 0,
             );

  static Map<String, PortConfig> _migrateLegacyPortSettings(
    Map<String, String> legacyPorts, {
    bool legacyInverted = false,
    Map<String, int> legacyMaxPower = const {},
    int? legacyFadeMs,
  }) {
    final Map<String, PortConfig> result = {};
    legacyPorts.forEach((port, role) {
      final cfg = PortConfig.fromLegacyRole(
        role,
        legacyInverted: legacyInverted,
        legacyMaxPower: legacyMaxPower[port],
        legacyFadeMs: legacyFadeMs,
      );
      if (cfg != null) {
        result[port] = cfg;
      }
    });
    return result;
  }

  /// Synchronisiert abwärtskompatible Legacy-Felder aus portConfigs.
  void syncLegacyPortFieldsFromConfigs() {
    final Map<String, String> nextSettings = {};
    final Map<String, int> nextMaxPower = {};
    portConfigs.forEach((port, cfg) {
      nextSettings[port] = cfg.toLegacyRole();
      if (cfg.behavior != PortBehavior.motor) {
        nextMaxPower[port] = cfg.maxPower.clamp(1, 100);
      }
    });
    portSettings = nextSettings;
    portMaxPower = nextMaxPower;
  }

  bool get supportsBatteryTelemetry {
    final p = protocol.toLowerCase();
    return p == 'lego_hub' ||
        p.contains('buwizz') ||
        p == 'circuit_cube' ||
        p == 'sbrick';
  }

  Map<String, dynamic> toMap() {
    syncLegacyPortFieldsFromConfigs();
    return {
      'id': id,
      'name': name,
      'mac': mac,
      'protocol': protocol,
      'channel': channel,
      'imagePath': imagePath,
      'trainColor': trainColor,
      'notes': notes,
      'gears': gears.map((k, v) => MapEntry(k.toString(), v)),
      'rampStep': rampStep,
      'rampStep2': rampStep2,
      'brakeStep': brakeStep,
      'brakeStep2': brakeStep2,
      'vMin': vMin,
      'vMax': vMax,
      'portSettings': portSettings,
      'portMaxPower': portMaxPower,
      'portConfigs': portConfigs.map((k, v) => MapEntry(k, v.toJson())),
      'lightFadeMs': lightFadeMs,
      'deltaStep': deltaStep,
      'rampDelay': rampDelay,
      'rampDelay2': rampDelay2,
      'useRampingProfile2': useRampingProfile2,
      'isManualMode': isManualMode,
      'buWizzPowerMode': buWizzPowerMode,
      'lowBatteryCutoff': lowBatteryCutoff,
      'pfxActions': pfxActions.map((action) => action.toJson()).toList(),
      'coupledUnits': coupledUnits.map((unit) => unit.toMap()).toList(),
    };
  }

  factory TrainConfig.fromMap(Map<String, dynamic> map) {
    // Lade alte Port-Settings oder setze Standard
    Map<String, String> loadedPorts = Map<String, String>.from(
      map['portSettings'] ?? {'A': 'motor', 'B': 'light_dir'},
    );

    // MIGRATION: Falls die alte Config "inverted: true" hatte
    bool oldInverted = map['inverted'] ?? false;
    if (oldInverted) {
      loadedPorts.forEach((key, value) {
        if (value == 'motor') loadedPorts[key] = 'motor_inv';
      });
    }

    // PFx Aktionen aus der Map wiederherstellen
    List<PFxAction> loadedActions = [];
    if (map['pfxActions'] != null) {
      loadedActions = (map['pfxActions'] as List)
          .map((item) => PFxAction.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }

    // Gekoppelte Einheiten (Doppeltraktion) wiederherstellen
    List<CoupledUnit> loadedCoupledUnits = [];
    if (map['coupledUnits'] != null) {
      loadedCoupledUnits = (map['coupledUnits'] as List)
          .map((item) => CoupledUnit.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    }

    // Port-Max-Power (Helligkeitsbegrenzung pro Port) wiederherstellen
    Map<String, int> loadedMaxPower = {};
    if (map['portMaxPower'] != null) {
      loadedMaxPower = Map<String, int>.from(
        (map['portMaxPower'] as Map).map(
          (k, v) => MapEntry(k.toString(), (v as num).toInt().clamp(1, 100)),
        ),
      );
    }

    // NEUES PORT-CONFIG-MODELL laden oder verlustfrei aus Legacy-Daten migrieren
    Map<String, PortConfig> loadedPortConfigs = {};
    if (map['portConfigs'] != null && map['portConfigs'] is Map) {
      (map['portConfigs'] as Map).forEach((k, v) {
        if (v is Map) {
          loadedPortConfigs[k.toString()] = PortConfig.fromJson(
            Map<String, dynamic>.from(v),
          );
        }
      });
    } else {
      final int legacyFadeMs = map.containsKey('lightFadeMs')
          ? ((map['lightFadeMs'] as num?)?.toInt() ?? 0).clamp(0, 2000)
          : 0;
      loadedPortConfigs = _migrateLegacyPortSettings(
        loadedPorts,
        legacyInverted: oldInverted,
        legacyMaxPower: loadedMaxPower,
        legacyFadeMs: legacyFadeMs,
      );
    }

    return TrainConfig(
      id: map['id'],
      name: map['name'],
      mac: map['mac'],
      protocol: map['protocol'],
      channel: map['channel'],
      imagePath: map['imagePath'] ?? "",
      trainColor: TrainLedColors.sanitize(map['trainColor']),
      notes: map['notes'] ?? "",
      gears: (map['gears'] as Map).map(
        (k, v) => MapEntry(int.parse(k), v.toDouble()),
      ),
      rampStep: ((map['rampStep'] as num?)?.toInt() ?? 1).clamp(1, 25),
      rampStep2: ((map['rampStep2'] as num?)?.toInt() ?? 1).clamp(1, 25),
      brakeStep: ((map['brakeStep'] as num?)?.toInt() ?? 3).clamp(1, 25),
      brakeStep2: ((map['brakeStep2'] as num?)?.toInt() ?? 1).clamp(1, 25),
      vMin: map['vMin'] ?? 25,
      vMax: map['vMax'] ?? 100,
      portSettings: loadedPorts, // Migrierte Ports übergeben
      portMaxPower: loadedMaxPower,
      portConfigs: loadedPortConfigs,
      lightFadeMs: ((map['lightFadeMs'] as num?)?.toInt() ?? 300).clamp(0, 2000),
      deltaStep: map['deltaStep'] ?? 10,
      rampDelay: map['rampDelay'] ?? 100,
      rampDelay2: map['rampDelay2'] ?? 250,
      useRampingProfile2: map['useRampingProfile2'] ?? false,
      isManualMode: map['isManualMode'] ?? false,
      buWizzPowerMode: map['buWizzPowerMode'] ?? 2, // NEW: Retrieve from map
      lowBatteryCutoff: map.containsKey('lowBatteryCutoff')
          ? ((map['lowBatteryCutoff'] as num?)?.toInt() ?? 0).clamp(0, 50)
          : (map['protocol']?.toString().toLowerCase() == 'lego_hub' ? 0 : 10),
      pfxActions: loadedActions,
      coupledUnits: loadedCoupledUnits,
    );
  }
}

// --- 1b. MULTI-HUB-GRUPPIERUNG FÜR DIE DYNAMISCHE ACTION BAR ---
class PortActionTarget {
  final TrainController controller;
  final String portKey;
  final PortConfig portConfig;

  const PortActionTarget({
    required this.controller,
    required this.portKey,
    required this.portConfig,
  });
}

class PortActionGroup {
  final PortBehavior behavior;
  final String displayName;
  final String iconKey;
  final List<PortActionTarget> targets;

  const PortActionGroup({
    required this.behavior,
    required this.displayName,
    required this.iconKey,
    required this.targets,
  });

  bool get isEnabled => targets.any((t) => t.controller.isRunning);
}

// --- 2. DIE ZENTRALE BASISKLASSE ---
abstract class TrainController {
  static const int fadeTickIntervalMs = 30;

  TrainConfig config;
  bool isRunning = false;

  bool get useRampingProfile2 => config.useRampingProfile2;
  String get name => config.name;
  String get mac => config.mac;
  int get channel => config.channel ?? 1;
  String get imagePath => config.imagePath;
  int? get trainColor => config.trainColor;

  double currentSpeed = 0.0;
  double targetSpeed = 0.0;
  Timer? _centralRampingTimer;

  bool lastDirForward = true;

  // NEUE STATE VARIABLEN FÜR FREIE PORTS (inkl. Legacy-Kompatibilität)
  bool isLightOn = false;
  final Map<String, bool> _portLightState = {};
  final Map<String, double> _portLightBrightness = {};
  Timer? _lightFadeTimer;
  bool isDoorActive = false;
  bool isSmokeOn = false;
  bool nextDoorDirectionForward = true;

  // MODULARE PORT-STATE & FADING-ENGINE (interne Berechnung als double -100.0..+100.0)
  final Map<String, double> _currentPortPower = {};
  final Map<String, double> _targetPortPower = {};
  final Map<String, bool> _togglePortStates = {};
  final Map<String, bool> _momentaryPortStates = {};
  final Map<String, bool> _directionalPortEnabled = {};
  final Map<String, int> _polarityPortStates = {};
  final Map<String, Timer> _momentaryAutoOffTimers = {};

  // TELEMETRIE: AKKUSTAND (0-100%, null wenn nicht unterstützt)
  int? _batteryLevel;
  int? get batteryLevel => _batteryLevel;
  set batteryLevel(int? value) {
    if (_batteryLevel != value) {
      _batteryLevel = value;
      checkBatteryCutoff();
      consistMaster?.checkBatteryCutoff();
    }
  }

  bool _hasTriggeredLowBatteryCutoff = false;
  void Function(String locoName, int batteryLevel)? onLowBatteryWarning;
  TrainController? consistMaster;

  void checkBatteryCutoff() {
    final level = effectiveBatteryLevel;
    if (level == null || config.lowBatteryCutoff <= 0) return;

    if (level <= config.lowBatteryCutoff) {
      if (!_hasTriggeredLowBatteryCutoff) {
        if (currentSpeed != 0 || targetSpeed != 0) {
          _hasTriggeredLowBatteryCutoff = true;
          debugPrint("[Akkuschutz] Schwellwert (${config.lowBatteryCutoff}%) erreicht für ${config.name} (Ist: $level%). Ramping auf 0!");
          setTargetSpeed(0);
          onLowBatteryWarning?.call(name, level);
        }
      }
    } else {
      _hasTriggeredLowBatteryCutoff = false;
    }
  }

  int? get effectiveBatteryLevel {
    if (!isRunning) return null;
    int? minBattery = batteryLevel;
    if (isConsistMaster) {
      for (final slave in coupledControllers) {
        if (slave.isRunning && slave.batteryLevel != null) {
          if (minBattery == null || slave.batteryLevel! < minBattery) {
            minBattery = slave.batteryLevel;
          }
        }
      }
    }
    return minBattery;
  }

  // --- GEKOPPELTE EINHEITEN (DOPPELTRAKTION) ---
  List<TrainController> _coupledControllers = [];
  List<TrainController> get coupledControllers => _coupledControllers;
  set coupledControllers(List<TrainController> list) {
    _coupledControllers = list;
    for (final s in list) {
      s.consistMaster = this;
    }
  }
  bool get isConsistMaster => config.coupledUnits.isNotEmpty;

  BluetoothDevice? device;
  BluetoothCharacteristic? writeCharacteristic;
  VoidCallback? onStatusChanged;
  VoidCallback? onConnectionLost;

  StreamSubscription<BluetoothConnectionState>? connectionSubscription;
  bool _isIntentionalDisconnect = false;

  /// Registriert genau einen BLE-Verbindungs-Listener und ersetzt etwaige alte Subscriptions.
  /// Verhindert gestapelte Listener bei Reconnects sowie Fehlalarme beim absichtlichen Trennen.
  void attachConnectionStateListener(
    BluetoothDevice dev, {
    VoidCallback? onDisconnected,
  }) {
    connectionSubscription?.cancel();
    _isIntentionalDisconnect = false;
    connectionSubscription = dev.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected &&
          isRunning &&
          !_isIntentionalDisconnect) {
        onDisconnected?.call();
        handleUnexpectedDisconnect();
      }
    });
  }

  /// Zentrale Behandlung eines echten, unerwarteten Verbindungsabbruchs (Übergang true -> false).
  void handleUnexpectedDisconnect() {
    if (!isRunning || _isIntentionalDisconnect) return;
    isRunning = false;
    _centralRampingTimer?.cancel();
    _resetAllPortPowersImmediately(resetDirectionalEnabled: true);
    batteryLevel = null;
    currentSpeed = 0.0;
    targetSpeed = 0.0;
    onStatusChanged?.call();
    onConnectionLost?.call();
  }

  TrainController(this.config);

  void updateConfig(TrainConfig newConfig) {
    if (config.id != newConfig.id) {
      debugPrint("Warnung: Config-Update für eine andere Lok-ID!");
    }
    config = newConfig;

    // Nicht mehr konfigurierte Ports aufräumen und bestehende Ports an neue Limits/Polarität anpassen
    final validPorts = config.portConfigs.keys.toSet();
    for (final oldPort in _currentPortPower.keys.toList()) {
      if (!validPorts.contains(oldPort)) {
        _momentaryAutoOffTimers.remove(oldPort)?.cancel();
        _currentPortPower[oldPort] = 0.0;
        _targetPortPower[oldPort] = 0.0;
        _togglePortStates.remove(oldPort);
        _momentaryPortStates.remove(oldPort);
        _directionalPortEnabled.remove(oldPort);
        _polarityPortStates.remove(oldPort);
      }
    }

    config.portConfigs.forEach((port, cfg) {
      final double maxP = cfg.maxPower.clamp(1, 100).toDouble();
      switch (cfg.behavior) {
        case PortBehavior.motor:
          _momentaryAutoOffTimers.remove(port)?.cancel();
          _currentPortPower[port] = 0.0;
          _targetPortPower[port] = 0.0;
          break;
        case PortBehavior.toggle:
          final bool on = _togglePortStates[port] ?? false;
          final double target = on ? (cfg.inverted ? -maxP : maxP) : 0.0;
          _targetPortPower[port] = target;
          if (cfg.fadeDurationMs <= 0) {
            _currentPortPower[port] = target;
          }
          break;
        case PortBehavior.momentary:
          final bool active = _momentaryPortStates[port] ?? false;
          final double target = active ? (cfg.inverted ? -maxP : maxP) : 0.0;
          _targetPortPower[port] = target;
          _currentPortPower[port] = target;
          break;
        case PortBehavior.directional:
          // Wird unten über _updateDirectionalPorts() aktualisiert
          break;
        case PortBehavior.polaritySwitch:
          final int dir = (_polarityPortStates[port] ?? 0).clamp(-1, 1);
          final int effectiveDir = cfg.inverted ? -dir : dir;
          final double target = effectiveDir * maxP;
          _targetPortPower[port] = target;
          _currentPortPower[port] = target;
          break;
      }
    });

    _updateDirectionalPorts();
    if (isRunning) {
      sendHardwareCommand();
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  // --- PORT-STATE GETTER ---

  double getCurrentPortPowerDouble(String port) => _currentPortPower[port] ?? 0.0;
  double getTargetPortPowerDouble(String port) => _targetPortPower[port] ?? 0.0;

  bool isTogglePortActive(String port) => _togglePortStates[port] ?? false;
  bool isMomentaryPortActive(String port) => _momentaryPortStates[port] ?? false;
  bool isDirectionalPortEnabled(String port) => _directionalPortEnabled[port] ?? true;
  int getPolarityPortState(String port) => _polarityPortStates[port] ?? 0;

  bool isPortLightOn(String port) {
    final cfg = config.portConfigs[port];
    if (cfg != null) {
      if (cfg.behavior == PortBehavior.toggle) return isTogglePortActive(port);
      if (cfg.behavior == PortBehavior.directional) return isDirectionalPortEnabled(port);
    }
    return _portLightState[port] ?? isLightOn;
  }

  /// Berechnet einen einzelnen Fading-Tick für alle toggle/directional Ports mit double-Präzision.
  /// Gibt true zurück, wenn alle Ports ihren Zielwert erreicht haben.
  bool stepFadeTick([int tickIntervalMs = fadeTickIntervalMs]) {
    bool allReached = true;

    for (final entry in config.portConfigs.entries) {
      final port = entry.key;
      final portCfg = entry.value;

      if (portCfg.behavior != PortBehavior.toggle &&
          portCfg.behavior != PortBehavior.directional) {
        continue;
      }

      final double target = _targetPortPower[port] ?? 0.0;
      double current = _currentPortPower[port] ?? 0.0;

      if (portCfg.fadeDurationMs <= 0) {
        current = target;
      } else {
        final double rawTicks = portCfg.fadeDurationMs / tickIntervalMs;
        final double ticks = rawTicks < 1.0 ? 1.0 : rawTicks;
        final double stepPerTick = portCfg.maxPower.clamp(1, 100) / ticks;

        if ((current - target).abs() <= stepPerTick) {
          current = target;
        } else if (current < target) {
          current = (current + stepPerTick).clamp(-100.0, 100.0);
          allReached = false;
        } else {
          current = (current - stepPerTick).clamp(-100.0, 100.0);
          allReached = false;
        }
      }

      _currentPortPower[port] = current;
      final double maxP = portCfg.maxPower.clamp(1, 100).toDouble();
      _portLightBrightness[port] = (current.abs() / maxP).clamp(0.0, 1.0);
    }

    return allReached;
  }

  void _startLightFading() {
    bool needsTimer = false;

    for (final entry in config.portConfigs.entries) {
      final port = entry.key;
      final portCfg = entry.value;
      if (portCfg.behavior != PortBehavior.toggle &&
          portCfg.behavior != PortBehavior.directional) {
        continue;
      }

      final double target = _targetPortPower[port] ?? 0.0;
      final double current = _currentPortPower[port] ?? 0.0;

      if (portCfg.fadeDurationMs <= 0) {
        _currentPortPower[port] = target;
        final double maxP = portCfg.maxPower.clamp(1, 100).toDouble();
        _portLightBrightness[port] = (target.abs() / maxP).clamp(0.0, 1.0);
      } else if ((current - target).abs() > 0.0001) {
        needsTimer = true;
      }
    }

    if (!needsTimer) {
      _lightFadeTimer?.cancel();
      _lightFadeTimer = null;
      sendHardwareCommand();
      if (onStatusChanged != null) onStatusChanged!();
      return;
    }

    if (_lightFadeTimer != null && _lightFadeTimer!.isActive) {
      return;
    }

    _lightFadeTimer = Timer.periodic(
      const Duration(milliseconds: fadeTickIntervalMs),
      (timer) {
        final bool allReached = stepFadeTick(fadeTickIntervalMs);
        sendHardwareCommand();
        if (onStatusChanged != null) onStatusChanged!();

        if (allReached) {
          timer.cancel();
          _lightFadeTimer = null;
        }
      },
    );
  }

  /// Aktualisiert alle richtungsabhängigen Ports anhand der aktuellen Fahrtrichtung.
  /// +maxPower bei Vorwärts, -maxPower bei Rückwärts; bei Stopp je nach `keepOnAtStop`
  /// entweder letzte Fahrtrichtung beibehalten oder 0 %.
  void _updateDirectionalPorts() {
    int movingDirSign = 0;
    if (targetSpeed > 0) {
      movingDirSign = 1;
    } else if (targetSpeed < 0) {
      movingDirSign = -1;
    } else if (currentSpeed > 0) {
      movingDirSign = 1;
    } else if (currentSpeed < 0) {
      movingDirSign = -1;
    }

    final int standbyDirSign = lastDirForward ? 1 : -1;

    bool hasDirectionalPort = false;
    for (final entry in config.portConfigs.entries) {
      final port = entry.key;
      final cfg = entry.value;
      if (cfg.behavior != PortBehavior.directional) continue;

      hasDirectionalPort = true;
      final bool enabled = _directionalPortEnabled[port] ?? true;
      final double maxP = cfg.maxPower.clamp(1, 100).toDouble();
      final int dirSign = movingDirSign != 0
          ? movingDirSign
          : (cfg.keepOnAtStop ? standbyDirSign : 0);
      final int effectiveSign = enabled ? (cfg.inverted ? -dirSign : dirSign) : 0;
      final double target = effectiveSign * maxP;

      _targetPortPower[port] = target;
      if (cfg.fadeDurationMs <= 0) {
        _currentPortPower[port] = target;
      }
    }

    if (hasDirectionalPort) {
      _startLightFading();
    }
  }

  /// Synchronisiert richtungsabhängige Ports (z. B. direkt nach dem Verbinden).
  void syncDirectionalPorts() {
    if (!isRunning) return;
    _updateDirectionalPorts();
  }

  /// Setzt die Fahrtrichtung im Stillstand und aktualisiert richtungsabhängige Ports
  /// (inkl. gekoppelter Slaves in Doppeltraktion).
  void setDirection(bool forward) {
    lastDirForward = forward;
    if (isRunning) {
      _updateDirectionalPorts();
    }
    for (final unit in config.coupledUnits) {
      for (final slave in coupledControllers) {
        if (slave.config.id == unit.locoId) {
          slave.setDirection(unit.isReversed ? !forward : forward);
        }
      }
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  // --- MODULARE PORT-STEUERUNG (5 PRESETS) ---

  void setTogglePort(String port, bool isOn) {
    final cfg = config.portConfigs[port];
    if (cfg == null || cfg.behavior != PortBehavior.toggle) return;

    _togglePortStates[port] = isOn;
    _portLightState[port] = isOn;
    isLightOn = _togglePortStates.values.any((on) => on);

    final double maxP = cfg.maxPower.clamp(1, 100).toDouble();
    final double target = isOn ? (cfg.inverted ? -maxP : maxP) : 0.0;
    _targetPortPower[port] = target;
    if (cfg.fadeDurationMs <= 0) {
      _currentPortPower[port] = target;
    }

    _startLightFading();
    if (onStatusChanged != null) onStatusChanged!();
  }

  void togglePort(String port, [bool? explicitState]) {
    setTogglePort(port, explicitState ?? !isTogglePortActive(port));
  }

  void activateMomentaryPort(String port) {
    final cfg = config.portConfigs[port];
    if (cfg == null || cfg.behavior != PortBehavior.momentary) return;

    _momentaryAutoOffTimers.remove(port)?.cancel();
    _momentaryPortStates[port] = true;

    final double maxP = cfg.maxPower.clamp(1, 100).toDouble();
    final double target = cfg.inverted ? -maxP : maxP;
    _targetPortPower[port] = target;
    _currentPortPower[port] = target; // Kein Fading bei momentary

    sendHardwareCommand();
    if (onStatusChanged != null) onStatusChanged!();

    final int? autoOff = cfg.autoOffMs;
    if (autoOff != null && autoOff > 0) {
      _momentaryAutoOffTimers[port] = Timer(
        Duration(milliseconds: autoOff),
        () => deactivateMomentaryPort(port),
      );
    }
  }

  void deactivateMomentaryPort(String port) {
    _momentaryAutoOffTimers.remove(port)?.cancel();
    final bool wasActive = _momentaryPortStates[port] ?? false;
    final bool hadPower = (_currentPortPower[port] ?? 0.0) != 0.0;
    _momentaryPortStates[port] = false;
    _targetPortPower[port] = 0.0;
    _currentPortPower[port] = 0.0; // Sofort 0 %

    if (wasActive || hadPower) {
      sendHardwareCommand();
      if (onStatusChanged != null) onStatusChanged!();
    }
  }

  void setDirectionalPortEnabled(String port, bool enabled) {
    final cfg = config.portConfigs[port];
    if (cfg == null || cfg.behavior != PortBehavior.directional) return;

    _directionalPortEnabled[port] = enabled;
    _updateDirectionalPorts();
    if (onStatusChanged != null) onStatusChanged!();
  }

  void setPolarityPort(String port, int direction) {
    final cfg = config.portConfigs[port];
    if (cfg == null || cfg.behavior != PortBehavior.polaritySwitch) return;

    final int clamped = direction.clamp(-1, 1);
    _polarityPortStates[port] = clamped;

    final int effectiveDir = cfg.inverted ? -clamped : clamped;
    final double target = effectiveDir * cfg.maxPower.clamp(1, 100).toDouble();
    _targetPortPower[port] = target;
    _currentPortPower[port] = target; // Kein Fading bei polaritySwitch

    sendHardwareCommand();
    if (onStatusChanged != null) onStatusChanged!();
  }

  /// Zentrale Leistungsabfrage pro Port (-100 bis +100).
  /// Rundet das interne double-Fading erst unmittelbar vor dem Protokoll-Versand auf int.
  int getPortPower(String port) {
    final cfg = config.portConfigs[port];
    if (cfg == null) {
      return 0;
    }

    switch (cfg.behavior) {
      case PortBehavior.motor:
        final double raw = cfg.inverted ? -currentSpeed : currentSpeed;
        return raw.round().clamp(-100, 100);
      case PortBehavior.toggle:
      case PortBehavior.momentary:
      case PortBehavior.directional:
      case PortBehavior.polaritySwitch:
        final double power = _currentPortPower[port] ?? 0.0;
        return power.round().clamp(-100, 100);
    }
  }

  /// Erzeugt die gruppierten Aktions-Buttons über diesen Hub und alle gekoppelten Hubs im Verbund.
  /// Ports auf verschiedenen Hubs mit gleichem PortBehavior und identischem customName (case-insensitive getrimmt)
  /// werden zu einer gemeinsamen Gruppe zusammengefasst.
  List<PortActionGroup> buildPortActionGroups() {
    final List<TrainController> allHubs = [this, ...coupledControllers];
    final List<PortActionGroup> groups = [];
    final Map<String, PortActionGroup> groupedByKey = {};

    for (final hub in allHubs) {
      final nonMotorEntries = hub.config.portConfigs.entries
          .where((e) => e.value.behavior != PortBehavior.motor)
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));

      // Zähle Duplikate auf demselben Hub, damit mehrere Ports eines Hubs mit identischem Default-Namen erreichbar bleiben
      final Map<String, int> sameHubCounts = {};
      for (final entry in nonMotorEntries) {
        final cfg = entry.value;
        final String localKey = '${cfg.behavior.name}::${cfg.normalizedName}';
        sameHubCounts[localKey] = (sameHubCounts[localKey] ?? 0) + 1;
      }

      for (final entry in nonMotorEntries) {
        final String portKey = entry.key;
        final PortConfig cfg = entry.value;
        final String normName = cfg.normalizedName;
        final String localKey = '${cfg.behavior.name}::$normName';
        final bool duplicateOnSameHub = (sameHubCounts[localKey] ?? 0) > 1;

        final target = PortActionTarget(
          controller: hub,
          portKey: portKey,
          portConfig: cfg,
        );

        // Multi-Hub-Gruppierung: nur über verschiedene Hubs bei nicht-leerem, eindeutigem customName
        final bool canGroupAcrossHubs = normName.isNotEmpty && !duplicateOnSameHub;
        final String groupKey = canGroupAcrossHubs
            ? '${cfg.behavior.name}::$normName'
            : '${hub.config.id}::$portKey';

        final existing = groupedByKey[groupKey];
        if (existing != null &&
            !existing.targets.any((t) => t.controller.config.id == hub.config.id)) {
          existing.targets.add(target);
        } else {
          final String label = duplicateOnSameHub
              ? '${cfg.displayName} ($portKey)'
              : cfg.displayName;
          final newGroup = PortActionGroup(
            behavior: cfg.behavior,
            displayName: label,
            iconKey: cfg.iconKey,
            targets: [target],
          );
          groups.add(newGroup);
          if (canGroupAcrossHubs && existing == null) {
            groupedByKey[groupKey] = newGroup;
          }
        }
      }
    }

    return groups;
  }

  // HILFSFUNKTION FÜR HARDWARE-CONTROLLER (Legacy-kompatibel)
  int getPowerForRole(String role, [String? port]) {
    if (port != null && config.portConfigs.containsKey(port)) {
      return getPortPower(port);
    }

    final bool activeLight = port != null ? isPortLightOn(port) : isLightOn;
    final int configuredMax = (port != null ? config.portMaxPower[port] : null) ?? 100;
    final double fadeFactor = port != null
        ? (_portLightBrightness[port] ?? (activeLight ? 1.0 : 0.0))
        : (activeLight ? 1.0 : 0.0);
    final int effectivePower = (configuredMax * fadeFactor).round();

    switch (role) {
      case 'motor':
        return currentSpeed.round();
      case 'motor_inv':
        return -currentSpeed.round();
      case 'light_static':
        return effectivePower;
      case 'light_static_inv':
        return -effectivePower;
      case 'light_dir':
        return lastDirForward ? effectivePower : -effectivePower;
      case 'light_dir_inv':
        return lastDirForward ? -effectivePower : effectivePower;
      case 'door':
        return isDoorActive ? (nextDoorDirectionForward ? 100 : -100) : 0;
      case 'smoke':
        return isSmokeOn ? 100 : 0;
      case 'none':
      default:
        return 0;
    }
  }

  void togglePortLight(String port, [bool? explicitState]) {
    final cfg = config.portConfigs[port];
    if (cfg != null) {
      if (cfg.behavior == PortBehavior.toggle) {
        togglePort(port, explicitState);
        return;
      } else if (cfg.behavior == PortBehavior.directional) {
        final next = explicitState ?? !isDirectionalPortEnabled(port);
        setDirectionalPortEnabled(port, next);
        return;
      }
    }

    final bool current = isPortLightOn(port);
    final bool next = explicitState ?? !current;
    _portLightState[port] = next;
    isLightOn = _portLightState.values.any((on) => on);
    _startLightFading();
    for (var slave in coupledControllers) {
      if (slave.config.portSettings.containsKey(port)) {
        slave.togglePortLight(port, next);
      } else {
        final slaveLightPorts = slave.config.portSettings.entries
            .where((e) => e.value.contains('light'))
            .toList();
        if (slaveLightPorts.length == 1) {
          slave.togglePortLight(slaveLightPorts.first.key, next);
        }
      }
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void toggleLight([bool? explicitState]) {
    isLightOn = explicitState ?? !isLightOn;
    config.portConfigs.forEach((port, cfg) {
      if (cfg.behavior == PortBehavior.toggle) {
        setTogglePort(port, isLightOn);
      }
    });
    config.portSettings.forEach((port, role) {
      if (role.contains('light')) {
        _portLightState[port] = isLightOn;
      }
    });
    _startLightFading();
    for (var slave in coupledControllers) {
      slave.toggleLight(isLightOn);
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void toggleDoor() {
    isDoorActive = !isDoorActive;
    if (!isDoorActive) {
      nextDoorDirectionForward = !nextDoorDirectionForward;
    }
    sendHardwareCommand();
    for (var slave in coupledControllers) {
      slave.isDoorActive = isDoorActive;
      slave.sendHardwareCommand();
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void toggleSmoke() {
    isSmokeOn = !isSmokeOn;
    sendHardwareCommand();
    for (var slave in coupledControllers) {
      slave.isSmokeOn = isSmokeOn;
      slave.sendHardwareCommand();
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void setSmoke(bool isOn) {
    isSmokeOn = isOn;
    sendHardwareCommand();
    for (var slave in coupledControllers) {
      slave.isSmokeOn = isOn;
      slave.sendHardwareCommand();
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void setGear(int gear, {bool forward = true}) {
    if (config.gears.containsKey(gear)) {
      double speed = config.gears[gear]!;
      _setTargetAndRamp(speed, forward: forward, isManual: false);
      _delegateSpeedToSlaves(speed.toInt(), forward);
    }
  }

  void setTargetSpeed(int targetPercent, {bool forward = true}) {
    _setTargetAndRamp(
      targetPercent.toDouble(),
      forward: forward,
      isManual: true,
    );
    _delegateSpeedToSlaves(targetPercent, forward);
  }

  void reapplyConsistSpeed() {
    if (!isConsistMaster) return;
    int currentTargetAbs = targetSpeed.abs().round();
    _delegateSpeedToSlaves(currentTargetAbs, lastDirForward);
  }

  void _delegateSpeedToSlaves(int speedPercent, bool forward) {
    for (final unit in config.coupledUnits) {
      for (final slave in coupledControllers) {
        if (slave.config.id == unit.locoId && slave.isRunning) {
          bool effectiveForward = unit.isReversed ? !forward : forward;
          int trimmedSpeed = (speedPercent * (1.0 + unit.trim / 100.0)).round().clamp(0, 100);
          slave.setTargetSpeed(trimmedSpeed, forward: effectiveForward);
        }
      }
    }
  }

  // DAS ZENTRALE GEHIRN (RAMPING)
  void _setTargetAndRamp(
    double speedInput, {
    required bool forward,
    required bool isManual,
  }) {
    if (!isRunning) return;

    if (speedInput > 0) lastDirForward = forward;

    double absTarget = speedInput.abs();
    targetSpeed = forward ? absTarget : -absTarget;

    // Richtungsabhängige Ports sofort an die neue Zielrichtung anpassen
    _updateDirectionalPorts();

    double activeRampStep =
        (useRampingProfile2 ? config.rampStep2 : config.rampStep).toDouble();
    double activeBrakeStep =
        (useRampingProfile2 ? config.brakeStep2 : config.brakeStep).toDouble();
    int activeRampDelay = useRampingProfile2
        ? config.rampDelay2
        : config.rampDelay;

    double minSpeed = config.vMin.toDouble();

    if (absTarget > config.vMax) {
      absTarget = config.vMax.toDouble();
    }

    _centralRampingTimer?.cancel();

    _centralRampingTimer = Timer.periodic(
      Duration(milliseconds: activeRampDelay),
      (timer) {
        if (currentSpeed == targetSpeed) {
          timer.cancel();
          return;
        }

        bool isAccelerating = targetSpeed.abs() > currentSpeed.abs();
        double step = isAccelerating ? activeRampStep : activeBrakeStep;

        double effectiveTarget = targetSpeed;
        if (targetSpeed.abs() > 0 && targetSpeed.abs() < minSpeed) {
          effectiveTarget = (targetSpeed > 0) ? minSpeed : -minSpeed;
        }

        if (currentSpeed < effectiveTarget) {
          if (currentSpeed == 0 && effectiveTarget > 0) {
            // Falls vMin (minSpeed) 0 ist, nehmen wir direkt den ersten 'step'
            currentSpeed = (minSpeed > 0) ? minSpeed : step;
          } else {
            currentSpeed = (currentSpeed + step > effectiveTarget)
                ? effectiveTarget
                : currentSpeed + step;
          }
        } else if (currentSpeed > effectiveTarget) {
          if (currentSpeed == 0 && effectiveTarget < 0) {
            // Gleiches gilt für Rückwärtsfahrt
            currentSpeed = (minSpeed > 0) ? -minSpeed : -step;
          } else {
            currentSpeed = (currentSpeed - step < effectiveTarget)
                ? effectiveTarget
                : currentSpeed - step;
          }
        }

        if (effectiveTarget == 0 && currentSpeed.abs() < step) {
          currentSpeed = 0;
        }

        if (currentSpeed == 0 && targetSpeed == 0) {
          _updateDirectionalPorts();
        }

        sendHardwareCommand();
        if (onStatusChanged != null) onStatusChanged!();
      },
    );
  }

  void sendHardwareCommand();

  void _resetAllPortPowersImmediately({bool resetDirectionalEnabled = false}) {
    _lightFadeTimer?.cancel();
    _lightFadeTimer = null;

    for (final timer in _momentaryAutoOffTimers.values) {
      timer.cancel();
    }
    _momentaryAutoOffTimers.clear();

    final allPorts = <String>{
      ...config.portConfigs.keys,
      ..._currentPortPower.keys,
      ..._targetPortPower.keys,
    };

    for (final port in allPorts) {
      _currentPortPower[port] = 0.0;
      _targetPortPower[port] = 0.0;
      _togglePortStates[port] = false;
      _momentaryPortStates[port] = false;
      _polarityPortStates[port] = 0;
      _portLightState[port] = false;
      _portLightBrightness[port] = 0.0;
    }

    if (resetDirectionalEnabled) {
      _directionalPortEnabled.clear();
    }

    isLightOn = false;
    isDoorActive = false;
    isSmokeOn = false;
  }

  void emergencyStop() {
    targetSpeed = 0.0;
    currentSpeed = 0.0;
    _centralRampingTimer?.cancel();
    _resetAllPortPowersImmediately();
    sendHardwareCommand();
    for (var slave in coupledControllers) {
      slave.emergencyStop();
    }
    if (onStatusChanged != null) onStatusChanged!();
  }

  void setLight(String port, bool isOn) {
    togglePortLight(port, isOn);
  }

  Future<void> disconnect() async {
    _isIntentionalDisconnect = true;
    try {
      isRunning = false;
      _centralRampingTimer?.cancel();
      _resetAllPortPowersImmediately(resetDirectionalEnabled: true);
      await connectionSubscription?.cancel();
      connectionSubscription = null;
      batteryLevel = null;
      currentSpeed = 0.0;
      targetSpeed = 0.0;

      await device?.disconnect();
      onStatusChanged?.call();
    } finally {
      _isIntentionalDisconnect = false;
    }
  }

  Future<void> connectAndInitialize();
  Future<void> senderLoop();
}
