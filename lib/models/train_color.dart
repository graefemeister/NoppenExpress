import 'package:flutter/material.dart';

/// Offizielle LEGO Wireless Protocol 3.0 (LWP3) LED-Farben,
/// die sowohl vom LEGO Powered Up Hub (Port 0x32) als auch von der
/// LEGO Powered Up Fernbedienung 88010 (Port 0x34) unterstützt werden.
class TrainLedColor {
  final int code;
  final Color color;
  final String nameDe;
  final String nameEn;

  const TrainLedColor({
    required this.code,
    required this.color,
    required this.nameDe,
    required this.nameEn,
  });

  String labelForLocale(String languageCode) {
    return languageCode.toLowerCase().startsWith('de') ? nameDe : nameEn;
  }
}

class TrainLedColors {
  static const List<TrainLedColor> palette = [
    TrainLedColor(code: 3, color: Color(0xFF1E88E5), nameDe: 'Blau', nameEn: 'Blue'),
    TrainLedColor(code: 4, color: Color(0xFF4FC3F7), nameDe: 'Hellblau', nameEn: 'Light Blue'),
    TrainLedColor(code: 5, color: Color(0xFF00BCD4), nameDe: 'Türkis', nameEn: 'Cyan'),
    TrainLedColor(code: 6, color: Color(0xFF43A047), nameDe: 'Grün', nameEn: 'Green'),
    TrainLedColor(code: 7, color: Color(0xFFFDD835), nameDe: 'Gelb', nameEn: 'Yellow'),
    TrainLedColor(code: 8, color: Color(0xFFFB8C00), nameDe: 'Orange', nameEn: 'Orange'),
    TrainLedColor(code: 9, color: Color(0xFFE53935), nameDe: 'Rot', nameEn: 'Red'),
    TrainLedColor(code: 1, color: Color(0xFFEC407A), nameDe: 'Pink', nameEn: 'Pink'),
    TrainLedColor(code: 2, color: Color(0xFF8E24AA), nameDe: 'Lila', nameEn: 'Purple'),
    TrainLedColor(code: 10, color: Color(0xFFFFFFFF), nameDe: 'Weiß', nameEn: 'White'),
  ];

  static TrainLedColor? byCode(int? code) {
    if (code == null) return null;
    for (final entry in palette) {
      if (entry.code == code) return entry;
    }
    return null;
  }

  static int? sanitize(dynamic raw) {
    if (raw == null) return null;
    final int? val = (raw is num) ? raw.toInt() : int.tryParse(raw.toString());
    if (val == null || val < 1 || val > 10) return null;
    return val;
  }
}
