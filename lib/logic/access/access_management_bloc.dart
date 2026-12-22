import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/services/access_management_api_service.dart';

// =============================================================================
// EVENTS
// =============================================================================

abstract class AccessManagementEvent {
  const AccessManagementEvent();
}

class LoadAccessManagement extends AccessManagementEvent {
  final bool forceRefresh;
  const LoadAccessManagement({this.forceRefresh = false});
}

class FilterStaffList extends AccessManagementEvent {
  final String query;
  final String roleFilter;
  final String statusFilter;
  const FilterStaffList({
    required this.query,
    required this.roleFilter,
    required this.statusFilter,
  });
}

class CreateStaffRequested extends AccessManagementEvent {
  final Map<String, dynamic> staffBody;
  final List<String> initialRoleIds;
  final void Function(String email, String password)? onCreated;
  final void Function(String error)? onError;
  const CreateStaffRequested({
    required this.staffBody,
    this.initialRoleIds = const [],
    this.onCreated,
    this.onError,
  });
}

class UpdateStaffProfileRequested extends AccessManagementEvent {
  final String staffId;
  final Map<String, dynamic> body;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const UpdateStaffProfileRequested({
    required this.staffId,
    required this.body,
    this.onSuccess,
    this.onError,
  });
}

class UpdateStaffAccessRequested extends AccessManagementEvent {
  final String staffId;
  final Map<String, dynamic> payload;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const UpdateStaffAccessRequested({
    required this.staffId,
    required this.payload,
    this.onSuccess,
    this.onError,
  });
}

class ToggleStaffStatusRequested extends AccessManagementEvent {
  final String staffId;
  final bool block;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const ToggleStaffStatusRequested({
    required this.staffId,
    required this.block,
    this.onSuccess,
    this.onError,
  });
}

class DeleteStaffRequested extends AccessManagementEvent {
  final String staffId;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const DeleteStaffRequested({required this.staffId, this.onSuccess, this.onError});
}

class SaveRoleRequested extends AccessManagementEvent {
  final String? roleId;
  final Map<String, dynamic> body;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const SaveRoleRequested({
    this.roleId,
    required this.body,
    this.onSuccess,
    this.onError,
  });
}

class DuplicateRoleRequested extends AccessManagementEvent {
  final String roleId;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const DuplicateRoleRequested({
    required this.roleId,
    this.onSuccess,
    this.onError,
  });
}

class DeleteRoleRequested extends AccessManagementEvent {
  final String roleId;
  final void Function()? onSuccess;
  final void Function(String error)? onError;
  const DeleteRoleRequested({
    required this.roleId,
    this.onSuccess,
    this.onError,
  });
}

// =============================================================================
// STATE
// =============================================================================

enum AccessLoadStatus { initial, loading, loaded, error }

class AccessManagementState {
  final AccessLoadStatus status;
  final bool isRefreshing;
  final String? error;
  final List<Map<String, dynamic>> catalogPerms;
  final List<Map<String, dynamic>> presets;
  final List<Map<String, dynamic>> dataScopes;
  final List<Map<String, dynamic>> roles;
  final List<Map<String, dynamic>> allStaff;
  final String searchQuery;
  final String roleFilter;
  final String statusFilter;

  const AccessManagementState({
    this.status = AccessLoadStatus.initial,
    this.isRefreshing = false,
    this.error,
    this.catalogPerms = const [],
    this.presets = const [],
    this.dataScopes = const [],
    this.roles = const [],
    this.allStaff = const [],
    this.searchQuery = '',
    this.roleFilter = 'ALL',
    this.statusFilter = 'ALL',
  });

  bool get hasData => status == AccessLoadStatus.loaded || allStaff.isNotEmpty || roles.isNotEmpty;

  int get totalStaff => allStaff.length;
  int get activeStaff => allStaff.where((u) => u['active'] == true).length;
  int get blockedStaff => allStaff.length - activeStaff;

  /// Instant client-side filtering (0ms lag on search/role/status toggle).
  List<Map<String, dynamic>> get filteredStaff {
    final q = searchQuery.trim().toLowerCase();
    return allStaff.where((u) {
      if (q.isNotEmpty) {
        final hay = '${u['fullName'] ?? ''} ${u['email'] ?? ''} ${u['phoneNumber'] ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      if (roleFilter != 'ALL') {
        if ((u['role'] ?? '').toString() != roleFilter) return false;
      }
      if (statusFilter != 'ALL') {
        final active = u['active'] == true;
        if (statusFilter == 'ACTIVE' && !active) return false;
        if (statusFilter == 'BLOCKED' && active) return false;
      }
      return true;
    }).toList();
  }

  AccessManagementState copyWith({
    AccessLoadStatus? status,
    bool? isRefreshing,
    String? error,
    bool clearError = false,
    List<Map<String, dynamic>>? catalogPerms,
    List<Map<String, dynamic>>? presets,
    List<Map<String, dynamic>>? dataScopes,
    List<Map<String, dynamic>>? roles,
    List<Map<String, dynamic>>? allStaff,
    String? searchQuery,
    String? roleFilter,
    String? statusFilter,
  }) {
    return AccessManagementState(
      status: status ?? this.status,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: clearError ? null : (error ?? this.error),
      catalogPerms: catalogPerms ?? this.catalogPerms,
      presets: presets ?? this.presets,
      dataScopes: dataScopes ?? this.dataScopes,
      roles: roles ?? this.roles,
      allStaff: allStaff ?? this.allStaff,
      searchQuery: searchQuery ?? this.searchQuery,
      roleFilter: roleFilter ?? this.roleFilter,
      statusFilter: statusFilter ?? this.statusFilter,
    );
  }
}

// =============================================================================
// BLOC
// =============================================================================

class AccessManagementBloc extends Bloc<AccessManagementEvent, AccessManagementState> {
  final AccessManagementApiService api;

  AccessManagementBloc({required this.api}) : super(const AccessManagementState()) {
    on<LoadAccessManagement>(_onLoad);
    on<FilterStaffList>(_onFilter);
    on<CreateStaffRequested>(_onCreateStaff);
    on<UpdateStaffProfileRequested>(_onUpdateStaffProfile);
    on<UpdateStaffAccessRequested>(_onUpdateStaffAccess);
    on<ToggleStaffStatusRequested>(_onToggleStaffStatus);
    on<DeleteStaffRequested>(_onDeleteStaff);
    on<SaveRoleRequested>(_onSaveRole);
    on<DuplicateRoleRequested>(_onDuplicateRole);
    on<DeleteRoleRequested>(_onDeleteRole);
  }

  Future<void> _onLoad(LoadAccessManagement event, Emitter<AccessManagementState> emit) async {
    if (!event.forceRefresh && state.status == AccessLoadStatus.loaded) {
      return;
    }
    if (state.hasData) {
      emit(state.copyWith(isRefreshing: true, clearError: true));
    } else {
      emit(state.copyWith(status: AccessLoadStatus.loading, clearError: true));
    }

    try {
      // Only fetch the 3 endpoints actually used (catalog is cached after first fetch)
      final needsCatalog = state.catalogPerms.isEmpty;
      final futures = <Future<dynamic>>[
        api.getRoles(),
        api.getStaff(),
        if (needsCatalog) api.getPermissionsCatalog(),
      ];
      final res = await Future.wait<dynamic>(futures);

      List<Map<String, dynamic>> perms = state.catalogPerms;
      List<Map<String, dynamic>> presets = state.presets;
      List<Map<String, dynamic>> scopes = state.dataScopes;
      if (needsCatalog && res.length > 2) {
        final cat = res[2] as Map<String, dynamic>;
        perms = (cat['permissions'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        presets = (cat['presets'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        scopes = (cat['dataScopes'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }

      emit(state.copyWith(
        status: AccessLoadStatus.loaded,
        isRefreshing: false,
        clearError: true,
        roles: res[0] as List<Map<String, dynamic>>,
        allStaff: res[1] as List<Map<String, dynamic>>,
        catalogPerms: perms,
        presets: presets,
        dataScopes: scopes,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: state.hasData ? AccessLoadStatus.loaded : AccessLoadStatus.error,
        isRefreshing: false,
        error: e.toString(),
      ));
    }
  }

  void _onFilter(FilterStaffList event, Emitter<AccessManagementState> emit) {
    emit(state.copyWith(
      searchQuery: event.query,
      roleFilter: event.roleFilter,
      statusFilter: event.statusFilter,
    ));
  }

  Future<void> _onCreateStaff(CreateStaffRequested event, Emitter<AccessManagementState> emit) async {
    try {
      final created = await api.createStaffAccount(event.staffBody);
      final newId = (created['id'] ?? '').toString();
      if (newId.isNotEmpty && event.initialRoleIds.isNotEmpty) {
        await api.updateStaffAccess(newId, {
          'roleIds': event.initialRoleIds,
          'permissions': <String>[],
          'dataScope': 'ALL',
          'reason': 'Initial role assignment on account creation',
        });
      }
      add(const LoadAccessManagement(forceRefresh: true));
      event.onCreated?.call(
        (event.staffBody['email'] ?? '').toString(),
        (event.staffBody['password'] ?? '').toString(),
      );
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onUpdateStaffProfile(UpdateStaffProfileRequested event, Emitter<AccessManagementState> emit) async {
    try {
      await api.updateStaffProfile(event.staffId, event.body);
      add(const LoadAccessManagement(forceRefresh: true));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onUpdateStaffAccess(UpdateStaffAccessRequested event, Emitter<AccessManagementState> emit) async {
    try {
      final updated = await api.updateStaffAccess(event.staffId, event.payload);
      // Immediately patch local BLoC state for instant UI feedback, then background sync roles counts
      final updatedList = state.allStaff.map((u) => u['id'].toString() == event.staffId ? updated : u).toList();
      emit(state.copyWith(allStaff: updatedList));
      add(const LoadAccessManagement(forceRefresh: true));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onToggleStaffStatus(ToggleStaffStatusRequested event, Emitter<AccessManagementState> emit) async {
    try {
      await api.toggleStaffBlocked(event.staffId, event.block);
      final updatedList = state.allStaff.map((u) {
        if (u['id'].toString() == event.staffId) {
          return {...u, 'active': !event.block, 'isBlocked': event.block};
        }
        return u;
      }).toList();
      emit(state.copyWith(allStaff: updatedList));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onDeleteStaff(DeleteStaffRequested event, Emitter<AccessManagementState> emit) async {
    try {
      await api.deleteStaffAccount(event.staffId);
      emit(state.copyWith(
        allStaff: state.allStaff.where((u) => u['id'].toString() != event.staffId).toList(),
      ));
      add(const LoadAccessManagement(forceRefresh: true));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onSaveRole(SaveRoleRequested event, Emitter<AccessManagementState> emit) async {
    try {
      if (event.roleId != null) {
        await api.updateRole(event.roleId!, event.body);
      } else {
        await api.createRole(event.body);
      }
      add(const LoadAccessManagement(forceRefresh: true));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onDuplicateRole(DuplicateRoleRequested event, Emitter<AccessManagementState> emit) async {
    try {
      await api.duplicateRole(event.roleId);
      add(const LoadAccessManagement(forceRefresh: true));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }

  Future<void> _onDeleteRole(DeleteRoleRequested event, Emitter<AccessManagementState> emit) async {
    try {
      await api.deleteRole(event.roleId);
      final updatedRoles = state.roles.where((r) => r['id'].toString() != event.roleId).toList();
      emit(state.copyWith(roles: updatedRoles));
      event.onSuccess?.call();
    } catch (e) {
      event.onError?.call(e.toString());
    }
  }
}
