import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';
import 'package:seller_hub/logic/auth/auth_state.dart';

class DashboardSidebar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onNavItemSelected;
  final int productsCount;
  final int collectionsCount;
  final int categoriesCount;
  final int sellersCount;
  final int customersCount;
  final int ordersCount;
  final bool isDrawer;
  final bool isMinimized;
  final VoidCallback? onToggleMinimize;
  final VoidCallback onLogout;

  const DashboardSidebar({
    super.key,
    required this.selectedIndex,
    required this.onNavItemSelected,
    required this.productsCount,
    this.collectionsCount = 0,
    this.categoriesCount = 0,
    required this.sellersCount,
    this.customersCount = 0,
    this.ordersCount = 0,
    this.isDrawer = false,
    this.isMinimized = false,
    this.onToggleMinimize,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveMinimized = isMinimized || constraints.maxWidth < 160;
        return Container(
          color: surfaceColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sidebar Brand Header (Compact & Minimizable)
              Padding(
                padding: EdgeInsets.fromLTRB(effectiveMinimized ? 12 : 14, 14, effectiveMinimized ? 12 : 14, 12),
                child: effectiveMinimized
                ? Center(
                    child: InkWell(
                      onTap: onToggleMinimize,
                      borderRadius: BorderRadius.circular(8),
                      child: Tooltip(
                        message: 'Expand sidebar',
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF10B981).withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(Icons.agriculture_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF10B981), Color(0xFF059669)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF10B981).withValues(alpha: 0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(Icons.agriculture_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BlocBuilder<AuthBloc, AuthState>(
                              builder: (context, authState) {
                                final isSales = authState.session?.isSalesAgent ?? false;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'SELLER HUB',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      isSales ? 'SALES CONSOLE' : 'ADMIN CONSOLE',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                        color: const Color(0xFF059669),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      if (onToggleMinimize != null && !isDrawer)
                        IconButton(
                          tooltip: 'Collapse sidebar',
                          icon: Icon(
                            Icons.menu_open_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                          onPressed: onToggleMinimize,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                        ),
                      if (isDrawer)
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                        ),
                    ],
                  ),
          ),

          Divider(color: borderColor, height: 1),

          // Scrollable Nav Section
          Expanded(
            child: BlocBuilder<AuthBloc, AuthState>(
              builder: (context, authState) {
                final session = authState.session;
                final canDashboard = session?.hasPermission('DASHBOARD_VIEW') ?? false;
                final canCatalog = session?.hasAnyPermission(['CATALOG_VIEW', 'CATALOG_MANAGE']) ?? false;
                final canUsers = session?.hasAnyPermission([
                      'USERS_SELLERS_VIEW',
                      'USERS_CUSTOMERS_VIEW',
                      'USERS_CUSTOMERS_MANAGE',
                    ]) ??
                    false;
                final canOrders = session?.hasAnyPermission([
                      'ORDERS_VIEW',
                      'ORDERS_CREATE',
                      'ORDERS_MANAGE',
                    ]) ??
                    false;
                final canLeads = session?.hasAnyPermission([
                      'USERS_SELLERS_VIEW',
                      'LEADS_VIEW',
                      'LEADS_MANAGE',
                    ]) ??
                    false;
                final canMarketing = session?.hasAnyPermission([
                      'MARKETING_VIEW',
                      'MARKETING_EXPORT',
                      'MARKETING_RULES_MANAGE',
                    ]) ??
                    false;
                final canAccess = session?.hasAnyPermission([
                      'ACCESS_VIEW',
                      'ACCESS_MANAGE',
                    ]) ??
                    false;
                final isAdmin = session?.isAdmin ?? false;

                Widget sectionHeader(String title, {bool first = false}) {
                  if (effectiveMinimized) {
                    return first
                        ? const SizedBox(height: 4)
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            child: Divider(color: borderColor, height: 1),
                          );
                  }
                  return Padding(
                    padding: EdgeInsets.fromLTRB(14, first ? 4 : 14, 14, 4),
                    child: Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                    ),
                  );
                }

                final hasOverview = canDashboard;
                final hasCommerce = canCatalog || canOrders || canUsers;
                final hasGrowth = canLeads || canMarketing;
                final hasAdmin = isAdmin || canAccess;

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasOverview) ...[
                        sectionHeader('OVERVIEW', first: true),
                        _buildSidebarNavItem(
                          context: context,
                          index: 0,
                          title: 'Dashboard',
                          icon: Icons.grid_view_rounded,
                          isDark: isDark,
                          isSelected: selectedIndex == 0,
                        ),
                      ],
                      if (hasCommerce) ...[
                        sectionHeader('COMMERCE & OPS', first: !hasOverview),
                        if (canCatalog)
                          _buildSidebarNavItem(
                            context: context,
                            index: 1,
                            title: 'Catalog',
                            icon: Icons.inventory_2_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 1 || selectedIndex == 2 || selectedIndex == 3,
                          ),
                        if (canOrders)
                          _buildSidebarNavItem(
                            context: context,
                            index: 5,
                            title: 'Orders',
                            icon: Icons.receipt_long_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 5,
                            badgeText: ordersCount > 0 ? '$ordersCount' : null,
                          ),
                        if (canUsers)
                          _buildSidebarNavItem(
                            context: context,
                            index: 4,
                            title: 'Users',
                            icon: Icons.people_alt_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 4 || selectedIndex == 6,
                          ),
                      ],
                      if (hasGrowth) ...[
                        sectionHeader('GROWTH & LEADS', first: !hasOverview && !hasCommerce),
                        if (canLeads)
                          _buildSidebarNavItem(
                            context: context,
                            index: 8,
                            title: 'Partner Leads',
                            icon: Icons.handshake_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 8,
                          ),
                        if (canLeads)
                          _buildSidebarNavItem(
                            context: context,
                            index: 9,
                            title: 'Bulk Enquiries',
                            icon: Icons.request_quote_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 9,
                          ),
                        if (canMarketing)
                          _buildSidebarNavItem(
                            context: context,
                            index: 10,
                            title: 'Marketing',
                            icon: Icons.campaign_rounded,
                            isDark: isDark,
                            isSelected: selectedIndex == 10,
                          ),
                      ],
                      if (hasAdmin) ...[
                        sectionHeader('ADMINISTRATION', first: !hasOverview && !hasCommerce && !hasGrowth),
                        _buildSidebarNavItem(
                          context: context,
                          index: 7,
                          title: 'Team Management',
                          icon: Icons.admin_panel_settings_rounded,
                          isDark: isDark,
                          isSelected: selectedIndex == 7,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),

          Divider(color: borderColor, height: 1),

          // Bottom User & Seller Account Profile
          BlocBuilder<AuthBloc, AuthState>(
            builder: (context, authState) {
              final sellerId = authState.sellerId ?? 'SELLER-AGRI-8821';

              if (effectiveMinimized) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Tooltip(
                        message: '$sellerId (Admin Operator)',
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669).withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF059669), width: 1.5),
                          ),
                          child: const Center(
                            child: Icon(Icons.verified_user_rounded, color: Color(0xFF059669), size: 16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      IconButton(
                        tooltip: 'Sign Out',
                        icon: Icon(
                          Icons.logout_rounded,
                          size: 16,
                          color: isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626),
                        ),
                        onPressed: () => _confirmLogout(context, isDark),
                      ),
                    ],
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF059669), width: 1.2),
                        ),
                        child: const Center(
                          child: Icon(Icons.verified_user_rounded, color: Color(0xFF059669), size: 13),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              sellerId,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 4.5,
                                  height: 4.5,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    'Admin Operator',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w500,
                                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Sign Out',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                        icon: Icon(
                          Icons.logout_rounded,
                          size: 15,
                          color: isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626),
                        ),
                        onPressed: () => _confirmLogout(context, isDark),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
        );
      },
    );
  }

  void _confirmLogout(BuildContext context, bool isDark) {
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);

    showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: borderColor)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        size: 20,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sign Out',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            'Seller Hub Admin Console',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    ),
                  ],
                ),
              ),

              // Body
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Are you sure you want to sign out?',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Your current session will be ended. Any unsaved changes will be lost.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        height: 1.5,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),

              // Actions
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Row(
                  children: [
                    // Cancel
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          foregroundColor: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                        ),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Sign Out
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop(true);
                          onLogout();
                        },
                        icon: const Icon(Icons.logout_rounded, size: 15),
                        label: Text(
                          'Sign Out',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildSidebarNavItem({
    required BuildContext context,
    required int index,
    required String title,
    required IconData icon,
    required bool isDark,
    String? badgeText,
    bool? isSelected,
  }) {
    final selected = isSelected ?? (selectedIndex == index);

    final itemContent = LayoutBuilder(
      builder: (context, constraints) {
        final showCollapsed = isMinimized || constraints.maxWidth < 100;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(
            horizontal: showCollapsed ? 0 : 10,
            vertical: 7,
          ),
          alignment: showCollapsed ? Alignment.center : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: selected
                ? (isDark
                    ? const Color(0xFF059669).withValues(alpha: 0.18)
                    : const Color(0xFF059669).withValues(alpha: 0.10))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? const Color(0xFF059669).withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: showCollapsed
              ? Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: selected
                          ? const Color(0xFF059669)
                          : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                    ),
                    if (badgeText != null)
                      Positioned(
                        top: -2,
                        right: -5,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Color(0xFF059669),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                )
              : ClipRect(
                  child: Row(
                    children: [
                      Icon(
                        icon,
                        size: 17,
                        color: selected
                            ? const Color(0xFF059669)
                            : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          title,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                                : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (badgeText != null) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF059669)
                                : (isDark ? const Color(0xFF059669).withValues(alpha: 0.15) : const Color(0xFF059669).withValues(alpha: 0.12)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badgeText,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: selected ? Colors.white : const Color(0xFF059669),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        );
      },
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isMinimized ? 8 : 8,
        vertical: 2,
      ),
      child: Material(
        color: Colors.transparent,
        child: Tooltip(
          message: isMinimized
              ? '$title${badgeText != null ? ' ($badgeText)' : ''}'
              : '',
          waitDuration: const Duration(milliseconds: 300),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              onNavItemSelected(index);
              if (isDrawer) {
                Navigator.of(context).pop();
              }
            },
            child: itemContent,
          ),
        ),
      ),
    );
  }
}
