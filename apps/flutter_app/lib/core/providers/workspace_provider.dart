import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/dio_client.dart';

/// Represents a company branch returned by /companies/current.
class BranchOption {
  final String id;
  final String code;
  final String name;
  final String? nameAr;
  final bool isMain;

  const BranchOption({
    required this.id,
    required this.code,
    required this.name,
    this.nameAr,
    this.isMain = false,
  });

  factory BranchOption.fromJson(Map<String, dynamic> json) => BranchOption(
        id: json['id'] as String,
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        nameAr: json['nameAr'] as String?,
        isMain: json['isMain'] as bool? ?? false,
      );
}

/// Represents the active tenant company and its branches.
class WorkspaceInfo {
  final String companyId;
  final String companyName;
  final String? companyNameAr;
  final String currency;
  final List<BranchOption> branches;

  const WorkspaceInfo({
    required this.companyId,
    required this.companyName,
    this.companyNameAr,
    this.currency = 'YER',
    this.branches = const [],
  });

  factory WorkspaceInfo.fromJson(Map<String, dynamic> json) {
    final branchList = (json['branches'] as List<dynamic>? ?? [])
        .map((e) => BranchOption.fromJson(e as Map<String, dynamic>))
        .toList();
    return WorkspaceInfo(
      companyId: json['id'] as String? ?? '',
      companyName: json['name'] as String? ?? 'تمويناتك',
      companyNameAr: json['nameAr'] as String?,
      currency: json['currency'] as String? ?? 'YER',
      branches: branchList,
    );
  }
}

/// Represents a SaaS subscription plan returned by /plans and /tenants/current.
class PlanOption {
  final String id;
  final String code;
  final String name;
  final String? nameAr;
  final int maxCompanies;
  final int maxBranches;
  final int maxWarehouses;
  final int maxUsers;
  final int maxPosDevices;
  final String monthlyPrice;
  final String annualPrice;
  final Map<String, bool> features;

  const PlanOption({
    required this.id,
    required this.code,
    required this.name,
    this.nameAr,
    required this.maxCompanies,
    required this.maxBranches,
    required this.maxWarehouses,
    required this.maxUsers,
    required this.maxPosDevices,
    required this.monthlyPrice,
    required this.annualPrice,
    this.features = const {},
  });

  factory PlanOption.fromJson(Map<String, dynamic> json) {
    final rawFeat = json['featuresJson'] as Map<String, dynamic>? ?? {};
    return PlanOption(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? 'STARTER',
      name: json['name'] as String? ?? 'Starter',
      nameAr: json['nameAr'] as String?,
      maxCompanies: (json['maxCompanies'] as num?)?.toInt() ?? 1,
      maxBranches: (json['maxBranches'] as num?)?.toInt() ?? 1,
      maxWarehouses: (json['maxWarehouses'] as num?)?.toInt() ?? 2,
      maxUsers: (json['maxUsers'] as num?)?.toInt() ?? 5,
      maxPosDevices: (json['maxPosDevices'] as num?)?.toInt() ?? 2,
      monthlyPrice: json['monthlyPrice']?.toString() ?? '0',
      annualPrice: json['annualPrice']?.toString() ?? '0',
      features: rawFeat.map((k, v) => MapEntry(k, v == true)),
    );
  }
}

/// Active tenant summary, subscription plan limits, and live quota usage counters.
class TenantSummary {
  final String id;
  final String slug;
  final String name;
  final String? nameAr;
  final String operatingMode;
  final PlanOption? plan;
  final int companiesUsed;
  final int branchesUsed;
  final int warehousesUsed;
  final int usersUsed;
  final int devicesUsed;

  const TenantSummary({
    required this.id,
    required this.slug,
    required this.name,
    this.nameAr,
    this.operatingMode = 'CLOUD',
    this.plan,
    this.companiesUsed = 0,
    this.branchesUsed = 0,
    this.warehousesUsed = 0,
    this.usersUsed = 0,
    this.devicesUsed = 0,
  });

  factory TenantSummary.fromJson(Map<String, dynamic> json) {
    final tenant = json['tenant'] as Map<String, dynamic>? ?? {};
    final sub = json['subscription'] as Map<String, dynamic>?;
    final planJson = sub?['plan'] as Map<String, dynamic>?;
    final usage = json['usage'] as Map<String, dynamic>? ?? {};

    return TenantSummary(
      id: tenant['id'] as String? ?? '',
      slug: tenant['slug'] as String? ?? '',
      name: tenant['name'] as String? ?? 'تمويناتك',
      nameAr: tenant['nameAr'] as String?,
      operatingMode: tenant['operatingMode'] as String? ?? 'CLOUD',
      plan: planJson != null ? PlanOption.fromJson(planJson) : null,
      companiesUsed: (usage['companies'] as num?)?.toInt() ?? 0,
      branchesUsed: (usage['branches'] as num?)?.toInt() ?? 0,
      warehousesUsed: (usage['warehouses'] as num?)?.toInt() ?? 0,
      usersUsed: (usage['users'] as num?)?.toInt() ?? 0,
      devicesUsed: (usage['devices'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Fetches the active company and its branches from GET /companies/current.
final workspaceInfoProvider = FutureProvider.autoDispose<WorkspaceInfo>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/companies/current');
  return WorkspaceInfo.fromJson(res.data as Map<String, dynamic>);
});

/// Fetches current tenant details, active plan limits, and live usage counters.
final tenantInfoProvider = FutureProvider.autoDispose<TenantSummary>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/tenants/current');
  return TenantSummary.fromJson(res.data as Map<String, dynamic>);
});

/// Fetches available SaaS subscription plans from GET /plans.
final subscriptionPlansProvider = FutureProvider.autoDispose<List<PlanOption>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/plans');
  return (res.data as List<dynamic>? ?? [])
      .map((e) => PlanOption.fromJson(e as Map<String, dynamic>))
      .toList();
});

/// Fetches live notifications for the current user from GET /notifications.
final notificationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/notifications');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Active branch filter UUID (null means All Branches).
final selectedBranchIdProvider = StateProvider<String?>((ref) => null);

/// Desktop sidebar expanded/collapsed state.
final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);
