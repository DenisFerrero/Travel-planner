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

/// Account di Travel Planner e pagina di lldap in cui si gestiscono utenti e gruppi.
class AdminUsersPage {
  const AdminUsersPage({required this.users, this.manageUrl, this.accessGroup = 'travel-planner', this.adminGroup = 'travel-planner-admin'});

  final List<AdminUser> users;
  final String? manageUrl;
  final String accessGroup;
  final String adminGroup;

  factory AdminUsersPage.fromJson(Map<String, dynamic> json) => AdminUsersPage(
        users: [for (final item in json['users'] as List) AdminUser.fromJson(item as Map<String, dynamic>)],
        manageUrl: json['manageUrl'] as String?,
        accessGroup: json['accessGroup'] as String,
        adminGroup: json['adminGroup'] as String,
      );
}

final adminUsersRepositoryProvider = Provider<AdminUsersRepository>((ref) => AdminUsersRepository(ref.watch(apiClientProvider)));

class AdminUsersRepository {
  AdminUsersRepository(this._dio);

  final Dio _dio;

  Future<AdminUsersPage> list() async {
    final response = await callApi(() => _dio.get('/api/admin/users'));
    return AdminUsersPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AdminUser> setActive(String id, bool isActive) async {
    final response = await callApi(() => _dio.patch('/api/admin/users/$id', data: {'isActive': isActive}));
    return AdminUser.fromJson(response.data as Map<String, dynamic>);
  }
}

final adminUsersProvider = FutureProvider.autoDispose<AdminUsersPage>((ref) => ref.watch(adminUsersRepositoryProvider).list());
