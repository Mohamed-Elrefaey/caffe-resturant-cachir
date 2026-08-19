import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  final String businessName;
  final String address;
  final String phone;
  final String taxNumber;
  final String footerMessage;
  final String currencySymbol;
  final double defaultTaxPercent;
  final String language; // 'ar' or 'en'

  const AppSettings({
    this.businessName = 'كافيه ومطعم',
    this.address = '',
    this.phone = '',
    this.taxNumber = '',
    this.footerMessage = 'شكرًا لزيارتكم',
    this.currencySymbol = 'ج.م',
    this.defaultTaxPercent = 14,
    this.language = 'ar',
  });

  AppSettings copyWith({
    String? businessName,
    String? address,
    String? phone,
    String? taxNumber,
    String? footerMessage,
    String? currencySymbol,
    double? defaultTaxPercent,
    String? language,
  }) {
    return AppSettings(
      businessName: businessName ?? this.businessName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      taxNumber: taxNumber ?? this.taxNumber,
      footerMessage: footerMessage ?? this.footerMessage,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      defaultTaxPercent: defaultTaxPercent ?? this.defaultTaxPercent,
      language: language ?? this.language,
    );
  }
}

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier() : super(const AppSettings()) {
    _load();
  }

  static const _kBusinessName = 'settings.businessName';
  static const _kAddress = 'settings.address';
  static const _kPhone = 'settings.phone';
  static const _kTaxNumber = 'settings.taxNumber';
  static const _kFooterMessage = 'settings.footerMessage';
  static const _kCurrencySymbol = 'settings.currencySymbol';
  static const _kDefaultTaxPercent = 'settings.defaultTaxPercent';
  static const _kLanguage = 'settings.language';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = AppSettings(
      businessName: prefs.getString(_kBusinessName) ?? state.businessName,
      address: prefs.getString(_kAddress) ?? state.address,
      phone: prefs.getString(_kPhone) ?? state.phone,
      taxNumber: prefs.getString(_kTaxNumber) ?? state.taxNumber,
      footerMessage: prefs.getString(_kFooterMessage) ?? state.footerMessage,
      currencySymbol: prefs.getString(_kCurrencySymbol) ?? state.currencySymbol,
      defaultTaxPercent: prefs.getDouble(_kDefaultTaxPercent) ?? state.defaultTaxPercent,
      language: prefs.getString(_kLanguage) ?? state.language,
    );
  }

  Future<void> update(AppSettings settings) async {
    state = settings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBusinessName, settings.businessName);
    await prefs.setString(_kAddress, settings.address);
    await prefs.setString(_kPhone, settings.phone);
    await prefs.setString(_kTaxNumber, settings.taxNumber);
    await prefs.setString(_kFooterMessage, settings.footerMessage);
    await prefs.setString(_kCurrencySymbol, settings.currencySymbol);
    await prefs.setDouble(_kDefaultTaxPercent, settings.defaultTaxPercent);
    await prefs.setString(_kLanguage, settings.language);
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  return SettingsNotifier();
});
