import 'dart:io';

/// L'app gira su un telefono Android (non nel browser, non nei test sul computer).
bool get isAndroidDevice => Platform.isAndroid;
