import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.isAdmin,
    required this.isActive,
    this.lastLoginAt,
  });

  final String id;
  final String email;
  final String displayName;
  final bool isAdmin;
  final bool isActive;
  final DateTime? lastLoginAt;

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        id: json['id'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String,
        isAdmin: json['role'] == 'Admin',
        isActive: json['isActive'] as bool,
        lastLoginAt: json['lastLoginAt'] == null ? null : DateTime.parse(json['lastLoginAt'] as String).toLocal(),
      );
}

final adminUsersRepositoryProvider = Provider<AdminUsersRepository>((ref) => AdminUsersRepository(ref.watch(apiClientProvider)));

class AdminUsersRepository {
  AdminUsersRepository(this._dio);

  final Dio _dio;

  Future<List<AdminUser>> list() async {
    final response = await callApi(() => _dio.get('/api/admin/users'));
    return [for (final item in response.data as List) AdminUser.fromJson(item as Map<String, dynamic>)];
  }

  Future<AdminUser> create({required String email, String? displayName, required bool isAdmin}) async {
    final response = await callApi(() => _dio.post('/api/admin/users', data: {
          'email': email,
          if (displayName != null && displayName.isNotEmpty) 'displayName': displayName,
          'role': isAdmin ? 'Admin' : 'User',
        }));
    return AdminUser.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminUser> setActive(String id, bool isActive) async {
    final response = await callApi(() => _dio.patch('/api/admin/users/$id', data: {'isActive': isActive}));
    return AdminUser.fromJson(response.data as Map<String, dynamic>);
  }
}

final adminUsersProvider = FutureProvider.autoDispose<List<AdminUser>>((ref) => ref.watch(adminUsersRepositoryProvider).list());
