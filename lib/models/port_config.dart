import 'package:flutter/material.dart';

/// Technisches Verhalten eines physischen Hub-Ports.
enum PortBehavior {
  motor,           // Fährt über die Lok-Geschwindigkeit
  toggle,          // Rastender Ein/Aus-Schalter
  momentary,       // Taster (aktiv solange gedrückt)
  directional,     // Polarität folgt Fahrtrichtung (+ / -)
  polaritySwitch,  // Manueller 3-Wege-Umschalter (- / 0 / +)
}

/// Vordefinierte Icon-Palette für die Port-Konfiguration und Fahr-UI.
class PortIconOption {
  final String key;
  final IconData icon;
  final IconData outlinedIcon;
  final String fallbackLabel;

  const PortIconOption({
    required this.key,
    required this.icon,
    required this.outlinedIcon,
    required this.fallbackLabel,
  });
}

class PortIcons {
  static const List<PortIconOption> palette = [
    PortIconOption(
      key: 'lightbulb',
      icon: Icons.lightbulb,
      outlinedIcon: Icons.lightbulb_outline,
      fallbackLabel: 'Glühbirne',
    ),
    PortIconOption(
      key: 'headlight',
      icon: Icons.highlight,
      outlinedIcon: Icons.highlight_outlined,
      fallbackLabel: 'Scheinwerfer',
    ),
    PortIconOption(
      key: 'cabin',
      icon: Icons.window,
      outlinedIcon: Icons.window_outlined,
      fallbackLabel: 'Führerstand',
    ),
    PortIconOption(
      key: 'bolt',
      icon: Icons.bolt,
      outlinedIcon: Icons.bolt_outlined,
      fallbackLabel: 'Blitz / Kupplung',
    ),
    PortIconOption(
      key: 'smoke',
      icon: Icons.cloud,
      outlinedIcon: Icons.cloud_outlined,
      fallbackLabel: 'Wolke / Rauch',
    ),
    PortIconOption(
      key: 'swap',
      icon: Icons.swap_horiz,
      outlinedIcon: Icons.swap_horiz,
      fallbackLabel: 'Pfeile / Polwender',
    ),
    PortIconOption(
      key: 'horn',
      icon: Icons.campaign,
      outlinedIcon: Icons.campaign_outlined,
      fallbackLabel: 'Horn / Ton',
    ),
  ];

  static PortIconOption byKey(String key) {
    for (final opt in palette) {
      if (opt.key == key) return opt;
    }
    return palette.first;
  }

  static IconData iconFor(String key, {bool active = true}) {
    final opt = byKey(key);
    return active ? opt.icon : opt.outlinedIcon;
  }
}

/// Modulares Konfigurationsmodell für einen einzelnen Hub-Port.
class PortConfig {
  final PortBehavior behavior;
  final String customName;      // Bei 'motor' ignoriert / fest "Motor", sonst frei editierbar
  final String iconKey;         // Key aus vordefinierter Icon-Palette (z. B. 'lightbulb', 'headlight', 'cabin', 'bolt', 'smoke', 'swap', 'horn')
  final bool inverted;          // Dreht + und - Polarität um (für alle 5 Presets nutzbar)
  final int maxPower;           // Helligkeits-/Leistungslimit: 1 bis 100 % (Standard: 100)
  final int fadeDurationMs;     // Auf-/Abblendzeit: 0 bis 2000 ms (nur für 'toggle' und 'directional')
  final int? autoOffMs;         // Optional für 'momentary': Sicherheits-Abschaltung in ms (z. B. 3000 ms für Entkuppler, null = aus)
  final bool keepOnAtStop;      // Nur für 'directional': true = leuchtet bei Halt in letzter Richtung weiter, false = 0 % bei Stopp

  const PortConfig({
    this.behavior = PortBehavior.motor,
    this.customName = '',
    this.iconKey = 'lightbulb',
    this.inverted = false,
    this.maxPower = 100,
    this.fadeDurationMs = 0,
    this.autoOffMs,
    this.keepOnAtStop = true,
  });

  /// Sinnvolle Standard-Bezeichnung je Preset.
  static String defaultNameFor(PortBehavior behavior) {
    switch (behavior) {
      case PortBehavior.motor:
        return 'Motor';
      case PortBehavior.toggle:
        return 'Licht';
      case PortBehavior.momentary:
        return 'Entkuppler';
      case PortBehavior.directional:
        return 'Spitzensignal';
      case PortBehavior.polaritySwitch:
        return 'Umschalter';
    }
  }

  /// Sinnvolles Standard-Icon je Preset.
  static String defaultIconKeyFor(PortBehavior behavior) {
    switch (behavior) {
      case PortBehavior.motor:
        return 'bolt';
      case PortBehavior.toggle:
        return 'lightbulb';
      case PortBehavior.momentary:
        return 'bolt';
      case PortBehavior.directional:
        return 'headlight';
      case PortBehavior.polaritySwitch:
        return 'swap';
    }
  }

  /// Liste aller Preset-Standardnamen (hilft beim Erkennen, ob der Nutzer einen eigenen Namen vergeben hat).
  static const Set<String> allDefaultNames = {
    'Motor',
    'Licht',
    'Entkuppler',
    'Spitzensignal',
    'Umschalter',
    'Light',
    'Uncoupler',
    'Headlight',
    'Polarity Switch',
    '',
  };

  /// Effektiver Anzeigename (bei motor fest "Motor", sonst customName oder Preset-Default).
  String get displayName {
    if (behavior == PortBehavior.motor) return 'Motor';
    final trimmed = customName.trim();
    return trimmed.isNotEmpty ? trimmed : defaultNameFor(behavior);
  }

  /// Normalisierter Schlüsselname für Multi-Hub-Gruppierung (case-insensitive getrimmt).
  String get normalizedName => customName.trim().toLowerCase();

  /// Konvertiert ein altes String-Role-Format verlustfrei in ein PortConfig-Objekt.
  /// Gibt null zurück, wenn der Port explizit 'none' / unbelegt war.
  static PortConfig? fromLegacyRole(
    String role, {
    bool legacyInverted = false,
    int? legacyMaxPower,
    int? legacyFadeMs,
  }) {
    final normalized = role.trim().toLowerCase();
    final int safePower = (legacyMaxPower ?? 100).clamp(1, 100);
    final int safeFade = (legacyFadeMs ?? 0).clamp(0, 2000);

    switch (normalized) {
      case 'none':
      case '':
        return null;
      case 'motor':
        return PortConfig(
          behavior: PortBehavior.motor,
          inverted: legacyInverted,
        );
      case 'motor_inv':
        return const PortConfig(
          behavior: PortBehavior.motor,
          inverted: true,
        );
      case 'light':
      case 'light_static':
        return PortConfig(
          behavior: PortBehavior.toggle,
          customName: 'Licht',
          iconKey: 'lightbulb',
          inverted: false,
          maxPower: safePower,
          fadeDurationMs: safeFade,
        );
      case 'light_static_inv':
      case 'light_inv':
        return PortConfig(
          behavior: PortBehavior.toggle,
          customName: 'Licht',
          iconKey: 'lightbulb',
          inverted: true,
          maxPower: safePower,
          fadeDurationMs: safeFade,
        );
      case 'directional_light':
      case 'light_dir':
        return PortConfig(
          behavior: PortBehavior.directional,
          customName: 'Spitzensignal',
          iconKey: 'headlight',
          inverted: legacyInverted,
          maxPower: safePower,
          fadeDurationMs: safeFade,
        );
      case 'directional_light_inv':
      case 'light_dir_inv':
        return PortConfig(
          behavior: PortBehavior.directional,
          customName: 'Spitzensignal',
          iconKey: 'headlight',
          inverted: true,
          maxPower: safePower,
          fadeDurationMs: safeFade,
        );
      case 'door':
        return PortConfig(
          behavior: PortBehavior.polaritySwitch,
          customName: 'Tür',
          iconKey: 'swap',
          inverted: false,
          maxPower: safePower,
          fadeDurationMs: 0,
        );
      case 'smoke':
        return PortConfig(
          behavior: PortBehavior.toggle,
          customName: 'Dampf',
          iconKey: 'smoke',
          inverted: false,
          maxPower: safePower,
          fadeDurationMs: 0,
        );
      default:
        // Unbekannte Typen bleiben unkonfiguriert
        return null;
    }
  }

  /// Erzeugt eine Legacy-Role-Zeichenkette zur Abwärtskompatibilität.
  String toLegacyRole() {
    switch (behavior) {
      case PortBehavior.motor:
        return inverted ? 'motor_inv' : 'motor';
      case PortBehavior.toggle:
        return inverted ? 'light_static_inv' : 'light_static';
      case PortBehavior.directional:
        return inverted ? 'light_dir_inv' : 'light_dir';
      case PortBehavior.momentary:
        return 'smoke';
      case PortBehavior.polaritySwitch:
        return 'door';
    }
  }

  PortConfig copyWith({
    PortBehavior? behavior,
    String? customName,
    String? iconKey,
    bool? inverted,
    int? maxPower,
    int? fadeDurationMs,
    int? autoOffMs,
    bool clearAutoOffMs = false,
    bool? keepOnAtStop,
  }) {
    final nextBehavior = behavior ?? this.behavior;
    return PortConfig(
      behavior: nextBehavior,
      customName: customName ?? this.customName,
      iconKey: iconKey ?? this.iconKey,
      inverted: inverted ?? this.inverted,
      maxPower: (maxPower ?? this.maxPower).clamp(1, 100),
      fadeDurationMs: (fadeDurationMs ?? this.fadeDurationMs).clamp(0, 2000),
      autoOffMs: clearAutoOffMs ? null : (autoOffMs ?? this.autoOffMs),
      keepOnAtStop: keepOnAtStop ?? this.keepOnAtStop,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'behavior': behavior.name,
      'customName': behavior == PortBehavior.motor ? '' : customName,
      'iconKey': iconKey,
      'inverted': inverted,
      'maxPower': maxPower.clamp(1, 100),
      'fadeDurationMs':
          (behavior == PortBehavior.toggle || behavior == PortBehavior.directional)
              ? fadeDurationMs.clamp(0, 2000)
              : 0,
      'autoOffMs': behavior == PortBehavior.momentary ? autoOffMs : null,
      'keepOnAtStop': behavior == PortBehavior.directional ? keepOnAtStop : true,
    };
  }

  factory PortConfig.fromJson(Map<String, dynamic> json) {
    final String behaviorStr = (json['behavior'] as String? ?? 'motor').trim();
    final PortBehavior parsedBehavior = PortBehavior.values.firstWhere(
      (b) => b.name == behaviorStr,
      orElse: () => PortBehavior.motor,
    );

    final int? parsedAutoOff = (json['autoOffMs'] as num?)?.toInt();

    return PortConfig(
      behavior: parsedBehavior,
      customName: parsedBehavior == PortBehavior.motor
          ? ''
          : (json['customName'] as String? ?? ''),
      iconKey: json['iconKey'] as String? ?? defaultIconKeyFor(parsedBehavior),
      inverted: json['inverted'] as bool? ?? false,
      maxPower: ((json['maxPower'] as num?)?.toInt() ?? 100).clamp(1, 100),
      fadeDurationMs:
          ((json['fadeDurationMs'] as num?)?.toInt() ?? 0).clamp(0, 2000),
      autoOffMs: (parsedAutoOff != null && parsedAutoOff > 0)
          ? parsedAutoOff
          : null,
      keepOnAtStop: json['keepOnAtStop'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PortConfig &&
        other.behavior == behavior &&
        other.customName == customName &&
        other.iconKey == iconKey &&
        other.inverted == inverted &&
        other.maxPower == maxPower &&
        other.fadeDurationMs == fadeDurationMs &&
        other.autoOffMs == autoOffMs &&
        other.keepOnAtStop == keepOnAtStop;
  }

  @override
  int get hashCode => Object.hash(
    behavior,
    customName,
    iconKey,
    inverted,
    maxPower,
    fadeDurationMs,
    autoOffMs,
    keepOnAtStop,
  );
}
