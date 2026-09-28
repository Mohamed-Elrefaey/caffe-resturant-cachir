import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/tables.dart';

class AppSettings {
  final String businessName;
  final String address;
  final String phone;
  final String secondaryPhone;
  final String whatsapp;
  final String website;
  final String facebook;
  final String instagram;
  final String taxNumber;
  final String commercialRegistration;
  final String footerMessage;
  final String currencySymbol;
  final double defaultTaxPercent;
  final String language; // 'ar' or 'en'

  /// Absolute path to the logo image file on disk (optional).
  final String logoPath;

  /// Print mode — stored as string matching PrintMode enum name.
  /// 'mainPrinter' | 'threePrinters' | 'categoryBased'
  final String printMode;

  const AppSettings({
    this.businessName = 'كافيه ومطعم',
    this.address = '',
    this.phone = '',
    this.secondaryPhone = '',
    this.whatsapp = '',
    this.website = '',
    this.facebook = '',
    this.instagram = '',
    this.taxNumber = '',
    this.commercialRegistration = '',
    this.footerMessage = 'شكرًا لزيارتكم',
    this.currencySymbol = 'ج.م',
    this.defaultTaxPercent = 14,
    this.language = 'ar',
    this.logoPath = '',
    this.printMode = 'mainPrinter',
  });

  PrintMode get effectivePrintMode {
    return PrintMode.values.firstWhere(
      (e) => e.name == printMode,
      orElse: () => PrintMode.mainPrinter,
    );
  }

  AppSettings copyWith({
    String? businessName,
    String? address,
    String? phone,
    String? secondaryPhone,
    String? whatsapp,
    String? website,
    String? facebook,
    String? instagram,
    String? taxNumber,
    String? commercialRegistration,
    String? footerMessage,
    String? currencySymbol,
    double? defaultTaxPercent,
    String? language,
    String? logoPath,
    String? printMode,
  }) {
    return AppSettings(
      businessName: businessName ?? this.businessName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      secondaryPhone: secondaryPhone ?? this.secondaryPhone,
      whatsapp: whatsapp ?? this.whatsapp,
      website: website ?? this.website,
      facebook: facebook ?? this.facebook,
      instagram: instagram ?? this.instagram,
      taxNumber: taxNumber ?? this.taxNumber,
      commercialRegistration:
          commercialRegistration ?? this.commercialRegistration,
      footerMessage: footerMessage ?? this.footerMessage,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      defaultTaxPercent: defaultTaxPercent ?? this.defaultTaxPercent,
      language: language ?? this.language,
      logoPath: logoPath ?? this.logoPath,
      printMode: printMode ?? this.printMode,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _kBusinessName = 'settings.businessName';
  static const _kAddress = 'settings.address';
  static const _kPhone = 'settings.phone';
  static const _ksecondaryPhone = 'settings.secondaryPhone';
  static const _kwhatsapp = 'settings.whatsapp';
  static const _kwebsite = 'settings.website';
  static const _kfacebook = 'settings.facebook';
  static const _kinstagram = 'settings.instagram';
  static const _kTaxNumber = 'settings.taxNumber';
  static const _kCommercialReg = 'settings.commercialRegistration';
  static const _kFooterMessage = 'settings.footerMessage';
  static const _kCurrencySymbol = 'settings.currencySymbol';
  static const _kDefaultTaxPercent = 'settings.defaultTaxPercent';
  static const _kLanguage = 'settings.language';
  static const _kLogoPath = 'settings.logoPath';
  static const _kPrintMode = 'settings.printMode';

  @override
  AppSettings build() {
    _load();
    return const AppSettings();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = AppSettings(
      businessName: prefs.getString(_kBusinessName) ?? state.businessName,
      address: prefs.getString(_kAddress) ?? state.address,
      phone: prefs.getString(_kPhone) ?? state.phone,
      secondaryPhone: prefs.getString(_ksecondaryPhone) ?? state.secondaryPhone,
      whatsapp: prefs.getString(_kwhatsapp) ?? state.whatsapp,
      website: prefs.getString(_kwebsite) ?? state.website,
      facebook: prefs.getString(_kfacebook) ?? state.facebook,
      instagram: prefs.getString(_kinstagram) ?? state.instagram,
      taxNumber: prefs.getString(_kTaxNumber) ?? state.taxNumber,
      commercialRegistration:
          prefs.getString(_kCommercialReg) ?? state.commercialRegistration,
      footerMessage: prefs.getString(_kFooterMessage) ?? state.footerMessage,
      currencySymbol: prefs.getString(_kCurrencySymbol) ?? state.currencySymbol,
      defaultTaxPercent:
          prefs.getDouble(_kDefaultTaxPercent) ?? state.defaultTaxPercent,
      language: prefs.getString(_kLanguage) ?? state.language,
      logoPath: prefs.getString(_kLogoPath) ?? state.logoPath,
      printMode: prefs.getString(_kPrintMode) ?? state.printMode,
    );
  }

  Future<void> update(AppSettings settings) async {
    state = settings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBusinessName, settings.businessName);
    await prefs.setString(_kAddress, settings.address);
    await prefs.setString(_kPhone, settings.phone);
    await prefs.setString(_ksecondaryPhone, settings.secondaryPhone);
    await prefs.setString(_kwhatsapp, settings.whatsapp);
    await prefs.setString(_kwebsite, settings.website);
    await prefs.setString(_kfacebook, settings.facebook);
    await prefs.setString(_kinstagram, settings.instagram);
    await prefs.setString(_kTaxNumber, settings.taxNumber);
    await prefs.setString(_kCommercialReg, settings.commercialRegistration);
    await prefs.setString(_kFooterMessage, settings.footerMessage);
    await prefs.setString(_kCurrencySymbol, settings.currencySymbol);
    await prefs.setDouble(_kDefaultTaxPercent, settings.defaultTaxPercent);
    await prefs.setString(_kLanguage, settings.language);
    await prefs.setString(_kLogoPath, settings.logoPath);
    await prefs.setString(_kPrintMode, settings.printMode);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(() {
  return SettingsNotifier();
});

// ── Constants re-exported for convenience ────────────────────────────────────

/// Kept for backwards compat in existing call sites that check printingMode.
const kPrintModeSingle = 'mainPrinter';
const kPrintModeMulti = 'categoryBased';
