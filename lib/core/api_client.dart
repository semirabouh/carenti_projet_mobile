import 'package:dio/dio.dart';
import 'token_storage.dart';

class ApiClient {
  static const String baseUrl = 'http://localhost:8000';

  final Dio dio;
  final TokenStorage storage;

  ApiClient({TokenStorage? storage})
      : storage = storage ?? TokenStorage(),
        dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 15),
            headers: {'Content-Type': 'application/json'},
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await this.storage.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (DioException error, handler) async {
          final statusCode = error.response?.statusCode;
          if (statusCode == 401) {
            await this.storage.clear();
          }
          handler.next(error);
        },
      ),
    );
  }

  static String extractErrorMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      if (data['detail'] != null) return data['detail'].toString();
      if (data['message'] != null) return data['message'].toString();
      if (data['error'] != null) return data['error'].toString();
    }
    if (error.response?.statusCode == 422) {
      return 'Opération refusée par les règles métier (422).';
    }
    return error.message ?? 'Erreur réseau.';
  }
}