import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import '../storage/local_kv_storage.dart';

class LocalUserAccount {
  final String id;
  final String tenantId;
  final String username;
  final String fullName;
  final String roleCode;
  final List<String> permissions;
  final String salt;
  final String passwordHash;
  final bool isActive;

  const LocalUserAccount({
    required this.id,
    required this.tenantId,
    required this.username,
    required this.fullName,
    required this.roleCode,
    required this.permissions,
    required this.salt,
    required this.passwordHash,
    this.isActive = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'tenantId': tenantId,
        'username': username,
        'fullName': fullName,
        'roleCode': roleCode,
        'permissions': permissions,
        'salt': salt,
        'passwordHash': passwordHash,
        'isActive': isActive,
      };

  factory LocalUserAccount.fromJson(Map<String, dynamic> json) => LocalUserAccount(
        id: (json['id'] ?? '').toString(),
        tenantId: (json['tenantId'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        fullName: (json['fullName'] ?? '').toString(),
        roleCode: (json['roleCode'] ?? 'CASHIER').toString(),
        permissions: (json['permissions'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        salt: (json['salt'] ?? '').toString(),
        passwordHash: (json['passwordHash'] ?? '').toString(),
        isActive: json['isActive'] != false,
      );
}

class OfflineAuthService {
  OfflineAuthService._();
  static final OfflineAuthService instance = OfflineAuthService._();

  static const _kUsersKey = 'local_offline_users';

  String _hashPassword(String password, String salt) {
    List<int> digest = utf8.encode('$salt:$password');
    for (var i = 0; i < 1000; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return base64Encode(digest);
  }

  List<LocalUserAccount> loadUsers() {
    final raw = readLocalKv(_kUsersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => LocalUserAccount.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  bool hasUserForTenant(String tenantId) {
    if (tenantId.isEmpty) return false;
    return loadUsers().any((u) => u.isActive && u.tenantId == tenantId);
  }

  void saveUsers(List<LocalUserAccount> users) {
    writeLocalKv(_kUsersKey, jsonEncode(users.map((u) => u.toJson()).toList()));
  }

  void upsertLocalUser({
    required String tenantId,
    required String username,
    required String fullName,
    required String password,
    String roleCode = 'SUPER_ADMIN',
    List<String> permissions = const ['*'],
  }) {
    final users = loadUsers();
    final salt = const Uuid().v4();
    final hash = _hashPassword(password, salt);
    final idx = users.indexWhere((u) => u.username.toLowerCase() == username.trim().toLowerCase());
    final next = LocalUserAccount(
      id: idx >= 0 ? users[idx].id : const Uuid().v4(),
      tenantId: tenantId,
      username: username.trim(),
      fullName: fullName.trim(),
      roleCode: roleCode,
      permissions: permissions,
      salt: salt,
      passwordHash: hash,
      isActive: true,
    );
    if (idx >= 0) {
      users[idx] = next;
    } else {
      users.add(next);
    }
    saveUsers(users);
  }

  LocalUserAccount? authenticateOffline(String username, String password) {
    final users = loadUsers();
    final match = users.where(
      (u) => u.isActive && u.username.toLowerCase() == username.trim().toLowerCase(),
    ).firstOrNull;
    if (match == null) return null;
    final candidateHash = _hashPassword(password, match.salt);
    return candidateHash == match.passwordHash ? match : null;
  }

  void setUserActive(String tenantId, String username, bool isActive) {
    final users = loadUsers();
    final idx = users.indexWhere(
      (u) =>
          u.tenantId == tenantId &&
          u.username.toLowerCase() == username.trim().toLowerCase(),
    );
    if (idx >= 0) {
      final u = users[idx];
      users[idx] = LocalUserAccount(
        id: u.id,
        tenantId: u.tenantId,
        username: u.username,
        fullName: u.fullName,
        roleCode: u.roleCode,
        permissions: u.permissions,
        salt: u.salt,
        passwordHash: u.passwordHash,
        isActive: isActive,
      );
      saveUsers(users);
    }
  }

  void resetUserPassword(String tenantId, String username, String newPassword) {
    final users = loadUsers();
    final idx = users.indexWhere(
      (u) =>
          u.tenantId == tenantId &&
          u.username.toLowerCase() == username.trim().toLowerCase(),
    );
    if (idx >= 0) {
      final u = users[idx];
      final salt = const Uuid().v4();
      final hash = _hashPassword(newPassword, salt);
      users[idx] = LocalUserAccount(
        id: u.id,
        tenantId: u.tenantId,
        username: u.username,
        fullName: u.fullName,
        roleCode: u.roleCode,
        permissions: u.permissions,
        salt: salt,
        passwordHash: hash,
        isActive: u.isActive,
      );
      saveUsers(users);
    }
  }
}
