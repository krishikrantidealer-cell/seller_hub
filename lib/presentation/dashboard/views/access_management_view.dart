import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/logic/access/access_management_bloc.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';

class AccessManagementView extends StatefulWidget {
  const AccessManagementView({super.key});

  @override
  State<AccessManagementView> createState() => _AccessManagementViewState();
}

class _AccessManagementViewState extends State<AccessManagementView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final TextEditingController _staffSearchCtrl = TextEditingController();
  final TextEditingController _roleSearchCtrl = TextEditingController();
  String _roleTypeFilter = 'ALL';
  Map<String, dynamic>? _managingStaff;
  String? _viewingProfileStaffId;
  bool _editingRoleScreen = false;
  Map<String, dynamic>? _editingRole;

  bool get _canManage {
    final s = context.read<AuthBloc>().state.session;
    return (s?.isAdmin ?? false) || (s?.hasPermission('ACCESS_MANAGE') ?? false);
  }

  /// The delete endpoint accepts admins only, not staff with ACCESS_MANAGE.
  bool get _canDeleteStaff => context.read<AuthBloc>().state.session?.isAdmin ?? false;

  AccessManagementState get _accessState => context.read<AccessManagementBloc>().state;
  List<Map<String, dynamic>> get _roles => _accessState.roles;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() {});
      }
    });
    final bloc = context.read<AccessManagementBloc>();
    _staffSearchCtrl.text = bloc.state.searchQuery;
    bloc.add(const LoadAccessManagement());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _staffSearchCtrl.dispose();
    _roleSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool force = true}) async {
    context.read<AccessManagementBloc>().add(LoadAccessManagement(forceRefresh: force));
  }

  void _applyFilters({String? query, String? role, String? status}) {
    final curr = context.read<AccessManagementBloc>().state;
    context.read<AccessManagementBloc>().add(FilterStaffList(
          query: query ?? _staffSearchCtrl.text,
          roleFilter: role ?? curr.roleFilter,
          statusFilter: status ?? curr.statusFilter,
        ));
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600)),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatDateTime(dynamic raw) {
    if (raw == null) return 'Never';
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return raw.toString();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} • $h:$m $ampm';
  }

  // ===========================================================================
  // DIALOGS: CREATE STAFF, EDIT STAFF PROFILE
  // ===========================================================================

  Future<void> _openCreateStaffDialog() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final pwdCtrl = TextEditingController(text: _randomPassword());
    String accountRole = 'ROLE_SALES_AGENT';
    final selectedRoleIds = <String>{};
    bool submitting = false;
    _StaffFormError? formError;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFF059669)),
              const SizedBox(width: 10),
              Text('Create Staff Account', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    onChanged: (_) {
                      if (formError != null) setDlg(() => formError = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Work Email *',
                      errorText: formError?.email,
                      errorMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          onChanged: (_) {
                            if (formError != null) setDlg(() => formError = null);
                          },
                          decoration: InputDecoration(
                            labelText: 'Phone Number',
                            errorText: formError?.phone,
                            errorMaxLines: 2,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: accountRole,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Portal Login Type', border: OutlineInputBorder()),
                          items: const [
                            DropdownMenuItem(value: 'ROLE_SALES_AGENT', child: Text('Sales / Operations')),
                            DropdownMenuItem(value: 'ROLE_MARKETING', child: Text('Marketing')),
                          ],
                          onChanged: (v) => setDlg(() => accountRole = v ?? 'ROLE_SALES_AGENT'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pwdCtrl,
                    decoration: InputDecoration(
                      labelText: 'Initial Password *',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Regenerate password',
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: () => setDlg(() => pwdCtrl.text = _randomPassword()),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Assign Role Templates (Optional)', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _roles.where((r) => r['active'] != false).map((r) {
                      final id = r['id'].toString();
                      final selected = selectedRoleIds.contains(id);
                      return FilterChip(
                        label: Text(r['name'].toString()),
                        selected: selected,
                        selectedColor: const Color(0xFF059669).withValues(alpha: 0.16),
                        checkmarkColor: const Color(0xFF059669),
                        onSelected: (v) => setDlg(() {
                          if (v) {
                            selectedRoleIds.add(id);
                          } else {
                            selectedRoleIds.remove(id);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                  if (formError?.general != null) _formErrorBanner(formError!.general!),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().isEmpty || emailCtrl.text.trim().isEmpty || pwdCtrl.text.trim().length < 6) {
                        setDlg(() => formError = _StaffFormError.from('Name, email, and 6+ char password are required'));
                        return;
                      }
                      setDlg(() {
                        submitting = true;
                        formError = null;
                      });
                      try {
                        final defaultPerms = accountRole == 'ROLE_MARKETING'
                            ? ['MARKETING_VIEW', 'MARKETING_EXPORT', 'ORDERS_VIEW', 'LEADS_VIEW']
                            : ['DASHBOARD_VIEW', 'ORDERS_VIEW', 'LEADS_VIEW'];
                        final email = emailCtrl.text.trim();
                        final pwd = pwdCtrl.text.trim();
                        final rawName = nameCtrl.text.trim();
                        final nameParts = rawName.split(RegExp(r'\s+'));
                        final firstName = nameParts.first;
                        final lastName = nameParts.length > 1
                            ? nameParts.sublist(1).join(' ')
                            : '';
                        context.read<AccessManagementBloc>().add(CreateStaffRequested(
                          staffBody: {
                            'firstName': firstName,
                            'lastName': lastName,
                            'fullName': rawName,
                            'email': email,
                            'phoneNumber': phoneCtrl.text.trim(),
                            'password': pwd,
                            'role': accountRole,
                            'permissions': selectedRoleIds.isEmpty ? defaultPerms : <String>[],
                          },
                          initialRoleIds: selectedRoleIds.toList(),
                          onCreated: (e, p) {
                            if (ctx.mounted) Navigator.pop(ctx);
                            _showCredentialsDialog(e, p);
                          },
                          onError: (err) {
                            if (!ctx.mounted) {
                              _toast('Failed to create staff: $err', isError: true);
                              return;
                            }
                            setDlg(() {
                              submitting = false;
                              formError = _StaffFormError.from(err);
                            });
                          },
                        ));
                      } catch (e) {
                        setDlg(() {
                          submitting = false;
                          formError = _StaffFormError.from(e.toString());
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              child: submitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Create Staff'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCredentialsDialog(String email, String password) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Staff Credentials Created', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Share these credentials securely. The password will not be shown again.'),
            const SizedBox(height: 12),
            SelectableText('Email: $email', style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SelectableText('Password: $password', style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy Both'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: 'Email: $email\nPassword: $password'));
              _toast('Credentials copied to clipboard');
            },
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  Future<void> _openManageStaffAccessDialog(Map<String, dynamic> staff) async {
    setState(() => _managingStaff = staff);
  }

  void _openRoleEditor({Map<String, dynamic>? existing}) {
    setState(() {
      _editingRoleScreen = true;
      _editingRole = existing;
    });
  }

  void _openStaffProfile(Map<String, dynamic> staff) {
    setState(() => _viewingProfileStaffId = staff['id'].toString());
  }

  Future<void> _openEditStaffProfileDialog(Map<String, dynamic> staff) async {
    final staffId = staff['id'].toString();
    final nameCtrl = TextEditingController(text: (staff['fullName'] ?? '').toString());
    final emailCtrl = TextEditingController(text: (staff['email'] ?? '').toString());
    final phoneCtrl = TextEditingController(text: (staff['phoneNumber'] ?? '').toString());
    final pwdCtrl = TextEditingController();
    String accountRole = staff['role'] == 'ROLE_MARKETING' ? 'ROLE_MARKETING' : 'ROLE_SALES_AGENT';
    bool saving = false;
    _StaffFormError? formError;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.edit_outlined, color: Color(0xFF059669)),
              const SizedBox(width: 10),
              Text('Edit Staff Profile', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) {
                    if (formError != null) setDlg(() => formError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Email Address *',
                    errorText: formError?.email,
                    errorMaxLines: 2,
                    prefixIcon: const Icon(Icons.mail_outline_rounded, size: 18),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  onChanged: (_) {
                    if (formError != null) setDlg(() => formError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Phone Number',
                    errorText: formError?.phone,
                    errorMaxLines: 2,
                    prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accountRole,
                  decoration: const InputDecoration(labelText: 'Portal Login Type', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'ROLE_SALES_AGENT', child: Text('Sales / Operations')),
                    DropdownMenuItem(value: 'ROLE_MARKETING', child: Text('Marketing')),
                  ],
                  onChanged: (v) => setDlg(() => accountRole = v ?? accountRole),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pwdCtrl,
                  decoration: InputDecoration(
                    labelText: 'Reset Password (optional)',
                    hintText: 'Leave blank to keep current password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: 'Generate strong password',
                      icon: const Icon(Icons.auto_fix_high_rounded),
                      onPressed: () => setDlg(() => pwdCtrl.text = _randomPassword()),
                    ),
                  ),
                ),
                if (formError?.general != null) _formErrorBanner(formError!.general!),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final trimmedName = nameCtrl.text.trim();
                      final trimmedEmail = emailCtrl.text.trim();
                      if (trimmedName.isEmpty) {
                        setDlg(() => formError = _StaffFormError.from('Full name is required'));
                        return;
                      }
                      if (trimmedEmail.isEmpty || !trimmedEmail.contains('@')) {
                        setDlg(() => formError = _StaffFormError.from('A valid email address is required'));
                        return;
                      }
                      if (pwdCtrl.text.trim().isNotEmpty && pwdCtrl.text.trim().length < 6) {
                        setDlg(() => formError = _StaffFormError.from('New password must be at least 6 characters'));
                        return;
                      }
                      setDlg(() {
                        saving = true;
                        formError = null;
                      });
                      try {
                        final nameParts = trimmedName.split(RegExp(r'\s+'));
                        final body = <String, dynamic>{
                          'firstName': nameParts.first,
                          'lastName': nameParts.length > 1 ? nameParts.sublist(1).join(' ') : '',
                          'fullName': trimmedName,
                          'email': trimmedEmail,
                          'phoneNumber': phoneCtrl.text.trim(),
                          'role': accountRole,
                        };
                        if (pwdCtrl.text.trim().isNotEmpty) {
                          body['password'] = pwdCtrl.text.trim();
                        }
                        context.read<AccessManagementBloc>().add(UpdateStaffProfileRequested(
                          staffId: staffId,
                          body: body,
                          onSuccess: () {
                            if (ctx.mounted) Navigator.pop(ctx);
                            _toast('Staff profile updated');
                          },
                          onError: (err) {
                            if (!ctx.mounted) {
                              _toast('Update failed: $err', isError: true);
                              return;
                            }
                            setDlg(() {
                              saving = false;
                              formError = _StaffFormError.from(err);
                            });
                          },
                        ));
                      } catch (e) {
                        setDlg(() {
                          saving = false;
                          formError = _StaffFormError.from(e.toString());
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
              child: saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteStaff(Map<String, dynamic> staff) async {
    final staffId = staff['id'].toString();
    final email = (staff['email'] ?? '').toString();
    final fullName = (staff['fullName'] ?? '').toString().trim();
    final name = fullName.isNotEmpty ? fullName : (email.isNotEmpty ? email : 'this staff member');
    bool deleting = false;
    String? error;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Delete $name?', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (email.isNotEmpty) ...[
                  Text(email, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                ],
                const Text(
                  'They will be signed out and removed from the team. This cannot be undone. '
                  'To block their login for a while, use Suspend instead.',
                ),
                if (error != null) _formErrorBanner(error!),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: deleting ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: deleting
                  ? null
                  : () {
                      setDlg(() {
                        deleting = true;
                        error = null;
                      });
                      context.read<AccessManagementBloc>().add(DeleteStaffRequested(
                        staffId: staffId,
                        onSuccess: () {
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted && _viewingProfileStaffId == staffId) {
                            setState(() => _viewingProfileStaffId = null);
                          }
                          _toast('$name deleted');
                        },
                        onError: (err) {
                          if (!ctx.mounted) {
                            _toast('Delete failed: $err', isError: true);
                            return;
                          }
                          setDlg(() {
                            deleting = false;
                            error = err;
                          });
                        },
                      ));
                    },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
              child: deleting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Delete Staff'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formErrorBanner(String message) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFDC2626).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.40)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: GoogleFonts.plusJakartaSans(color: const Color(0xFFDC2626), fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );

  String _randomPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#!';
    final rnd = Random.secure();
    return List.generate(12, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  // ===========================================================================
  // BUILD UI
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final accessState = context.watch<AccessManagementBloc>().state;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    if (_editingRoleScreen) {
      return SelectionArea(
        child: _RoleEditorPage(
          existing: _editingRole,
          catalogPerms: accessState.catalogPerms,
          dataScopes: accessState.dataScopes,
          onCancel: () => setState(() {
            _editingRoleScreen = false;
            _editingRole = null;
          }),
          onSave: (body) async {
            final isEdit = _editingRole != null;
            if (isEdit) {
              await context.read<AccessManagementBloc>().api.updateRole(_editingRole!['id'].toString(), body);
            } else {
              await context.read<AccessManagementBloc>().api.createRole(body);
            }
            _toast(isEdit ? 'Role updated & propagated to assigned staff' : 'Custom role created');
            if (!mounted) return;
            setState(() {
              _editingRoleScreen = false;
              _editingRole = null;
            });
            context.read<AccessManagementBloc>().add(const LoadAccessManagement(forceRefresh: true));
          },
        ),
      );
    }

    if (_managingStaff != null) {
      return SelectionArea(
        child: _ManageStaffAccessPage(
          staff: _managingStaff!,
          roles: accessState.roles,
          catalogPerms: accessState.catalogPerms,
          presets: accessState.presets,
          dataScopes: accessState.dataScopes,
          onCancel: () => setState(() => _managingStaff = null),
          onSave: (payload) async {
            await context.read<AccessManagementBloc>().api.updateStaffAccess(_managingStaff!['id'].toString(), payload);
            _toast('Staff access policy updated & synced live');
            if (!mounted) return;
            setState(() => _managingStaff = null);
            context.read<AccessManagementBloc>().add(const LoadAccessManagement(forceRefresh: true));
          },
        ),
      );
    }

    if (_viewingProfileStaffId != null) {
      final liveStaff = accessState.allStaff.cast<Map<String, dynamic>?>().firstWhere(
            (u) => u?['id']?.toString() == _viewingProfileStaffId,
            orElse: () => null,
          );
      if (liveStaff != null) {
        return SelectionArea(
          child: _StaffProfilePage(
            staff: liveStaff,
            catalogPerms: accessState.catalogPerms,
            canManage: _canManage,
            formatDateTime: _formatDateTime,
            onBack: () => setState(() => _viewingProfileStaffId = null),
            onEditProfile: () => _openEditStaffProfileDialog(liveStaff),
            onManageAccess: () => setState(() {
              _managingStaff = liveStaff;
            }),
            onToggleStatus: () {
              final active = liveStaff['active'] == true;
              context.read<AccessManagementBloc>().add(ToggleStaffStatusRequested(
                staffId: liveStaff['id'].toString(),
                block: active,
                onSuccess: () => _toast(active ? 'Staff suspended & sessions revoked' : 'Staff reactivated'),
                onError: (err) => _toast('Status update failed: $err', isError: true),
              ));
            },
            onDelete: _canDeleteStaff ? () => _confirmDeleteStaff(liveStaff) : null,
            onCopy: (label, val) {
              Clipboard.setData(ClipboardData(text: val));
              _toast('$label copied to clipboard');
            },
          ),
        );
      }
    }

    final isInitialLoading = accessState.status == AccessLoadStatus.loading && !accessState.hasData;
    final errorMsg = accessState.error;

    return SelectionArea(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (accessState.isRefreshing)
          const LinearProgressIndicator(
            minHeight: 2.5,
            backgroundColor: Colors.transparent,
            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF059669)),
          ),
        // Unified Tabs + KPI + Action Bar (global Dashboard header already renders the page title)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: surface,
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Row(
            children: [
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                labelColor: const Color(0xFF059669),
                unselectedLabelColor: textMuted,
                indicatorColor: const Color(0xFF059669),
                indicatorWeight: 2.5,
                labelStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 13.5),
                tabs: [
                  Tab(text: 'Staff & Users (${accessState.filteredStaff.length})'),
                  Tab(text: 'Roles (${accessState.roles.length})'),
                ],
              ),
              const Spacer(),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _pill('${accessState.totalStaff} Staff', const Color(0xFF2563EB)),
                  _pill('${accessState.activeStaff} Active', const Color(0xFF059669)),
                  if (accessState.blockedStaff > 0)
                    _pill('${accessState.blockedStaff} Suspended', const Color(0xFFDC2626)),
                  _pill('${accessState.roles.length} Roles', const Color(0xFF7C3AED)),
                ],
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh',
                onPressed: () => _loadAll(force: true),
                icon: Icon(Icons.refresh_rounded, color: textMuted, size: 20),
              ),
              if (_canManage) ...[
                const SizedBox(width: 6),
                ElevatedButton.icon(
                  onPressed: _tabController.index == 1 ? () => _openRoleEditor() : _openCreateStaffDialog,
                  icon: Icon(_tabController.index == 1 ? Icons.add_rounded : Icons.person_add_alt_1_rounded, size: 17),
                  label: Text(_tabController.index == 1 ? 'Create Role' : 'Add Staff'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    textStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),

        if (errorMsg != null)
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.3)),
            ),
            child: Text(errorMsg, style: GoogleFonts.plusJakartaSans(color: const Color(0xFFDC2626), fontWeight: FontWeight.w600)),
          ),

        if (isInitialLoading)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: List.generate(
                3,
                (_) => Container(
                  height: 112,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                  ),
                ),
              ),
            ),
          )
        else
          _tabController.index == 0
              ? _buildStaffTab(accessState, surface, border, textPrimary, textMuted)
              : _buildRolesTab(accessState, surface, border, textPrimary, textMuted),
      ],
    ),
    );
  }

  Widget _buildStaffTab(AccessManagementState accessState, Color surface, Color border, Color textPrimary, Color textMuted) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final staffList = accessState.filteredStaff;

    Widget filterChip(String label, bool selected, VoidCallback onTap, {Color accent = const Color(0xFF059669)}) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? accent : subtleBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? accent : border),
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : textPrimary,
            ),
          ),
        ),
      );
    }

    String initials(String name) {
      final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.isEmpty) return 'ST';
      if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sleek Search & Segmented Filter Toolbar
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _staffSearchCtrl,
                    onChanged: (v) => _applyFilters(query: v),
                    onSubmitted: (v) => _applyFilters(query: v),
                    decoration: InputDecoration(
                      hintText: 'Search staff by name, email or phone...',
                      hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted),
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: textMuted),
                      filled: true,
                      fillColor: subtleBg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: border),
                      ),
                      suffixIcon: _staffSearchCtrl.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 17),
                              onPressed: () {
                                _staffSearchCtrl.clear();
                                _applyFilters(query: '');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                Container(width: 1, height: 24, color: border),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    filterChip('All Teams', accessState.roleFilter == 'ALL', () => _applyFilters(role: 'ALL')),
                    filterChip('Sales / Ops', accessState.roleFilter == 'ROLE_SALES_AGENT',
                        () => _applyFilters(role: 'ROLE_SALES_AGENT'), accent: const Color(0xFF2563EB)),
                    filterChip('Marketing', accessState.roleFilter == 'ROLE_MARKETING',
                        () => _applyFilters(role: 'ROLE_MARKETING'), accent: const Color(0xFF7C3AED)),
                  ],
                ),
                Container(width: 1, height: 24, color: border),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    filterChip('All Status', accessState.statusFilter == 'ALL', () => _applyFilters(status: 'ALL'),
                        accent: const Color(0xFF475569)),
                    filterChip('Active', accessState.statusFilter == 'ACTIVE', () => _applyFilters(status: 'ACTIVE'),
                        accent: const Color(0xFF059669)),
                    filterChip('Suspended', accessState.statusFilter == 'BLOCKED', () => _applyFilters(status: 'BLOCKED'),
                        accent: const Color(0xFFDC2626)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (staffList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Icon(Icons.group_off_rounded, size: 42, color: textMuted.withValues(alpha: 0.6)),
                  const SizedBox(height: 10),
                  Text('No team members match the current filters',
                      style: GoogleFonts.plusJakartaSans(fontSize: 14.5, fontWeight: FontWeight.w700, color: textPrimary)),
                  const SizedBox(height: 4),
                  Text('Try clearing filters or click "Add Staff" to onboard a new team member.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted)),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: staffList.length,
              itemBuilder: (_, i) {
                final u = staffList[i];
                final active = u['active'] == true;
                final fullName = (u['fullName'] ?? u['email'] ?? 'Staff Member').toString();
                final email = (u['email'] ?? '').toString();
                final phone = (u['phoneNumber'] ?? '').toString();
                final assignedRoles = (u['assignedRoles'] as List? ?? const [])
                    .whereType<Map>()
                    .map((e) => e['name'].toString())
                    .toList();
                final effectivePerms = (u['effectivePermissions'] as List? ?? const []).map((e) => e.toString()).toList();
                final scope = (u['effectiveDataScope'] ?? 'ALL').toString();
                final isMarketing = u['role'] == 'ROLE_MARKETING';
                final accent = isMarketing ? const Color(0xFF7C3AED) : const Color(0xFF2563EB);
                final statusColor = active ? const Color(0xFF059669) : const Color(0xFFDC2626);
                final previewPerms = effectivePerms.take(5).toList();
                final hiddenPerms = effectivePerms.skip(5).toList();
                final extraPermCount = hiddenPerms.length;
                final labelByKey = {
                  for (final p in accessState.catalogPerms) p['key'].toString(): p['label'].toString(),
                };

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: active ? accent : const Color(0xFFDC2626),
                            width: 4.5,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Monogram Avatar
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      accent.withValues(alpha: 0.18),
                                      accent.withValues(alpha: 0.08),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                                ),
                                child: Center(
                                  child: Text(
                                    initials(fullName),
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 5,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          fullName,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            color: textPrimary,
                                          ),
                                        ),
                                        _pill(isMarketing ? 'Marketing' : 'Sales / Ops', accent),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: statusColor.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                active ? 'Active' : 'Suspended',
                                                style: GoogleFonts.plusJakartaSans(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: statusColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        _pill('Scope: $scope', const Color(0xFF475569)),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 14,
                                      runSpacing: 4,
                                      children: [
                                        if (email.isNotEmpty)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.mail_outline_rounded, size: 13.5, color: textMuted),
                                              const SizedBox(width: 5),
                                              Text(email, style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted, fontWeight: FontWeight.w500)),
                                            ],
                                          ),
                                        if (phone.isNotEmpty)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.phone_outlined, size: 13.5, color: textMuted),
                                              const SizedBox(width: 5),
                                              Text(phone, style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted, fontWeight: FontWeight.w500)),
                                            ],
                                          ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.schedule_rounded, size: 13.5, color: textMuted),
                                            const SizedBox(width: 5),
                                            Text('Last login: ${_formatDateTime(u['lastLoginAt'])}',
                                                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted, fontWeight: FontWeight.w500)),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (_canManage)
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _openStaffProfile(u),
                                      icon: const Icon(Icons.person_outline_rounded, size: 15),
                                      label: const Text('Profile'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: textPrimary,
                                        side: BorderSide(color: border),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => _openEditStaffProfileDialog(u),
                                      icon: const Icon(Icons.edit_outlined, size: 15),
                                      label: const Text('Edit'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF2563EB),
                                        side: BorderSide(color: const Color(0xFF2563EB).withValues(alpha: 0.35)),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: () => _openManageStaffAccessDialog(u),
                                      icon: const Icon(Icons.tune_rounded, size: 15),
                                      label: const Text('Manage Access'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF059669),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        context.read<AccessManagementBloc>().add(ToggleStaffStatusRequested(
                                          staffId: u['id'].toString(),
                                          block: active,
                                          onSuccess: () => _toast(active ? 'Staff suspended & sessions revoked' : 'Staff reactivated'),
                                          onError: (err) => _toast('Status update failed: $err', isError: true),
                                        ));
                                      },
                                      icon: Icon(active ? Icons.block_rounded : Icons.check_circle_outline_rounded, size: 15),
                                      label: Text(active ? 'Suspend' : 'Activate'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: active ? const Color(0xFFDC2626) : const Color(0xFF059669),
                                        side: BorderSide(
                                          color: (active ? const Color(0xFFDC2626) : const Color(0xFF059669)).withValues(alpha: 0.35),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    if (_canDeleteStaff)
                                      OutlinedButton.icon(
                                        onPressed: () => _confirmDeleteStaff(u),
                                        icon: const Icon(Icons.delete_outline_rounded, size: 15),
                                        label: const Text('Delete'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: const Color(0xFFDC2626),
                                          side: BorderSide(color: const Color(0xFFDC2626).withValues(alpha: 0.35)),
                                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                          textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: subtleBg,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: border.withValues(alpha: 0.7)),
                            ),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ...assignedRoles.map((rn) => _pill('Role: $rn', const Color(0xFF0284C7))),
                                if (previewPerms.isEmpty)
                                  Text('No permissions assigned yet',
                                      style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted, fontStyle: FontStyle.italic))
                                else ...[
                                  ...previewPerms.map((p) => Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: surface,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: border),
                                        ),
                                        child: Text(
                                          labelByKey[p] ?? p.replaceAll('_', ' '),
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary,
                                          ),
                                        ),
                                      )),
                                  if (extraPermCount > 0)
                                    Tooltip(
                                      waitDuration: const Duration(milliseconds: 120),
                                      showDuration: const Duration(seconds: 6),
                                      preferBelow: false,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F172A),
                                        borderRadius: BorderRadius.circular(10),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.22),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      richMessage: TextSpan(
                                        children: [
                                          TextSpan(
                                            text: 'All ${effectivePerms.length} Effective Permissions\n',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF34D399),
                                            ),
                                          ),
                                          TextSpan(
                                            text: hiddenPerms
                                                .map((p) => '• ${labelByKey[p] ?? p.replaceAll('_', ' ')}')
                                                .join('\n'),
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white,
                                              height: 1.45,
                                            ),
                                          ),
                                        ],
                                      ),
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.help,
                                        child: _pill('+$extraPermCount more', const Color(0xFF059669)),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildRolesTab(AccessManagementState accessState, Color surface, Color border, Color textPrimary, Color textMuted) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final labelByKey = {
      for (final p in accessState.catalogPerms) p['key'].toString(): p['label'].toString(),
    };

    final q = _roleSearchCtrl.text.trim().toLowerCase();
    final rolesList = accessState.roles.where((r) {
      final isSystem = r['systemRole'] == true;
      if (_roleTypeFilter == 'SYSTEM' && !isSystem) return false;
      if (_roleTypeFilter == 'CUSTOM' && isSystem) return false;
      if (q.isNotEmpty) {
        final hay = '${r['name'] ?? ''} ${r['description'] ?? ''} ${r['code'] ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    Widget filterChip(String label, bool selected, VoidCallback onTap, {Color accent = const Color(0xFF059669)}) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? accent : subtleBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? accent : border),
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : textPrimary,
            ),
          ),
        ),
      );
    }

    IconData roleIcon(String name) {
      final n = name.toLowerCase();
      if (n.contains('marketing')) return Icons.campaign_rounded;
      if (n.contains('operation')) return Icons.settings_suggest_rounded;
      if (n.contains('inventory')) return Icons.warehouse_rounded;
      if (n.contains('product')) return Icons.category_rounded;
      if (n.contains('sales')) return Icons.trending_up_rounded;
      if (n.contains('support')) return Icons.support_agent_rounded;
      if (n.contains('read') || n.contains('analyst')) return Icons.analytics_rounded;
      return Icons.workspace_premium_rounded;
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sleek Search, Filter & Create Toolbar
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _roleSearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search roles by name or description...',
                          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted),
                          prefixIcon: Icon(Icons.search_rounded, size: 18, color: textMuted),
                          filled: true,
                          fillColor: subtleBg,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: border),
                          ),
                          suffixIcon: _roleSearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close_rounded, size: 17),
                                  onPressed: () {
                                    _roleSearchCtrl.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    Container(width: 1, height: 24, color: border),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        filterChip('All Roles', _roleTypeFilter == 'ALL', () => setState(() => _roleTypeFilter = 'ALL')),
                        filterChip('System Templates', _roleTypeFilter == 'SYSTEM',
                            () => setState(() => _roleTypeFilter = 'SYSTEM'),
                            accent: const Color(0xFF2563EB)),
                        filterChip('Custom Roles', _roleTypeFilter == 'CUSTOM',
                            () => setState(() => _roleTypeFilter = 'CUSTOM'),
                            accent: const Color(0xFF7C3AED)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (rolesList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Icon(Icons.workspaces_outline, size: 42, color: textMuted.withValues(alpha: 0.6)),
                  const SizedBox(height: 10),
                  Text('No roles match the current filter',
                      style: GoogleFonts.plusJakartaSans(fontSize: 14.5, fontWeight: FontWeight.w700, color: textPrimary)),
                  const SizedBox(height: 4),
                  Text('Try clearing the filter or create a new custom role.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted)),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: rolesList.length,
              itemBuilder: (_, i) {
                final r = rolesList[i];
                final isSystem = r['systemRole'] == true;
                final isActive = r['active'] != false;
                final name = r['name'].toString();
                final desc = (r['description'] ?? '').toString();
                final perms = (r['permissions'] as List? ?? const []).map((e) => e.toString()).toList();
                final assigned = (r['assignedUsers'] as num?)?.toInt() ?? 0;
                final scope = (r['dataScope'] ?? 'ALL').toString();
                final accent = isSystem ? const Color(0xFF2563EB) : const Color(0xFF7C3AED);
                final previewPerms = perms.take(6).toList();
                final hiddenPerms = perms.skip(6).toList();

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: isActive ? accent : const Color(0xFF94A3B8), width: 4.5)),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [accent.withValues(alpha: 0.18), accent.withValues(alpha: 0.07)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                                ),
                                child: Icon(roleIcon(name), size: 20, color: accent),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 5,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(name,
                                            style: GoogleFonts.plusJakartaSans(
                                                fontSize: 15, fontWeight: FontWeight.w800, color: textPrimary)),
                                        _pill(isSystem ? 'System Template' : 'Custom Role', accent),
                                        if (!isActive) _pill('Inactive', const Color(0xFFDC2626)),
                                        _pill('$assigned Staff', const Color(0xFF0284C7)),
                                        _pill('${perms.length} Permissions', const Color(0xFF059669)),
                                        _pill('Scope: ${scope.replaceAll('_', ' ')}', const Color(0xFF475569)),
                                      ],
                                    ),
                                    if (desc.isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(desc,
                                          style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12, color: textMuted, fontWeight: FontWeight.w500)),
                                    ],
                                  ],
                                ),
                              ),
                              if (_canManage)
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      onPressed: () => _openRoleEditor(existing: r),
                                      icon: const Icon(Icons.edit_outlined, size: 15),
                                      label: const Text('Edit Role'),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF059669),
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    if (!isSystem)
                                      Tooltip(
                                        message: assigned > 0
                                            ? 'Reassign $assigned staff member(s) before deleting'
                                            : 'Delete custom role',
                                        child: OutlinedButton.icon(
                                          onPressed: assigned > 0
                                              ? null
                                              : () {
                                                  context.read<AccessManagementBloc>().add(DeleteRoleRequested(
                                                    roleId: r['id'].toString(),
                                                    onSuccess: () => _toast('Custom role deleted'),
                                                    onError: (err) => _toast('Delete failed: $err', isError: true),
                                                  ));
                                                },
                                          icon: const Icon(Icons.delete_outline_rounded, size: 15),
                                          label: const Text('Delete'),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: const Color(0xFFDC2626),
                                            side: BorderSide(color: const Color(0xFFDC2626).withValues(alpha: 0.35)),
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                            textStyle: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: subtleBg,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: border.withValues(alpha: 0.7)),
                            ),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (previewPerms.isEmpty)
                                  Text('No permissions assigned yet',
                                      style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5, color: textMuted, fontStyle: FontStyle.italic))
                                else ...[
                                  ...previewPerms.map((p) => Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: surface,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: border),
                                        ),
                                        child: Text(
                                          labelByKey[p] ?? p.replaceAll('_', ' '),
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: textPrimary,
                                          ),
                                        ),
                                      )),
                                  if (hiddenPerms.isNotEmpty)
                                    Tooltip(
                                      waitDuration: const Duration(milliseconds: 120),
                                      showDuration: const Duration(seconds: 6),
                                      preferBelow: false,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F172A),
                                        borderRadius: BorderRadius.circular(10),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.22),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      richMessage: TextSpan(
                                        children: [
                                          TextSpan(
                                            text: 'Remaining ${hiddenPerms.length} Permissions\n',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF34D399),
                                            ),
                                          ),
                                          TextSpan(
                                            text: hiddenPerms
                                                .map((p) => '• ${labelByKey[p] ?? p.replaceAll('_', ' ')}')
                                                .join('\n'),
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white,
                                              height: 1.45,
                                            ),
                                          ),
                                        ],
                                      ),
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.help,
                                        child: _pill('+${hiddenPerms.length} more', const Color(0xFF059669)),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(text, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      );
}

class _ManageStaffAccessPage extends StatefulWidget {
  final Map<String, dynamic> staff;
  final List<Map<String, dynamic>> roles;
  final List<Map<String, dynamic>> catalogPerms;
  final List<Map<String, dynamic>> presets;
  final List<Map<String, dynamic>> dataScopes;
  final VoidCallback onCancel;
  final Future<void> Function(Map<String, dynamic> payload) onSave;

  const _ManageStaffAccessPage({
    required this.staff,
    required this.roles,
    required this.catalogPerms,
    required this.presets,
    required this.dataScopes,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<_ManageStaffAccessPage> createState() => _ManageStaffAccessPageState();
}

class _ManageStaffAccessPageState extends State<_ManageStaffAccessPage> {
  late final Set<String> _selectedRoleIds;
  late final Set<String> _directPerms;
  late final Set<String> _deniedPerms;
  late String _dataScope;
  final TextEditingController _reasonCtrl = TextEditingController();
  final TextEditingController _permSearchCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  late final Set<String> _initialRoleIds;
  late final Set<String> _initialDirectPerms;
  late final Set<String> _initialDeniedPerms;
  late final String _initialDataScope;

  @override
  void initState() {
    super.initState();
    _selectedRoleIds = Set<String>.from(
      (widget.staff['roleIds'] as List? ?? const []).map((e) => e.toString()),
    );
    _directPerms = Set<String>.from(
      (widget.staff['permissions'] as List? ?? const []).map((e) => e.toString()),
    );
    _deniedPerms = Set<String>.from(
      (widget.staff['deniedPermissions'] as List? ?? const []).map((e) => e.toString()),
    );
    _dataScope = (widget.staff['dataScope'] ?? 'ALL').toString();
    _initialRoleIds = Set<String>.from(_selectedRoleIds);
    _initialDirectPerms = Set<String>.from(_directPerms);
    _initialDeniedPerms = Set<String>.from(_deniedPerms);
    _initialDataScope = _dataScope;
  }

  bool get _hasUnsavedChanges {
    if (_dataScope != _initialDataScope) return true;
    if (_selectedRoleIds.length != _initialRoleIds.length || !_selectedRoleIds.containsAll(_initialRoleIds)) return true;
    if (_directPerms.length != _initialDirectPerms.length || !_directPerms.containsAll(_initialDirectPerms)) return true;
    if (_deniedPerms.length != _initialDeniedPerms.length || !_deniedPerms.containsAll(_initialDeniedPerms)) return true;
    return false;
  }

  IconData _moduleIcon(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return Icons.dashboard_rounded;
    if (m.contains('catalog') || m.contains('product')) return Icons.inventory_2_rounded;
    if (m.contains('user') || m.contains('seller')) return Icons.people_alt_rounded;
    if (m.contains('order')) return Icons.receipt_long_rounded;
    if (m.contains('lead') || m.contains('enquir')) return Icons.handshake_rounded;
    if (m.contains('marketing')) return Icons.campaign_rounded;
    if (m.contains('access') || m.contains('team')) return Icons.admin_panel_settings_rounded;
    return Icons.extension_rounded;
  }

  Color _moduleColor(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return const Color(0xFF0EA5E9);
    if (m.contains('catalog') || m.contains('product')) return const Color(0xFF059669);
    if (m.contains('user') || m.contains('seller')) return const Color(0xFF2563EB);
    if (m.contains('order')) return const Color(0xFFD97706);
    if (m.contains('lead') || m.contains('enquir')) return const Color(0xFF0D9488);
    if (m.contains('marketing')) return const Color(0xFF7C3AED);
    if (m.contains('access') || m.contains('team')) return const Color(0xFFDC2626);
    return const Color(0xFF475569);
  }

  IconData _roleIcon(String name) {
    final n = name.toLowerCase();
    if (n.contains('marketing')) return Icons.campaign_rounded;
    if (n.contains('operation')) return Icons.settings_suggest_rounded;
    if (n.contains('inventory')) return Icons.warehouse_rounded;
    if (n.contains('product')) return Icons.category_rounded;
    if (n.contains('sales')) return Icons.trending_up_rounded;
    if (n.contains('support')) return Icons.support_agent_rounded;
    if (n.contains('read') || n.contains('analyst')) return Icons.analytics_rounded;
    return Icons.workspace_premium_rounded;
  }

  IconData _scopeIcon(String key) {
    switch (key) {
      case 'ALL':
        return Icons.public_rounded;
      case 'ASSIGNED_ONLY':
        return Icons.assignment_ind_rounded;
      case 'OWN_ONLY':
        return Icons.person_pin_rounded;
      case 'SPECIFIC_SELLERS':
        return Icons.storefront_rounded;
      default:
        return Icons.shield_rounded;
    }
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _permSearchCtrl.dispose();
    super.dispose();
  }

  Map<String, List<Map<String, dynamic>>> _groupedCatalog() {
    final q = _permSearchCtrl.text.trim().toLowerCase();
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final p in widget.catalogPerms) {
      if (q.isNotEmpty) {
        final hay = '${p['module']} ${p['label']} ${p['key']} ${p['description']}'.toLowerCase();
        if (!hay.contains(q)) continue;
      }
      final mod = (p['module'] ?? 'General').toString();
      grouped.putIfAbsent(mod, () => <Map<String, dynamic>>[]).add(p);
    }
    return grouped;
  }

  Set<String> _computeEffective() {
    final out = <String>{..._directPerms};
    for (final r in widget.roles) {
      if (r['active'] != false && _selectedRoleIds.contains(r['id'].toString())) {
        out.addAll((r['permissions'] as List? ?? const []).map((e) => e.toString()));
      }
    }
    if (out.contains('CATALOG_MANAGE')) out.addAll(['CATALOG_VIEW', 'CATALOG_PUBLISH']);
    if (out.contains('ORDERS_MANAGE')) out.addAll(['ORDERS_VIEW', 'ORDERS_CANCEL']);
    if (out.contains('LEADS_MANAGE')) out.add('LEADS_VIEW');
    if (out.contains('USERS_CUSTOMERS_MANAGE')) out.add('USERS_CUSTOMERS_VIEW');
    if (out.contains('USERS_SELLERS_MANAGE')) out.add('USERS_SELLERS_VIEW');
    if (out.contains('ACCESS_MANAGE')) out.add('ACCESS_VIEW');
    out.removeAll(_deniedPerms);
    return out;
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'roleIds': _selectedRoleIds.toList(),
        'permissions': _directPerms.toList(),
        'deniedPermissions': _deniedPerms.toList(),
        'dataScope': _dataScope,
        'reason': _reasonCtrl.text.trim(),
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(text, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final fullName = (widget.staff['fullName'] ?? widget.staff['email'] ?? 'Staff').toString();
    final email = (widget.staff['email'] ?? '').toString();
    final isMarketing = widget.staff['role'] == 'ROLE_MARKETING';
    final accent = isMarketing ? const Color(0xFF7C3AED) : const Color(0xFF2563EB);
    final active = widget.staff['active'] == true;
    final effective = _computeEffective();
    final sensitiveCount = effective
        .where((k) => widget.catalogPerms.any((p) => p['key'] == k && p['sensitive'] == true))
        .length;
    final grouped = _groupedCatalog();
    final allGrouped = <String, List<Map<String, dynamic>>>{};
    for (final p in widget.catalogPerms) {
      allGrouped.putIfAbsent((p['module'] ?? 'General').toString(), () => []).add(p);
    }

    final scopes = widget.dataScopes.isNotEmpty
        ? widget.dataScopes
        : [
            {'key': 'ALL', 'label': 'All Records', 'description': 'Access all records across permitted modules'},
            {'key': 'ASSIGNED_ONLY', 'label': 'Assigned Only', 'description': 'Only records assigned to this staff member'},
            {'key': 'OWN_ONLY', 'label': 'Own Records Only', 'description': 'Only records created by this staff member'},
            {'key': 'SPECIFIC_SELLERS', 'label': 'Specific Sellers', 'description': 'Restricted to explicitly selected sellers'},
          ];

    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? 'ST'
        : (parts.length == 1
            ? parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase()
            : '${parts.first[0]}${parts.last[0]}'.toUpperCase());

    Widget sectionCard({
      required String stepNum,
      required IconData icon,
      required Color iconColor,
      required String title,
      required String subtitle,
      required Widget child,
      Widget? trailing,
    }) =>
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 14),
                decoration: BoxDecoration(
                  color: subtleBg.withValues(alpha: isDark ? 0.55 : 0.75),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                  border: Border(bottom: BorderSide(color: border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: iconColor.withValues(alpha: 0.25)),
                      ),
                      child: Icon(icon, size: 17, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: iconColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'STEP $stepNum',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: iconColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(title,
                                    style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 12),
                      trailing,
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: child,
              ),
            ],
          ),
        );

    final labelByKey = {
      for (final p in widget.catalogPerms) p['key'].toString(): p['label'].toString(),
    };
    final allViewKeys = widget.catalogPerms
        .where((p) => p['key'].toString().endsWith('_VIEW'))
        .map((p) => p['key'].toString())
        .toList();
    final allOperationalKeys = widget.catalogPerms
        .where((p) => !p['key'].toString().startsWith('ACCESS_'))
        .map((p) => p['key'].toString())
        .toList();
    final totalCatalogCount = widget.catalogPerms.isEmpty ? 1 : widget.catalogPerms.length;
    final coveragePct = (effective.length / totalCatalogCount).clamp(0.0, 1.0);

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // STEP 1: Role Templates as modern selectable cards
        sectionCard(
          stepNum: '1',
          icon: Icons.workspaces_rounded,
          iconColor: const Color(0xFF2563EB),
          title: 'Assigned Role Templates',
          subtitle: 'Combine one or more role templates — hover any card to inspect its bundled permissions.',
          trailing: _selectedRoleIds.isNotEmpty
              ? TextButton.icon(
                  onPressed: () => setState(() => _selectedRoleIds.clear()),
                  icon: const Icon(Icons.close_rounded, size: 15, color: Color(0xFFDC2626)),
                  label: Text('Clear Roles (${_selectedRoleIds.length})',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                )
              : null,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: widget.roles.where((r) => r['active'] != false).map((r) {
              final id = r['id'].toString();
              final name = r['name'].toString();
              final desc = (r['description'] ?? '').toString();
              final selected = _selectedRoleIds.contains(id);
              final rolePerms = (r['permissions'] as List? ?? const []).map((e) => e.toString()).toList();
              final tooltipLines = rolePerms.map((k) => '• ${labelByKey[k] ?? k.replaceAll('_', ' ')}').join('\n');
              return Tooltip(
                waitDuration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(10),
                ),
                richMessage: TextSpan(
                  children: [
                    TextSpan(
                      text: '$name (${rolePerms.length} permissions)\n',
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5, fontWeight: FontWeight.w800, color: const Color(0xFF60A5FA)),
                    ),
                    TextSpan(
                      text: tooltipLines.isEmpty ? 'No permissions' : tooltipLines,
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5, fontWeight: FontWeight.w500, color: Colors.white, height: 1.45),
                    ),
                  ],
                ),
                child: InkWell(
                  onTap: () => setState(() {
                    if (selected) {
                      _selectedRoleIds.remove(id);
                    } else {
                      _selectedRoleIds.add(id);
                    }
                  }),
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 215,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFF2563EB).withValues(alpha: isDark ? 0.18 : 0.07)
                          : subtleBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? const Color(0xFF2563EB) : border,
                        width: selected ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: (selected ? const Color(0xFF2563EB) : textMuted).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(_roleIcon(name),
                                  size: 15, color: selected ? const Color(0xFF2563EB) : textMuted),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? const Color(0xFF1D4ED8) : textPrimary,
                                ),
                              ),
                            ),
                            Icon(
                              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                              size: 17,
                              color: selected ? const Color(0xFF2563EB) : border,
                            ),
                          ],
                        ),
                        if (desc.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted, height: 1.3),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: (selected ? const Color(0xFF2563EB) : const Color(0xFF64748B)).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${rolePerms.length} permissions',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: selected ? const Color(0xFF2563EB) : textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // STEP 2: Custom Module Permissions Matrix
        sectionCard(
          stepNum: '2',
          icon: Icons.tune_rounded,
          iconColor: const Color(0xFF059669),
          title: 'Custom Module Permissions',
          subtitle: 'Fine-tune access per module. Click to toggle direct grant, or long-press to explicitly deny.',
          trailing: SizedBox(
            width: 220,
            child: TextField(
              controller: _permSearchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Filter permissions...',
                hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
                prefixIcon: Icon(Icons.search_rounded, size: 16, color: textMuted),
                isDense: true,
                filled: true,
                fillColor: surface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: border)),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Full-width Legend + Quick Action Toolbar
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: subtleBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border.withValues(alpha: 0.75)),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _legendDot(const Color(0xFF059669), 'Direct Grant', textMuted),
                        _legendDot(const Color(0xFF0284C7), 'Inherited via Role', textMuted),
                        _legendDot(const Color(0xFFD97706), 'Sensitive', textMuted),
                        _legendDot(const Color(0xFFDC2626), 'Long-press to Deny', textMuted),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _directPerms
                              ..clear()
                              ..addAll(allViewKeys);
                            _deniedPerms.clear();
                          }),
                          icon: const Icon(Icons.visibility_outlined, size: 14),
                          label: const Text('Read-Only All'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textPrimary,
                            backgroundColor: surface,
                            side: BorderSide(color: border),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _directPerms
                              ..clear()
                              ..addAll(allOperationalKeys);
                            _deniedPerms.clear();
                          }),
                          icon: const Icon(Icons.done_all_rounded, size: 14),
                          label: const Text('Grant All Ops'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF059669),
                            backgroundColor: surface,
                            side: BorderSide(color: const Color(0xFF059669).withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_directPerms.isNotEmpty || _deniedPerms.isNotEmpty)
                          TextButton(
                            onPressed: () => setState(() {
                              _directPerms.clear();
                              _deniedPerms.clear();
                            }),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text('Clear Custom',
                                style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ...grouped.entries.map((entry) {
                final modColor = _moduleColor(entry.key);
                final modKeys = entry.value.map((p) => p['key'].toString()).toList();
                final activeInModCount = modKeys.where(effective.contains).length;
                final allDirectSelected = modKeys.every(_directPerms.contains);
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: activeInModCount > 0 ? modColor.withValues(alpha: 0.3) : border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: modColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(_moduleIcon(entry.key), size: 14, color: modColor),
                          ),
                          const SizedBox(width: 9),
                          Text(entry.key,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13, fontWeight: FontWeight.w800, color: textPrimary)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (activeInModCount > 0 ? modColor : textMuted).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$activeInModCount / ${modKeys.length}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: activeInModCount > 0 ? modColor : textMuted,
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setState(() {
                              if (allDirectSelected) {
                                _directPerms.removeAll(modKeys);
                              } else {
                                _directPerms.addAll(modKeys);
                                _deniedPerms.removeAll(modKeys);
                              }
                            }),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              allDirectSelected ? 'Clear Module' : 'Select All',
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: allDirectSelected ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: entry.value.map((p) {
                          final key = p['key'].toString();
                          final label = p['label'].toString();
                          final sensitive = p['sensitive'] == true;
                          final isDirect = _directPerms.contains(key);
                          final isDenied = _deniedPerms.contains(key);
                          final inherited = !isDirect && !isDenied && effective.contains(key);

                          Color bgColor = surface;
                          Color bdColor = border;
                          Color fgColor = textPrimary;
                          if (isDenied) {
                            bgColor = const Color(0xFFDC2626).withValues(alpha: 0.1);
                            bdColor = const Color(0xFFDC2626).withValues(alpha: 0.45);
                            fgColor = const Color(0xFFDC2626);
                          } else if (isDirect) {
                            bgColor = const Color(0xFF059669).withValues(alpha: 0.13);
                            bdColor = const Color(0xFF059669);
                            fgColor = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
                          } else if (inherited) {
                            bgColor = const Color(0xFF0284C7).withValues(alpha: 0.1);
                            bdColor = const Color(0xFF0284C7).withValues(alpha: 0.4);
                            fgColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1);
                          }

                          return Tooltip(
                            waitDuration: const Duration(milliseconds: 160),
                            message:
                                '${p['description'] ?? ''}\n${inherited ? 'Inherited from assigned role • ' : ''}Click to toggle • Long-press to Explicit Deny',
                            child: GestureDetector(
                              onLongPress: () => setState(() {
                                if (isDenied) {
                                  _deniedPerms.remove(key);
                                } else {
                                  _deniedPerms.add(key);
                                  _directPerms.remove(key);
                                }
                              }),
                              child: InkWell(
                                onTap: () => setState(() {
                                  _deniedPerms.remove(key);
                                  if (isDirect) {
                                    _directPerms.remove(key);
                                  } else {
                                    _directPerms.add(key);
                                  }
                                }),
                                borderRadius: BorderRadius.circular(9),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 130),
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: bgColor,
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: bdColor, width: isDirect ? 1.4 : 1),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isDenied)
                                        const Padding(
                                          padding: EdgeInsets.only(right: 5),
                                          child: Icon(Icons.block_rounded, size: 14, color: Color(0xFFDC2626)),
                                        )
                                      else if (isDirect)
                                        Padding(
                                          padding: const EdgeInsets.only(right: 5),
                                          child: Icon(Icons.check_rounded, size: 14, color: fgColor),
                                        )
                                      else if (inherited)
                                        Padding(
                                          padding: const EdgeInsets.only(right: 5),
                                          child: Icon(Icons.workspaces_outline, size: 13.5, color: fgColor),
                                        ),
                                      if (sensitive && !isDenied)
                                        const Padding(
                                          padding: EdgeInsets.only(right: 4),
                                          child: Icon(Icons.shield_outlined, size: 13, color: Color(0xFFD97706)),
                                        ),
                                      Text(
                                        label,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 12,
                                          fontWeight: isDirect || inherited ? FontWeight.w700 : FontWeight.w600,
                                          color: fgColor,
                                          decoration: isDenied ? TextDecoration.lineThrough : null,
                                        ),
                                      ),
                                      if (inherited) ...[
                                        const SizedBox(width: 5),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0284C7).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            'ROLE',
                                            style: GoogleFonts.plusJakartaSans(
                                                fontSize: 9, fontWeight: FontWeight.w800, color: fgColor),
                                          ),
                                        ),
                                      ],
                                      if (isDenied) ...[
                                        const SizedBox(width: 5),
                                        Text('DENIED',
                                            style: GoogleFonts.plusJakartaSans(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: const Color(0xFFDC2626))),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),

        // STEP 3: Data Access Scope
        sectionCard(
          stepNum: '3',
          icon: Icons.security_rounded,
          iconColor: const Color(0xFF7C3AED),
          title: 'Data Access Scope',
          subtitle: 'Control which records this staff member is allowed to see inside permitted modules.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: scopes.map((sc) {
                  final key = sc['key'].toString();
                  final selected = _dataScope == key;
                  return InkWell(
                    onTap: () => setState(() => _dataScope = key),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 225,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF059669).withValues(alpha: isDark ? 0.16 : 0.07)
                            : subtleBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? const Color(0xFF059669) : border,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: (selected ? const Color(0xFF059669) : textMuted).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(_scopeIcon(key),
                                    size: 15, color: selected ? const Color(0xFF059669) : textMuted),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(sc['label'].toString(),
                                    style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              ),
                              Icon(
                                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                size: 17,
                                color: selected ? const Color(0xFF059669) : border,
                              ),
                            ],
                          ),
                          if ((sc['description'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(sc['description'].toString(),
                                style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted, height: 1.35)),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Change Note (optional)',
                  hintText: 'e.g. Updated permissions for festival sale operations',
                  prefixIcon: Icon(Icons.notes_rounded, size: 17, color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final rightPreview = Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.35)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF059669).withValues(alpha: 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Executive Dark-Green Accent Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF064E3B), Color(0xFF047857)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.verified_user_rounded, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text('Effective Access Preview',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Applies live to active sessions immediately after saving.',
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5, color: Colors.white.withValues(alpha: 0.8))),
                const SizedBox(height: 12),
                // Coverage Progress Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Permission Coverage',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.85))),
                    Text('${effective.length} / ${widget.catalogPerms.length}',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: coveragePct,
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Compact 3-Metric Strip
                Row(
                  children: [
                    Expanded(child: _miniStat('Active', '${effective.length}', const Color(0xFF059669), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _miniStat('Sensitive', '$sensitiveCount', const Color(0xFFD97706), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _miniStat('Denied', '${_deniedPerms.length}', const Color(0xFFDC2626), subtleBg, border, textMuted)),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Icon(_scopeIcon(_dataScope), size: 14, color: const Color(0xFF2563EB)),
                      const SizedBox(width: 7),
                      Text('Scope: ', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted, fontWeight: FontWeight.w600)),
                      Expanded(
                        child: Text(_dataScope.replaceAll('_', ' '),
                            style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5, fontWeight: FontWeight.w800, color: textPrimary)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Divider(color: border, height: 1),
                const SizedBox(height: 12),
                if (effective.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.25)),
                    ),
                    child: Text('No permissions granted — this user will not be able to access any module.',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 12, color: const Color(0xFFDC2626), fontWeight: FontWeight.w600)),
                  )
                else
                  ...allGrouped.entries.map((entry) {
                    final activeInMod = entry.value.where((p) => effective.contains(p['key'].toString())).toList();
                    if (activeInMod.isEmpty) return const SizedBox.shrink();
                    final modColor = _moduleColor(entry.key);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: modColor, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(entry.key,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12, fontWeight: FontWeight.w800, color: textPrimary)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: activeInMod
                                .map((p) => _pill(
                                      p['label'].toString(),
                                      p['sensitive'] == true ? const Color(0xFFD97706) : const Color(0xFF059669),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: const Text('Save Access Policy'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _saving ? null : widget.onCancel,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Premium Identity Top Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                  : [Colors.white, const Color(0xFFF0FDF4).withValues(alpha: 0.65)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving ? null : widget.onCancel,
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: const Text('Back to Team'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: border),
                      backgroundColor: surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0.08)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Center(
                      child: Text(initials,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 15, fontWeight: FontWeight.w800, color: accent)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(fullName,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16.5, fontWeight: FontWeight.w800, color: textPrimary)),
                          _pill(isMarketing ? 'Marketing' : 'Sales / Ops', accent),
                          _pill(active ? 'Active' : 'Suspended',
                              active ? const Color(0xFF059669) : const Color(0xFFDC2626)),
                          if (_hasUnsavedChanges) _pill('Unsaved Changes', const Color(0xFFD97706)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(email, style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted)),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 17),
                label: const Text('Save Access Policy'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),

        if (_error != null)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.3)),
            ),
            child: Text(_error!,
                style: GoogleFonts.plusJakartaSans(color: const Color(0xFFDC2626), fontWeight: FontWeight.w600)),
          ),

        Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: leftColumn),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: rightPreview),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rightPreview,
                  const SizedBox(height: 16),
                  leftColumn,
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label, Color textMuted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w600, color: textMuted)),
      ],
    );
  }

  Widget _miniStat(String label, String value, Color color, Color bg, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(value, style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 1),
          Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted)),
        ],
      ),
    );
  }
}

class _StaffProfilePage extends StatelessWidget {
  final Map<String, dynamic> staff;
  final List<Map<String, dynamic>> catalogPerms;
  final bool canManage;
  final String Function(dynamic) formatDateTime;
  final VoidCallback onBack;
  final VoidCallback onEditProfile;
  final VoidCallback onManageAccess;
  final VoidCallback onToggleStatus;
  final VoidCallback? onDelete;
  final void Function(String label, String value) onCopy;

  const _StaffProfilePage({
    required this.staff,
    required this.catalogPerms,
    required this.canManage,
    required this.formatDateTime,
    required this.onBack,
    required this.onEditProfile,
    required this.onManageAccess,
    required this.onToggleStatus,
    this.onDelete,
    required this.onCopy,
  });

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(text, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      );

  IconData _moduleIcon(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return Icons.dashboard_rounded;
    if (m.contains('catalog') || m.contains('product')) return Icons.inventory_2_rounded;
    if (m.contains('user') || m.contains('seller')) return Icons.people_alt_rounded;
    if (m.contains('order')) return Icons.receipt_long_rounded;
    if (m.contains('lead') || m.contains('enquir')) return Icons.handshake_rounded;
    if (m.contains('marketing')) return Icons.campaign_rounded;
    if (m.contains('access') || m.contains('team')) return Icons.admin_panel_settings_rounded;
    return Icons.extension_rounded;
  }

  Color _moduleColor(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return const Color(0xFF0EA5E9);
    if (m.contains('catalog') || m.contains('product')) return const Color(0xFF059669);
    if (m.contains('user') || m.contains('seller')) return const Color(0xFF2563EB);
    if (m.contains('order')) return const Color(0xFFD97706);
    if (m.contains('lead') || m.contains('enquir')) return const Color(0xFF0D9488);
    if (m.contains('marketing')) return const Color(0xFF7C3AED);
    if (m.contains('access') || m.contains('team')) return const Color(0xFFDC2626);
    return const Color(0xFF475569);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final active = staff['active'] == true;
    final id = (staff['id'] ?? '').toString();
    final fullName = (staff['fullName'] ?? staff['email'] ?? 'Staff Member').toString();
    final email = (staff['email'] ?? '').toString();
    final phone = (staff['phoneNumber'] ?? '').toString();
    final isMarketing = staff['role'] == 'ROLE_MARKETING';
    final accent = isMarketing ? const Color(0xFF7C3AED) : const Color(0xFF2563EB);
    final statusColor = active ? const Color(0xFF059669) : const Color(0xFFDC2626);
    final scope = (staff['effectiveDataScope'] ?? 'ALL').toString();
    final assignedRoles = (staff['assignedRoles'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final effectivePerms = (staff['effectivePermissions'] as List? ?? const []).map((e) => e.toString()).toSet();
    final deniedPerms = (staff['deniedPermissions'] as List? ?? const []).map((e) => e.toString()).toSet();
    final sensitiveCount = effectivePerms
        .where((k) => catalogPerms.any((p) => p['key'] == k && p['sensitive'] == true))
        .length;
    final totalCatalog = catalogPerms.isEmpty ? 1 : catalogPerms.length;
    final coveragePct = (effectivePerms.length / totalCatalog).clamp(0.0, 1.0);

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final p in catalogPerms) {
      grouped.putIfAbsent((p['module'] ?? 'General').toString(), () => []).add(p);
    }

    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? 'ST'
        : (parts.length == 1
            ? parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase()
            : '${parts.first[0]}${parts.last[0]}'.toUpperCase());

    Widget sectionCard({
      required IconData icon,
      required Color iconColor,
      required String title,
      required String subtitle,
      required Widget child,
      Widget? trailing,
    }) =>
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 13),
                decoration: BoxDecoration(
                  color: subtleBg.withValues(alpha: isDark ? 0.55 : 0.75),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                  border: Border(bottom: BorderSide(color: border)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: iconColor.withValues(alpha: 0.25)),
                      ),
                      child: Icon(icon, size: 16, color: iconColor),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary)),
                          Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
                        ],
                      ),
                    ),
                    if (trailing != null) trailing,
                  ],
                ),
              ),
              Padding(padding: const EdgeInsets.all(18), child: child),
            ],
          ),
        );

    Widget infoTile(IconData icon, String label, String value, {bool copyable = false}) => Container(
          width: 245,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: subtleBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border),
                ),
                child: Icon(icon, size: 15, color: textMuted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5, fontWeight: FontWeight.w700, color: textMuted)),
                    const SizedBox(height: 2),
                    Text(
                      value.isEmpty ? '—' : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5, fontWeight: FontWeight.w700, color: textPrimary),
                    ),
                  ],
                ),
              ),
              if (copyable && value.isNotEmpty)
                IconButton(
                  tooltip: 'Copy $label',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.copy_rounded, size: 14, color: textMuted),
                  onPressed: () => onCopy(label, value),
                ),
            ],
          ),
        );

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionCard(
          icon: Icons.badge_rounded,
          iconColor: const Color(0xFF2563EB),
          title: 'Account & Contact Information',
          subtitle: 'Staff identity, login credentials metadata & workspace details',
          trailing: canManage
              ? OutlinedButton.icon(
                  onPressed: onEditProfile,
                  icon: const Icon(Icons.edit_outlined, size: 14),
                  label: const Text('Edit Details'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                )
              : null,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              infoTile(Icons.mail_outline_rounded, 'Email Address', email, copyable: true),
              infoTile(Icons.phone_outlined, 'Phone Number', phone, copyable: true),
              infoTile(Icons.login_rounded, 'Portal Login', isMarketing ? 'Marketing Portal' : 'Sales / Ops Portal'),
              infoTile(Icons.security_rounded, 'Data Scope', scope.replaceAll('_', ' ')),
              infoTile(Icons.schedule_rounded, 'Last Login', formatDateTime(staff['lastLoginAt'])),
              infoTile(Icons.calendar_today_rounded, 'Account Created', formatDateTime(staff['createdAt'])),
              if (id.isNotEmpty) infoTile(Icons.fingerprint_rounded, 'Staff ID', id, copyable: true),
            ],
          ),
        ),

        sectionCard(
          icon: Icons.workspaces_rounded,
          iconColor: const Color(0xFF7C3AED),
          title: 'Assigned Role Templates',
          subtitle: 'Reusable permission bundles linked to this staff account',
          child: assignedRoles.isEmpty
              ? Text('No role templates assigned — using direct custom permissions only.',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted))
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: assignedRoles.map((r) {
                    final rName = (r['name'] ?? 'Role').toString();
                    final rCode = (r['code'] ?? '').toString();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF0284C7)),
                          const SizedBox(width: 7),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(rName,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              if (rCode.isNotEmpty)
                                Text(rCode,
                                    style: GoogleFonts.jetBrainsMono(fontSize: 10, color: textMuted)),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),

        sectionCard(
          icon: Icons.grid_view_rounded,
          iconColor: const Color(0xFF059669),
          title: 'Effective Permissions (${effectivePerms.length})',
          subtitle: 'Resolved module-level permissions currently enforced across all backend APIs',
          trailing: canManage
              ? ElevatedButton.icon(
                  onPressed: onManageAccess,
                  icon: const Icon(Icons.tune_rounded, size: 14),
                  label: const Text('Modify Permissions'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                )
              : null,
          child: effectivePerms.isEmpty
              ? Text('No active permissions granted to this staff member.',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5, color: const Color(0xFFDC2626), fontWeight: FontWeight.w600))
              : Column(
                  children: grouped.entries.map((entry) {
                    final activeInMod = entry.value.where((p) => effectivePerms.contains(p['key'].toString())).toList();
                    if (activeInMod.isEmpty) return const SizedBox.shrink();
                    final modColor = _moduleColor(entry.key);
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: subtleBg,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: modColor.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: modColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(_moduleIcon(entry.key), size: 13, color: modColor),
                              ),
                              const SizedBox(width: 8),
                              Text(entry.key,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              const SizedBox(width: 8),
                              _pill('${activeInMod.length} / ${entry.value.length}', modColor),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: activeInMod
                                .map((p) => _pill(
                                      p['label'].toString(),
                                      p['sensitive'] == true ? const Color(0xFFD97706) : const Color(0xFF059669),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );

    final rightSummary = Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: active
                    ? const [Color(0xFF064E3B), Color(0xFF047857)]
                    : const [Color(0xFF7F1D1D), Color(0xFFB91C1C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(active ? Icons.verified_user_rounded : Icons.block_rounded,
                        size: 18, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(active ? 'Account Active' : 'Account Suspended',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  active
                      ? 'Authorized to sign in and access permitted modules.'
                      : 'Login blocked & active sessions revoked automatically.',
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5, color: Colors.white.withValues(alpha: 0.85)),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Permission Coverage',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11, color: Colors.white.withValues(alpha: 0.85))),
                    Text('${effectivePerms.length} / ${catalogPerms.length}',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: coveragePct,
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _statBox('Active', '${effectivePerms.length}', const Color(0xFF059669), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _statBox('Sensitive', '$sensitiveCount', const Color(0xFFD97706), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _statBox('Denied', '${deniedPerms.length}', const Color(0xFFDC2626), subtleBg, border, textMuted)),
                  ],
                ),
                if (canManage) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onManageAccess,
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: const Text('Manage Access'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onEditProfile,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit Profile & Email'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onToggleStatus,
                      icon: Icon(active ? Icons.block_rounded : Icons.check_circle_outline_rounded, size: 16),
                      label: Text(active ? 'Suspend Account' : 'Reactivate Account'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: active ? const Color(0xFFDC2626) : const Color(0xFF059669),
                        side: BorderSide(
                          color: (active ? const Color(0xFFDC2626) : const Color(0xFF059669)).withValues(alpha: 0.4),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  if (onDelete != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: onDelete,
                        icon: const Icon(Icons.delete_outline_rounded, size: 16),
                        label: const Text('Delete Account'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          side: BorderSide(color: const Color(0xFFDC2626).withValues(alpha: 0.4)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Profile Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                  : [Colors.white, accent.withValues(alpha: 0.05)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: const Text('Back to Team'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: border),
                      backgroundColor: surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0.08)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Center(
                      child: Text(initials,
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 16, fontWeight: FontWeight.w800, color: accent)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(fullName,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 17, fontWeight: FontWeight.w800, color: textPrimary)),
                          _pill(isMarketing ? 'Marketing' : 'Sales / Ops', accent),
                          _pill(active ? 'Active' : 'Suspended', statusColor),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(email, style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted)),
                    ],
                  ),
                ],
              ),
              if (canManage)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onEditProfile,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit Profile'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF2563EB),
                        side: BorderSide(color: const Color(0xFF2563EB).withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: onManageAccess,
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Manage Access'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: leftColumn),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: rightSummary),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rightSummary,
                  const SizedBox(height: 16),
                  leftColumn,
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _statBox(String label, String value, Color color, Color bg, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(value, style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 1),
          Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted)),
        ],
      ),
    );
  }
}

class _RoleEditorPage extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<Map<String, dynamic>> catalogPerms;
  final List<Map<String, dynamic>> dataScopes;
  final VoidCallback onCancel;
  final Future<void> Function(Map<String, dynamic> body) onSave;

  const _RoleEditorPage({
    required this.existing,
    required this.catalogPerms,
    required this.dataScopes,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<_RoleEditorPage> createState() => _RoleEditorPageState();
}

class _RoleEditorPageState extends State<_RoleEditorPage> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  final TextEditingController _permSearchCtrl = TextEditingController();
  late final Set<String> _selectedPerms;
  late String _dataScope;
  late bool _active;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;
  bool get _isSystem => widget.existing?['systemRole'] == true;
  int get _assignedUsers => (widget.existing?['assignedUsers'] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?['name']?.toString() ?? '');
    _descCtrl = TextEditingController(text: widget.existing?['description']?.toString() ?? '');
    _selectedPerms = Set<String>.from(
      (widget.existing?['permissions'] as List? ?? const []).map((e) => e.toString()),
    );
    _dataScope = (widget.existing?['dataScope'] ?? 'ALL').toString();
    _active = widget.existing?['active'] != false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _permSearchCtrl.dispose();
    super.dispose();
  }

  IconData _moduleIcon(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return Icons.dashboard_rounded;
    if (m.contains('catalog') || m.contains('product')) return Icons.inventory_2_rounded;
    if (m.contains('user') || m.contains('seller')) return Icons.people_alt_rounded;
    if (m.contains('order')) return Icons.receipt_long_rounded;
    if (m.contains('lead') || m.contains('enquir')) return Icons.handshake_rounded;
    if (m.contains('marketing')) return Icons.campaign_rounded;
    if (m.contains('access') || m.contains('team')) return Icons.admin_panel_settings_rounded;
    return Icons.extension_rounded;
  }

  Color _moduleColor(String mod) {
    final m = mod.toLowerCase();
    if (m.contains('dashboard')) return const Color(0xFF0EA5E9);
    if (m.contains('catalog') || m.contains('product')) return const Color(0xFF059669);
    if (m.contains('user') || m.contains('seller')) return const Color(0xFF2563EB);
    if (m.contains('order')) return const Color(0xFFD97706);
    if (m.contains('lead') || m.contains('enquir')) return const Color(0xFF0D9488);
    if (m.contains('marketing')) return const Color(0xFF7C3AED);
    if (m.contains('access') || m.contains('team')) return const Color(0xFFDC2626);
    return const Color(0xFF475569);
  }

  IconData _scopeIcon(String key) {
    switch (key) {
      case 'ALL':
        return Icons.public_rounded;
      case 'ASSIGNED_ONLY':
        return Icons.assignment_ind_rounded;
      case 'OWN_ONLY':
        return Icons.person_pin_rounded;
      case 'SPECIFIC_SELLERS':
        return Icons.storefront_rounded;
      default:
        return Icons.shield_rounded;
    }
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(text, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w800, color: color)),
      );

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Role name is required.');
      return;
    }
    if (_selectedPerms.isEmpty) {
      setState(() => _error = 'Select at least one permission for this role.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave({
        'name': name,
        'description': _descCtrl.text.trim(),
        'active': _active,
        'dataScope': _dataScope,
        'permissions': _selectedPerms.toList(),
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = _isSystem ? const Color(0xFF2563EB) : const Color(0xFF7C3AED);

    final q = _permSearchCtrl.text.trim().toLowerCase();
    final grouped = <String, List<Map<String, dynamic>>>{};
    final allGrouped = <String, List<Map<String, dynamic>>>{};
    for (final p in widget.catalogPerms) {
      final mod = (p['module'] ?? 'General').toString();
      allGrouped.putIfAbsent(mod, () => []).add(p);
      if (q.isNotEmpty) {
        final hay = '${p['module']} ${p['label']} ${p['key']} ${p['description']}'.toLowerCase();
        if (!hay.contains(q)) continue;
      }
      grouped.putIfAbsent(mod, () => []).add(p);
    }

    final allViewKeys = widget.catalogPerms
        .where((p) => p['key'].toString().endsWith('_VIEW'))
        .map((p) => p['key'].toString())
        .toList();
    final allOperationalKeys = widget.catalogPerms
        .where((p) => !p['key'].toString().startsWith('ACCESS_'))
        .map((p) => p['key'].toString())
        .toList();
    final sensitiveCount = _selectedPerms
        .where((k) => widget.catalogPerms.any((p) => p['key'] == k && p['sensitive'] == true))
        .length;
    final totalCatalog = widget.catalogPerms.isEmpty ? 1 : widget.catalogPerms.length;
    final coveragePct = (_selectedPerms.length / totalCatalog).clamp(0.0, 1.0);

    final scopes = widget.dataScopes.isNotEmpty
        ? widget.dataScopes
        : [
            {'key': 'ALL', 'label': 'All Records', 'description': 'Access all records across permitted modules'},
            {'key': 'ASSIGNED_ONLY', 'label': 'Assigned Only', 'description': 'Only records assigned to this staff member'},
            {'key': 'OWN_ONLY', 'label': 'Own Records Only', 'description': 'Only records created by this staff member'},
            {'key': 'SPECIFIC_SELLERS', 'label': 'Specific Sellers', 'description': 'Restricted to explicitly selected sellers'},
          ];

    Widget sectionCard({
      required String stepNum,
      required IconData icon,
      required Color iconColor,
      required String title,
      required String subtitle,
      required Widget child,
      Widget? trailing,
    }) =>
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 14),
                decoration: BoxDecoration(
                  color: subtleBg.withValues(alpha: isDark ? 0.55 : 0.75),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                  border: Border(bottom: BorderSide(color: border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: iconColor.withValues(alpha: 0.25)),
                      ),
                      child: Icon(icon, size: 17, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: iconColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'STEP $stepNum',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: iconColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(title,
                                    style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 12),
                      trailing,
                    ],
                  ],
                ),
              ),
              Padding(padding: const EdgeInsets.all(18), child: child),
            ],
          ),
        );

    final leftColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // STEP 1: Role Identity & Data Scope
        sectionCard(
          stepNum: '1',
          icon: Icons.workspace_premium_rounded,
          iconColor: accent,
          title: 'Role Identity & Data Scope',
          subtitle: 'Define the role name, purpose, active status, and record-level data visibility.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: TextField(
                      controller: _nameCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Role Name *',
                        hintText: 'e.g. Regional Sales Lead',
                        prefixIcon: Icon(Icons.badge_outlined, size: 18, color: textMuted),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 7,
                    child: TextField(
                      controller: _descCtrl,
                      decoration: InputDecoration(
                        labelText: 'Description',
                        hintText: 'Short summary of what staff with this role can do',
                        prefixIcon: Icon(Icons.notes_rounded, size: 18, color: textMuted),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              if (_isEdit) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: border),
                  ),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeThumbColor: const Color(0xFF059669),
                    title: Text('Role Active',
                        style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800, color: textPrimary)),
                    subtitle: Text(
                      _assignedUsers > 0
                          ? 'Currently assigned to $_assignedUsers staff member(s). Saving updates their permissions live.'
                          : 'No staff members currently assigned to this role.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
                    ),
                    value: _active,
                    onChanged: (v) => setState(() => _active = v),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text('Default Data Access Scope',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w800, color: textPrimary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: scopes.map((sc) {
                  final key = sc['key'].toString();
                  final selected = _dataScope == key;
                  return InkWell(
                    onTap: () => setState(() => _dataScope = key),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 220,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF059669).withValues(alpha: isDark ? 0.16 : 0.07)
                            : subtleBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? const Color(0xFF059669) : border,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: (selected ? const Color(0xFF059669) : textMuted).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Icon(_scopeIcon(key),
                                    size: 14, color: selected ? const Color(0xFF059669) : textMuted),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(sc['label'].toString(),
                                    style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12.5, fontWeight: FontWeight.w800, color: textPrimary)),
                              ),
                              Icon(
                                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                size: 17,
                                color: selected ? const Color(0xFF059669) : border,
                              ),
                            ],
                          ),
                          if ((sc['description'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(sc['description'].toString(),
                                style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted, height: 1.3)),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),

        // STEP 2: Module Permissions Matrix
        sectionCard(
          stepNum: '2',
          icon: Icons.tune_rounded,
          iconColor: const Color(0xFF059669),
          title: 'Role Permissions Matrix',
          subtitle: 'Select the module permissions included whenever this role is assigned to staff.',
          trailing: SizedBox(
            width: 220,
            child: TextField(
              controller: _permSearchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Filter permissions...',
                hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
                prefixIcon: Icon(Icons.search_rounded, size: 16, color: textMuted),
                isDense: true,
                filled: true,
                fillColor: surface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: BorderSide(color: border)),
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Quick Action Toolbar
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: subtleBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border.withValues(alpha: 0.75)),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.shield_outlined, size: 14, color: Color(0xFFD97706)),
                        const SizedBox(width: 5),
                        Text('Amber shield indicates sensitive operational permissions',
                            style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w600, color: textMuted)),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _selectedPerms
                              ..clear()
                              ..addAll(allViewKeys);
                          }),
                          icon: const Icon(Icons.visibility_outlined, size: 14),
                          label: const Text('Read-Only All'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textPrimary,
                            backgroundColor: surface,
                            side: BorderSide(color: border),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _selectedPerms
                              ..clear()
                              ..addAll(allOperationalKeys);
                          }),
                          icon: const Icon(Icons.done_all_rounded, size: 14),
                          label: const Text('Grant All Ops'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF059669),
                            backgroundColor: surface,
                            side: BorderSide(color: const Color(0xFF059669).withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            textStyle: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_selectedPerms.isNotEmpty)
                          TextButton(
                            onPressed: () => setState(() => _selectedPerms.clear()),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text('Clear All',
                                style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFFDC2626))),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ...grouped.entries.map((entry) {
                final modColor = _moduleColor(entry.key);
                final modKeys = entry.value.map((p) => p['key'].toString()).toList();
                final activeCount = modKeys.where(_selectedPerms.contains).length;
                final allSelected = modKeys.every(_selectedPerms.contains);
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: activeCount > 0 ? modColor.withValues(alpha: 0.3) : border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: modColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Icon(_moduleIcon(entry.key), size: 14, color: modColor),
                          ),
                          const SizedBox(width: 9),
                          Text(entry.key,
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13, fontWeight: FontWeight.w800, color: textPrimary)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (activeCount > 0 ? modColor : textMuted).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$activeCount / ${modKeys.length}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: activeCount > 0 ? modColor : textMuted,
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => setState(() {
                              if (allSelected) {
                                _selectedPerms.removeAll(modKeys);
                              } else {
                                _selectedPerms.addAll(modKeys);
                              }
                            }),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              allSelected ? 'Clear Module' : 'Select All',
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: allSelected ? const Color(0xFFDC2626) : const Color(0xFF059669)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: entry.value.map((p) {
                          final key = p['key'].toString();
                          final label = p['label'].toString();
                          final sensitive = p['sensitive'] == true;
                          final selected = _selectedPerms.contains(key);
                          final fgColor = selected
                              ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                              : textPrimary;
                          return Tooltip(
                            waitDuration: const Duration(milliseconds: 160),
                            message: (p['description'] ?? label).toString(),
                            child: InkWell(
                              onTap: () => setState(() {
                                if (selected) {
                                  _selectedPerms.remove(key);
                                } else {
                                  _selectedPerms.add(key);
                                }
                              }),
                              borderRadius: BorderRadius.circular(9),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 130),
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                                decoration: BoxDecoration(
                                  color: selected ? const Color(0xFF059669).withValues(alpha: 0.13) : surface,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: selected ? const Color(0xFF059669) : border,
                                    width: selected ? 1.4 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (selected)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 5),
                                        child: Icon(Icons.check_rounded, size: 14, color: fgColor),
                                      ),
                                    if (sensitive)
                                      const Padding(
                                        padding: EdgeInsets.only(right: 4),
                                        child: Icon(Icons.shield_outlined, size: 13, color: Color(0xFFD97706)),
                                      ),
                                    Text(
                                      label,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                                        color: fgColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );

    final rightPreview = Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: accent.withValues(alpha: 0.06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _isSystem
                    ? const [Color(0xFF1E3A8A), Color(0xFF2563EB)]
                    : const [Color(0xFF4C1D95), Color(0xFF7C3AED)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.workspace_premium_rounded, size: 16, color: Colors.white),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text('Role Summary Preview',
                          style: GoogleFonts.plusJakartaSans(
                              fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _nameCtrl.text.trim().isEmpty ? 'Untitled Custom Role' : _nameCtrl.text.trim(),
                  style: GoogleFonts.plusJakartaSans(
                      fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: 0.9)),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Permission Coverage',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11, color: Colors.white.withValues(alpha: 0.85))),
                    Text('${_selectedPerms.length} / ${widget.catalogPerms.length}',
                        style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: coveragePct,
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _statBox('Perms', '${_selectedPerms.length}', const Color(0xFF059669), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _statBox('Sensitive', '$sensitiveCount', const Color(0xFFD97706), subtleBg, border, textMuted)),
                    const SizedBox(width: 8),
                    Expanded(child: _statBox('Staff', '$_assignedUsers', const Color(0xFF2563EB), subtleBg, border, textMuted)),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Icon(_scopeIcon(_dataScope), size: 14, color: const Color(0xFF2563EB)),
                      const SizedBox(width: 7),
                      Text('Scope: ', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted, fontWeight: FontWeight.w600)),
                      Expanded(
                        child: Text(_dataScope.replaceAll('_', ' '),
                            style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5, fontWeight: FontWeight.w800, color: textPrimary)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Divider(color: border, height: 1),
                const SizedBox(height: 12),
                if (_selectedPerms.isEmpty)
                  Text('Select permissions on the left to build this role.',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted, fontStyle: FontStyle.italic))
                else
                  ...allGrouped.entries.map((entry) {
                    final activeInMod = entry.value.where((p) => _selectedPerms.contains(p['key'].toString())).toList();
                    if (activeInMod.isEmpty) return const SizedBox.shrink();
                    final modColor = _moduleColor(entry.key);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(width: 7, height: 7, decoration: BoxDecoration(color: modColor, shape: BoxShape.circle)),
                              const SizedBox(width: 6),
                              Text(entry.key,
                                  style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12, fontWeight: FontWeight.w800, color: textPrimary)),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: activeInMod
                                .map((p) => _pill(
                                      p['label'].toString(),
                                      p['sensitive'] == true ? const Color(0xFFD97706) : const Color(0xFF059669),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: Text(_isEdit ? 'Save Role Changes' : 'Create Custom Role'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: _saving ? null : widget.onCancel,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Header Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                  : [Colors.white, accent.withValues(alpha: 0.06)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving ? null : widget.onCancel,
                    icon: const Icon(Icons.arrow_back_rounded, size: 17),
                    label: const Text('Back to Roles'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: border),
                      backgroundColor: surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent.withValues(alpha: 0.22), accent.withValues(alpha: 0.08)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Icon(Icons.workspace_premium_rounded, size: 22, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(_isEdit ? 'Edit Role • ${widget.existing!['name']}' : 'Create Custom Role',
                              style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16.5, fontWeight: FontWeight.w800, color: textPrimary)),
                          _pill(_isSystem ? 'System Template' : 'Custom Role', accent),
                          if (_isEdit && _assignedUsers > 0)
                            _pill('Affects $_assignedUsers Staff', const Color(0xFF0284C7)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isEdit
                            ? 'Changes automatically sync live to all staff assigned to this role.'
                            : 'Build a reusable permission template for your team.',
                        style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 17),
                label: Text(_isEdit ? 'Save Role' : 'Create Role'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),

        if (_error != null)
          Container(
            margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.3)),
            ),
            child: Text(_error!,
                style: GoogleFonts.plusJakartaSans(color: const Color(0xFFDC2626), fontWeight: FontWeight.w600)),
          ),

        Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: leftColumn),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: rightPreview),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rightPreview,
                  const SizedBox(height: 16),
                  leftColumn,
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _statBox(String label, String value, Color color, Color bg, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        children: [
          Text(value, style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 1),
          Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted)),
        ],
      ),
    );
  }
}

/// Places a server or validation message next to the field it is about, or in
/// the form's banner when it is about both fields or neither.
class _StaffFormError {
  final String? email;
  final String? phone;
  final String? general;

  const _StaffFormError({this.email, this.phone, this.general});

  factory _StaffFormError.from(String message) {
    final text = message.toLowerCase();
    final aboutEmail = text.contains('email');
    final aboutPhone = text.contains('phone');
    if (aboutEmail && !aboutPhone && !text.contains('password')) return _StaffFormError(email: message);
    if (aboutPhone && !aboutEmail) return _StaffFormError(phone: message);
    return _StaffFormError(general: message);
  }
}
