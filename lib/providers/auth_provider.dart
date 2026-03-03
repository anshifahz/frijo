import 'package:flutter/material.dart';
import '../api_service.dart';

class AuthProvider with ChangeNotifier {
  final ApiService _apiService = ApiService();
  bool _isLoading = false;
  String? _token;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get token => _token;
  String? get errorMessage => _errorMessage;

  Future<bool> verifyOtp(String countryCode, String phone) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiService.login(phone, countryCode);
      if (response['status'] == true) {
        // Prioritize 'access ' key with space as per special requirement
        final rawToken =
            response['access '] ??
            response['access'] ??
            ((response['token'] is Map) ? response['token']['access'] : null);

        _token = rawToken?.toString().trim();
        _isLoading = false;
        notifyListeners();
        return true;
      }
    } catch (e, stack) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      debugPrint('Auth Error: $_errorMessage');
      debugPrint('Stack trace: $stack');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> tryAutoLogin() async {
    final token = await _apiService.getToken();
    if (token != null) {
      _token = token;
      notifyListeners();
      return true;
    }
    return false;
  }

  Future<void> logout() async {
    await _apiService.logout();
    _token = null;
    notifyListeners();
  }
}
