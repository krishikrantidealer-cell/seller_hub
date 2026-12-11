import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/core/models/order.dart';
import 'package:seller_hub/core/models/product.dart';
import 'package:seller_hub/core/models/seller.dart';
import 'package:seller_hub/core/network/websocket_service.dart';
import 'package:seller_hub/data/services/marketing_api_service.dart';

enum _DashboardDateFilter {
  today('Today'),
  yesterday('Yesterday'),
  last7Days('7 Days'),
  last30Days('30 Days'),
  allTime('All Time'),
  custom('Custom');

  final String label;
  const _DashboardDateFilter(this.label);
}

class OperationsOverviewView extends StatefulWidget {
  final List<Product> products;
  final List<SellerProfile> sellers;
  final List<MarketplaceOrder> orders;
  final ValueChanged<MarketplaceOrder> onSelectOrder;
  final ValueChanged<SellerProfile> onSelectSeller;
  final VoidCallback onNavigateToProducts;
  final VoidCallback onNavigateToSellers;
  final VoidCallback onNavigateToOrders;
  final VoidCallback onOpenAddProduct;

  const OperationsOverviewView({
    super.key,
    required this.products,
    required this.sellers,
    required this.orders,
    required this.onSelectOrder,
    required this.onSelectSeller,
    required this.onNavigateToProducts,
    required this.onNavigateToSellers,
    required this.onNavigateToOrders,
    required this.onOpenAddProduct,
  });

  @override
  State<OperationsOverviewView> createState() => _OperationsOverviewViewState();
}

class _OperationsOverviewViewState extends State<OperationsOverviewView> {
  String? _hoveredKpiKey;
  String? _hoveredOrderId;
  int? _hoveredBarIdx;
  _DashboardDateFilter _dateFilter = _DashboardDateFilter.today;
  DateTimeRange? _customRange;
  final MarketingApiService _marketingApi = MarketingApiService();
  int? _liveWebsiteUsers;
  bool _showLiveVisitorsScreen = false;
  Timer? _liveUsersTimer;
  StreamSubscription<int>? _liveUsersWsSub;

  @override
  void initState() {
    super.initState();
    _fetchLiveWebsiteUsers();
    _liveUsersWsSub = WebSocketService().liveVisitorsUpdates.listen((count) {
      if (!mounted) return;
      setState(() => _liveWebsiteUsers = count);
    });
    _liveUsersTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _fetchLiveWebsiteUsers(),
    );
  }

  @override
  void dispose() {
    _liveUsersWsSub?.cancel();
    _liveUsersTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchLiveWebsiteUsers() async {
    try {
      final count = await _marketingApi.getLiveVisitors();
      if (!mounted) return;
      setState(() => _liveWebsiteUsers = count);
    } catch (_) {}
  }

  void _openLiveVisitorsDialog({required bool isDark}) {
    setState(() => _showLiveVisitorsScreen = true);
  }

  bool _matchesDateFilter(DateTime orderDate, DateTime today) {
    final od = DateTime(orderDate.year, orderDate.month, orderDate.day);
    switch (_dateFilter) {
      case _DashboardDateFilter.today:
        return od == today;
      case _DashboardDateFilter.yesterday:
        return od == today.subtract(const Duration(days: 1));
      case _DashboardDateFilter.last7Days:
        final start = today.subtract(const Duration(days: 6));
        return !od.isBefore(start) && !od.isAfter(today);
      case _DashboardDateFilter.last30Days:
        final start = today.subtract(const Duration(days: 29));
        return !od.isBefore(start) && !od.isAfter(today);
      case _DashboardDateFilter.allTime:
        return true;
      case _DashboardDateFilter.custom:
        final range = _customRange;
        if (range == null) return true;
        final start = DateTime(range.start.year, range.start.month, range.start.day);
        final end = DateTime(range.end.year, range.end.month, range.end.day);
        return !od.isBefore(start) && !od.isAfter(end);
    }
  }

  String get _gmvCardTitle {
    switch (_dateFilter) {
      case _DashboardDateFilter.today:
        return "TODAY'S GMV";
      case _DashboardDateFilter.yesterday:
        return "YESTERDAY'S GMV";
      case _DashboardDateFilter.last7Days:
        return '7-DAY GMV';
      case _DashboardDateFilter.last30Days:
        return '30-DAY GMV';
      case _DashboardDateFilter.allTime:
        return 'TOTAL GMV';
      case _DashboardDateFilter.custom:
        return 'RANGE GMV';
    }
  }

  String _formatDateShort(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]}';
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _dateFilter = _DashboardDateFilter.custom;
      });
    }
  }

  String _formatInr(double value) {
    final rounded = value.round();
    final s = rounded.toString();
    if (s.length <= 3) return '₹$s';
    final last3 = s.substring(s.length - 3);
    final rest = s.substring(0, s.length - 3);
    final formattedRest = rest.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{2})+$)'),
      (m) => '${m[1]},',
    );
    return '₹$formattedRest,$last3';
  }

  String _formatShortTime(DateTime dt) {
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]}, $h12:$min $amPm';
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
      case 'PENDING_PAYMENT':
        return const Color(0xFFD97706);
      case 'CONFIRMED':
      case 'PROCESSING':
        return const Color(0xFF0284C7);
      case 'PACKED':
      case 'READY TO DISPATCH':
        return const Color(0xFF4F46E5);
      case 'SHIPPED':
      case 'IN_TRANSIT':
      case 'IN TRANSIT':
      case 'OUT_FOR_DELIVERY':
        return const Color(0xFF7C3AED);
      case 'DELIVERED':
        return const Color(0xFF059669);
      case 'RTO_INITIATED':
      case 'RTO_IN_TRANSIT':
      case 'RTO_DELIVERED':
      case 'RETURNED':
        return const Color(0xFFEA580C);
      case 'CANCELLED':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF059669);
    }
  }

  int _dispatchPriority(MarketplaceOrder o) {
    final s = o.orderStatus.toUpperCase();
    if (s == 'PENDING' || s == 'PENDING_PAYMENT') return 0;
    if (s == 'CONFIRMED' && !o.hasLabel) return 1;
    if (s == 'CONFIRMED') return 2;
    if (s == 'PACKED') return 3;
    return 4;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_showLiveVisitorsScreen) {
      return _LiveVisitorsScreen(
        marketingApi: _marketingApi,
        isDark: isDark,
        onBack: () => setState(() => _showLiveVisitorsScreen = false),
      );
    }
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final softWhite = isDark ? const Color(0xFF111827) : const Color(0xFFFAFBFD);
    final insetSurface = isDark ? const Color(0xFF0F172A) : const Color(0xFFF4F7FB);
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final cardShadow = isDark
        ? <BoxShadow>[]
        : const [
            BoxShadow(
              color: Color(0x080F172A),
              blurRadius: 12,
              offset: Offset(0, 3),
            ),
          ];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final filteredOrders = widget.orders.where((o) => _matchesDateFilter(o.orderDate, today)).toList();
    final filteredGmv = filteredOrders.fold<double>(0.0, (s, o) => s + o.grandTotal);

    final paidOrders = filteredOrders.where((o) => o.paymentStatus.toUpperCase() == 'PAID').toList();
    final settledRevenue = paidOrders.fold<double>(0.0, (sum, o) => sum + o.grandTotal);
    final aov = filteredOrders.isEmpty
        ? 0.0
        : filteredGmv / filteredOrders.length;

    final pendingCount = filteredOrders.where((o) {
      final s = o.orderStatus.toUpperCase();
      return s == 'PENDING' || s == 'PENDING_PAYMENT';
    }).length;
    final confirmedCount = filteredOrders.where((o) {
      final s = o.orderStatus.toUpperCase();
      return s == 'CONFIRMED' || s == 'PROCESSING';
    }).length;
    final packedCount = filteredOrders.where((o) => o.orderStatus.toUpperCase() == 'PACKED').length;
    final inTransitCount = filteredOrders.where((o) {
      final s = o.orderStatus.toUpperCase();
      return s == 'SHIPPED' || s == 'IN_TRANSIT' || s == 'IN TRANSIT' || s == 'OUT_FOR_DELIVERY';
    }).length;
    final deliveredCount = filteredOrders.where((o) => o.orderStatus.toUpperCase() == 'DELIVERED').length;
    final rtoOrCancelledCount = filteredOrders.where((o) {
      final s = o.orderStatus.toUpperCase();
      return s.startsWith('RTO') || s == 'RETURNED' || s == 'CANCELLED';
    }).length;
    final awaitingBookingCount = filteredOrders.where((o) {
      final s = o.orderStatus.toUpperCase();
      return s == 'CONFIRMED' && !o.hasLabel;
    }).length;

    final lowStockProducts = widget.products.where((p) => p.stock < 50).toList()
      ..sort((a, b) => a.stock.compareTo(b.stock));

    // Priority dispatch queue: actionable orders first, then newest
    final priorityOrders = [...filteredOrders]..sort((a, b) {
        final p = _dispatchPriority(a).compareTo(_dispatchPriority(b));
        if (p != 0) return p;
        return b.orderDate.compareTo(a.orderDate);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Compact Action & Alert Strip
        _buildCompactTopStrip(
          isDark: isDark,
          surfaceColor: surfaceColor,
          borderColor: borderColor,
          pendingCount: pendingCount,
          awaitingBookingCount: awaitingBookingCount,
          lowStockCount: lowStockProducts.length,
        ),

        const SizedBox(height: 10),

        // 1b. Date Filter Bar (defaults to Today)
        _buildDateFilterBar(
          isDark: isDark,
          surfaceColor: surfaceColor,
          borderColor: borderColor,
        ),

        const SizedBox(height: 12),

        // 2. 4 Compact KPI Cards
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 1060 ? 4 : (constraints.maxWidth >= 600 ? 2 : 1);
            const gap = 12.0;
            final cardWidth = (constraints.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                _buildCompactKpiCard(
                  keyId: 'today',
                  width: cardWidth,
                  label: _gmvCardTitle,
                  valueTarget: filteredGmv,
                  isCurrency: true,
                  meta: '${filteredOrders.length} orders • AOV ${_formatInr(aov)}',
                  pillText: '${filteredOrders.length} ${_dateFilter == _DashboardDateFilter.custom && _customRange != null ? '${_formatDateShort(_customRange!.start)} - ${_formatDateShort(_customRange!.end)}' : _dateFilter.label}',
                  accent: const Color(0xFF059669),
                  icon: Icons.today_rounded,
                  isDark: isDark,
                  surfaceColor: surfaceColor,
                  borderColor: borderColor,
                  cardShadow: cardShadow,
                  onTap: widget.onNavigateToOrders,
                ),
                _buildCompactKpiCard(
                  keyId: 'settled',
                  width: cardWidth,
                  label: 'SETTLED REVENUE',
                  valueTarget: settledRevenue,
                  isCurrency: true,
                  meta: '${paidOrders.length}/${filteredOrders.length} orders paid',
                  pillText: filteredOrders.isEmpty
                      ? '0% Paid'
                      : '${((paidOrders.length / filteredOrders.length) * 100).round()}% Paid',
                  accent: const Color(0xFF2563EB),
                  icon: Icons.payments_rounded,
                  isDark: isDark,
                  surfaceColor: softWhite,
                  borderColor: borderColor,
                  cardShadow: cardShadow,
                  onTap: widget.onNavigateToOrders,
                ),
                _buildCompactKpiCard(
                  keyId: 'action',
                  width: cardWidth,
                  label: 'DISPATCH ACTION NEEDED',
                  valueTarget: (pendingCount + confirmedCount + packedCount).toDouble(),
                  isCurrency: false,
                  meta: '$pendingCount pending • $confirmedCount confirmed • $packedCount packed',
                  pillText: awaitingBookingCount > 0 ? '$awaitingBookingCount Unbooked' : 'Ready',
                  accent: const Color(0xFFD97706),
                  icon: Icons.pending_actions_rounded,
                  isDark: isDark,
                  surfaceColor: surfaceColor,
                  borderColor: borderColor,
                  cardShadow: cardShadow,
                  onTap: widget.onNavigateToOrders,
                ),
                _buildCompactKpiCard(
                  keyId: 'transit',
                  width: cardWidth,
                  label: 'SHIPROCKET TRANSIT',
                  valueTarget: inTransitCount.toDouble(),
                  isCurrency: false,
                  meta: '$deliveredCount delivered • $rtoOrCancelledCount RTO / cancelled',
                  pillText: '$deliveredCount Done',
                  accent: const Color(0xFF7C3AED),
                  icon: Icons.local_shipping_rounded,
                  isDark: isDark,
                  surfaceColor: softWhite,
                  borderColor: borderColor,
                  cardShadow: cardShadow,
                  onTap: widget.onNavigateToOrders,
                ),
              ],
            );
          },
        ),

        const SizedBox(height: 12),

        // 3. Main Aligned Workspace: Priority Dispatch Queue (Left 7) + Sales & Pipeline (Right 5)
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 920;
            final dispatchCard = _buildPriorityDispatchCard(
              isDark: isDark,
              surfaceColor: surfaceColor,
              insetSurface: insetSurface,
              borderColor: borderColor,
              cardShadow: cardShadow,
              orders: priorityOrders.take(6).toList(),
            );
            final analyticsCard = _buildSalesAndPipelineCard(
              isDark: isDark,
              surfaceColor: softWhite,
              insetSurface: insetSurface,
              borderColor: borderColor,
              cardShadow: cardShadow,
              pending: pendingCount,
              confirmed: confirmedCount,
              packed: packedCount,
              inTransit: inTransitCount,
              delivered: deliveredCount,
              rtoOrCancelled: rtoOrCancelledCount,
              filteredTotalOrders: filteredOrders.length,
            );

            if (twoCol) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 7, child: dispatchCard),
                    const SizedBox(width: 12),
                    Expanded(flex: 5, child: analyticsCard),
                  ],
                ),
              );
            }
            return Column(
              children: [
                dispatchCard,
                const SizedBox(height: 12),
                analyticsCard,
              ],
            );
          },
        ),

        const SizedBox(height: 12),

        // 4. Aligned Bottom Row: Low Stock Watch (Left 6) + Top Sellers by GMV (Right 6)
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCol = constraints.maxWidth >= 820;
            final lowStockCard = _buildLowStockCard(
              isDark: isDark,
              surfaceColor: softWhite,
              insetSurface: insetSurface,
              borderColor: borderColor,
              cardShadow: cardShadow,
              lowStockProducts: lowStockProducts.take(4).toList(),
            );
            final sellersCard = _buildTopSellersCard(
              isDark: isDark,
              surfaceColor: surfaceColor,
              insetSurface: insetSurface,
              borderColor: borderColor,
              cardShadow: cardShadow,
              orders: filteredOrders,
            );
            if (twoCol) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: lowStockCard),
                    const SizedBox(width: 12),
                    Expanded(child: sellersCard),
                  ],
                ),
              );
            }
            return Column(
              children: [
                lowStockCard,
                const SizedBox(height: 12),
                sellersCard,
              ],
            );
          },
        ),

        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildDateFilterBar({
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
  }) {
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final presets = [
      _DashboardDateFilter.today,
      _DashboardDateFilter.yesterday,
      _DashboardDateFilter.last7Days,
      _DashboardDateFilter.last30Days,
      _DashboardDateFilter.allTime,
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.date_range_rounded, size: 15, color: Color(0xFF059669)),
              const SizedBox(width: 6),
              Text(
                'Date Filter:',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textMuted,
                ),
              ),
            ],
          ),
          ...presets.map((preset) {
            final selected = _dateFilter == preset;
            return InkWell(
              onTap: () => setState(() => _dateFilter = preset),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF059669)
                      : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? const Color(0xFF059669) : borderColor,
                  ),
                ),
                child: Text(
                  preset.label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? Colors.white
                        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                  ),
                ),
              ),
            );
          }),
          InkWell(
            onTap: _pickCustomDateRange,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _dateFilter == _DashboardDateFilter.custom
                    ? const Color(0xFF059669)
                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _dateFilter == _DashboardDateFilter.custom
                      ? const Color(0xFF059669)
                      : borderColor,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_month_rounded,
                    size: 13,
                    color: _dateFilter == _DashboardDateFilter.custom
                        ? Colors.white
                        : textMuted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _dateFilter == _DashboardDateFilter.custom && _customRange != null
                        ? '${_formatDateShort(_customRange!.start)} – ${_formatDateShort(_customRange!.end)}'
                        : 'Custom Range',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: _dateFilter == _DashboardDateFilter.custom
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: _dateFilter == _DashboardDateFilter.custom
                          ? Colors.white
                          : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactTopStrip({
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required int pendingCount,
    required int awaitingBookingCount,
    required int lowStockCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(color: Color(0xFF059669), shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            'Live Operations',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: 'Click to inspect live visitors on ebskrishidukaan.com',
            child: InkWell(
              onTap: () => _openLiveVisitorsDialog(isDark: isDark),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669).withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF059669).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _liveWebsiteUsers == null
                          ? 'Live Website: --'
                          : '$_liveWebsiteUsers Live on Website',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (pendingCount > 0)
                    _buildAlertChip('$pendingCount Pending Confirm', const Color(0xFFD97706), widget.onNavigateToOrders),
                  if (awaitingBookingCount > 0) ...[
                    const SizedBox(width: 6),
                    _buildAlertChip('$awaitingBookingCount Awaiting Shiprocket AWB', const Color(0xFF0284C7), widget.onNavigateToOrders),
                  ],
                  if (lowStockCount > 0) ...[
                    const SizedBox(width: 6),
                    _buildAlertChip('$lowStockCount Low Stock SKUs', const Color(0xFFEA580C), widget.onNavigateToProducts),
                  ],
                  if (pendingCount == 0 && awaitingBookingCount == 0 && lowStockCount == 0)
                    _buildAlertChip('All queues clear', const Color(0xFF059669), widget.onNavigateToOrders),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: widget.onNavigateToOrders,
            icon: const Icon(Icons.receipt_long_rounded, size: 14),
            label: Text(
              'Orders',
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
              side: BorderSide(color: borderColor),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: widget.onOpenAddProduct,
            icon: const Icon(Icons.add_rounded, size: 15),
            label: Text(
              'Add Product',
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 32),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertChip(String text, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Text(
          text,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildCompactKpiCard({
    required String keyId,
    required double width,
    required String label,
    required double valueTarget,
    required bool isCurrency,
    required String meta,
    required String pillText,
    required Color accent,
    required IconData icon,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
    required List<BoxShadow> cardShadow,
    required VoidCallback onTap,
  }) {
    final hovered = _hoveredKpiKey == keyId;
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredKpiKey = keyId),
      onExit: (_) {
        if (_hoveredKpiKey == keyId) setState(() => _hoveredKpiKey = null);
      },
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: width,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hovered ? accent.withValues(alpha: 0.5) : borderColor,
              width: hovered ? 1.3 : 1.0,
            ),
            boxShadow: cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 15, color: accent),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      pillText,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: valueTarget),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, val, _) {
                  return Text(
                    isCurrency ? _formatInr(val) : val.round().toString(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  );
                },
              ),
              const SizedBox(height: 2),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPriorityDispatchCard({
    required bool isDark,
    required Color surfaceColor,
    required Color insetSurface,
    required Color borderColor,
    required List<BoxShadow> cardShadow,
    required List<MarketplaceOrder> orders,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Priority Dispatch Queue',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  Text(
                    'Pending & unbooked orders appear at the top',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: widget.onNavigateToOrders,
                child: Text(
                  'View All (${widget.orders.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF059669),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (orders.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              decoration: BoxDecoration(
                color: insetSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor.withValues(alpha: 0.7)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669).withValues(alpha: isDark ? 0.16 : 0.10),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF059669).withValues(alpha: 0.30),
                      ),
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      size: 24,
                      color: Color(0xFF10B981),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'All Caught Up — Dispatch Queue Clear',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'New pending orders and unbooked Shiprocket shipments for this period will appear here automatically.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: widget.onNavigateToOrders,
                        icon: const Icon(Icons.receipt_long_rounded, size: 14),
                        label: Text(
                          'View All Orders',
                          style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                          side: BorderSide(color: borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          minimumSize: const Size(0, 32),
                        ),
                      ),
                      if (_dateFilter != _DashboardDateFilter.last30Days)
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _dateFilter = _DashboardDateFilter.last30Days),
                          icon: const Icon(Icons.date_range_rounded, size: 14, color: Color(0xFF059669)),
                          label: Text(
                            'Check Last 30 Days',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: const Color(0xFF059669).withValues(alpha: 0.40)),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            minimumSize: const Size(0, 32),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else
            ...orders.map((o) {
              final rowKey = o.id.isNotEmpty ? o.id : o.orderNumber;
              final hovered = _hoveredOrderId == rowKey;
              final statCol = _statusColor(o.orderStatus);
              final totalQty = o.items.fold<int>(0, (s, i) => s + i.quantity);

              return MouseRegion(
                onEnter: (_) => setState(() => _hoveredOrderId = rowKey),
                onExit: (_) {
                  if (_hoveredOrderId == rowKey) setState(() => _hoveredOrderId = null);
                },
                child: InkWell(
                  onTap: () => widget.onSelectOrder(o),
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 130),
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                    decoration: BoxDecoration(
                      color: hovered ? const Color(0xFF059669).withValues(alpha: 0.05) : insetSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: hovered ? const Color(0xFF059669).withValues(alpha: 0.35) : borderColor,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 28,
                          decoration: BoxDecoration(
                            color: statCol,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      o.orderNumber,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '• ${o.shippingAddress.recipientName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${o.items.length} ${o.items.length == 1 ? 'item' : 'items'} ($totalQty Qty) • ${_formatShortTime(o.orderDate)} • ${o.hasLabel ? 'Label Ready' : 'No Label'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _formatInr(o.grandTotal),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: statCol.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            o.orderStatus,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: statCol,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSalesAndPipelineCard({
    required bool isDark,
    required Color surfaceColor,
    required Color insetSurface,
    required Color borderColor,
    required List<BoxShadow> cardShadow,
    required int pending,
    required int confirmed,
    required int packed,
    required int inTransit,
    required int delivered,
    required int rtoOrCancelled,
    required int filteredTotalOrders,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayNames = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final days = List.generate(7, (i) => today.subtract(Duration(days: 6 - i)));
    final dayCounts = List<int>.filled(7, 0);
    final dayGmv = List<double>.filled(7, 0.0);

    for (final o in widget.orders) {
      final od = DateTime(o.orderDate.year, o.orderDate.month, o.orderDate.day);
      final diff = today.difference(od).inDays;
      if (diff >= 0 && diff < 7) {
        final idx = 6 - diff;
        dayCounts[idx] += 1;
        dayGmv[idx] += o.grandTotal;
      }
    }

    final maxGmv = dayGmv.fold<double>(0.0, (m, v) => v > m ? v : m);
    final maxCount = dayCounts.fold<int>(0, (m, v) => v > m ? v : m);
    final weekGmv = dayGmv.fold<double>(0.0, (s, v) => s + v);
    final weekOrders = dayCounts.fold<int>(0, (s, v) => s + v);

    final totalOrders = filteredTotalOrders;
    final stages = [
      ('Pending', pending, const Color(0xFFD97706)),
      ('Confirmed', confirmed, const Color(0xFF0284C7)),
      ('Packed', packed, const Color(0xFF4F46E5)),
      ('In Transit', inTransit, const Color(0xFF7C3AED)),
      ('Delivered', delivered, const Color(0xFF059669)),
      ('RTO / Cancel', rtoOrCancelled, const Color(0xFFEA580C)),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '7-Day Sales',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              Text(
                _hoveredBarIdx != null
                    ? '${dayCounts[_hoveredBarIdx!]} orders • ${_formatInr(dayGmv[_hoveredBarIdx!])}'
                    : '$weekOrders orders • ${_formatInr(weekGmv)}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF059669),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 156,
            padding: const EdgeInsets.fromLTRB(10, 12, 12, 8),
            decoration: BoxDecoration(
              color: insetSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: LayoutBuilder(
              builder: (context, chartCons) {
                const double leftAxisW = 42;
                const double rightPad = 8;
                final double plotW = (chartCons.maxWidth - leftAxisW - rightPad).clamp(80.0, 2000.0);

                void handleHover(Offset pos) {
                  final dx = pos.dx - leftAxisW;
                  if (dx < 0 || dx > plotW) {
                    if (_hoveredBarIdx != null) setState(() => _hoveredBarIdx = null);
                    return;
                  }
                  final idx = ((dx / plotW) * 7).floor().clamp(0, 6);
                  if (_hoveredBarIdx != idx) setState(() => _hoveredBarIdx = idx);
                }

                double? tipLeft;
                if (_hoveredBarIdx != null) {
                  final slotW = plotW / 7;
                  final cx = leftAxisW + (_hoveredBarIdx! + 0.5) * slotW;
                  tipLeft = (cx - 64).clamp(leftAxisW, chartCons.maxWidth - 136);
                }

                return MouseRegion(
                  onHover: (e) => handleHover(e.localPosition),
                  onExit: (_) {
                    if (_hoveredBarIdx != null) setState(() => _hoveredBarIdx = null);
                  },
                  child: GestureDetector(
                    onTapDown: (d) => handleHover(d.localPosition),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CustomPaint(
                          size: Size(chartCons.maxWidth, chartCons.maxHeight),
                          painter: _SevenDaySalesPainter(
                            dayCounts: dayCounts,
                            dayGmv: dayGmv,
                            days: days,
                            dayNames: dayNames,
                            maxGmv: maxGmv,
                            maxCount: maxCount,
                            hoveredIndex: _hoveredBarIdx,
                            isDark: isDark,
                            borderColor: borderColor,
                            leftAxisWidth: leftAxisW,
                            rightPadding: rightPad,
                          ),
                        ),
                        if (_hoveredBarIdx != null && tipLeft != null)
                          Positioned(
                            left: tipLeft,
                            top: 2,
                            child: IgnorePointer(
                              child: Container(
                                width: 132,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0B1220).withValues(alpha: 0.95),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.28),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _hoveredBarIdx == 6
                                          ? 'Today (${days[6].day}/${days[6].month})'
                                          : '${dayNames[days[_hoveredBarIdx!].weekday - 1]} • ${days[_hoveredBarIdx!].day}/${days[_hoveredBarIdx!].month}',
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${dayCounts[_hoveredBarIdx!]} orders • ${_formatInr(dayGmv[_hoveredBarIdx!])}',
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF34D399)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Pipeline Breakdown',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          ...stages.map((st) {
            final (label, count, color) = st;
            final ratio = totalOrders > 0 ? (count / totalOrders).clamp(0.0, 1.0) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: Text(
                      label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        height: 6,
                        color: insetSurface,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: ratio,
                            child: Container(color: color),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$count',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: count > 0 ? color : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildLowStockCard({
    required bool isDark,
    required Color surfaceColor,
    required Color insetSurface,
    required Color borderColor,
    required List<BoxShadow> cardShadow,
    required List<Product> lowStockProducts,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Low Stock Watch (< 50 Units)',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              TextButton(
                onPressed: widget.onNavigateToProducts,
                child: Text(
                  'Catalog (${widget.products.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF059669),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (lowStockProducts.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: insetSurface, borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF059669)),
                  const SizedBox(width: 8),
                  Text(
                    'All catalog SKUs have healthy inventory.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF059669),
                    ),
                  ),
                ],
              ),
            )
          else
            ...lowStockProducts.map(
              (p) => Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: insetSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: (p.stock <= 10 ? const Color(0xFFDC2626) : const Color(0xFFD97706))
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${p.stock} left',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: p.stock <= 10 ? const Color(0xFFDC2626) : const Color(0xFFD97706),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopSellersCard({
    required bool isDark,
    required Color surfaceColor,
    required Color insetSurface,
    required Color borderColor,
    required List<BoxShadow> cardShadow,
    required List<MarketplaceOrder> orders,
  }) {
    final gmvBySeller = <String, double>{};
    final countBySeller = <String, int>{};
    for (final o in orders) {
      final name = o.sellerName.trim().isNotEmpty ? o.sellerName.trim() : 'Platform / EBS';
      gmvBySeller[name] = (gmvBySeller[name] ?? 0.0) + o.grandTotal;
      countBySeller[name] = (countBySeller[name] ?? 0) + 1;
    }

    final rankedSellers = [...widget.sellers]..sort((a, b) {
        final gmvCmp = (gmvBySeller[b.tradeName] ?? 0.0).compareTo(gmvBySeller[a.tradeName] ?? 0.0);
        if (gmvCmp != 0) return gmvCmp;
        return a.tradeName.compareTo(b.tradeName);
      });
    final topSellers = rankedSellers.take(4).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Top Sellers by Order GMV',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              TextButton(
                onPressed: widget.onNavigateToSellers,
                child: Text(
                  'All Sellers (${widget.sellers.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF059669),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (topSellers.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: insetSurface, borderRadius: BorderRadius.circular(8)),
              child: Text(
                'No sellers onboarded yet.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            )
          else
            ...topSellers.map((s) {
              final gmv = gmvBySeller[s.tradeName] ?? 0.0;
              final cnt = countBySeller[s.tradeName] ?? 0;
              return InkWell(
                onTap: () => widget.onSelectSeller(s),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: insetSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.storefront_rounded, size: 15, color: Color(0xFF2563EB)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tradeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Text(
                        '$cnt orders • ${_formatInr(gmv)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF059669),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _LiveVisitorsScreen extends StatefulWidget {
  final MarketingApiService marketingApi;
  final bool isDark;
  final VoidCallback onBack;

  const _LiveVisitorsScreen({
    required this.marketingApi,
    required this.isDark,
    required this.onBack,
  });

  @override
  State<_LiveVisitorsScreen> createState() => _LiveVisitorsScreenState();
}

class _LiveVisitorsScreenState extends State<_LiveVisitorsScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  StreamSubscription<int>? _wsSub;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _wsSub = WebSocketService().liveVisitorsUpdates.listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), () {
        if (mounted) _load(silent: true);
      });
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      if (silent && _data != null) {
        _refreshing = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final res = await widget.marketingApi.getLiveVisitorsDetails();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        if (_data == null) _error = 'Could not load live visitors. Please try again.';
      });
    }
  }

  String _relativeSeen(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return 'Active';
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.inSeconds < 5) return 'Just now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    return '${diff.inMinutes}m ago';
  }

  List<Map<String, dynamic>> _listOfMaps(String key) {
    final raw = _data?[key];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
    final cardBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final liveCount = (_data?['liveVisitors'] as num?)?.toInt() ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded, size: 16),
                label: Text(
                  'Back to Overview',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: border),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _loading && _data == null
                          ? 'Live Website Visitors'
                          : '$liveCount Live on Website',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      'Active right now on ebskrishidukaan.com (30s heartbeat while browsing • Instant WebSocket)',
                      style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
                    ),
                  ],
                ),
              ),
              if (_refreshing)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669)),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => _load(silent: true),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('Refresh'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textPrimary,
                    side: BorderSide(color: border),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildBody(
          isDark: isDark,
          surface: surface,
          cardBg: cardBg,
          border: border,
          textPrimary: textPrimary,
          textMuted: textMuted,
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildBody({
    required bool isDark,
    required Color surface,
    required Color cardBg,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
  }) {
    if (_loading && _data == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 64),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF059669)),
              const SizedBox(height: 14),
              Text(
                'Loading live website visitors...',
                style: GoogleFonts.plusJakartaSans(fontSize: 13.5, color: textMuted),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null && _data == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 56),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 34, color: Color(0xFFDC2626)),
              const SizedBox(height: 10),
              Text(_error!, style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textPrimary)),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => _load(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final byChannel = _listOfMaps('byChannel');
    final byDevice = _listOfMaps('byDevice');
    final byLocation = _listOfMaps('byLocation');
    final topPages = _listOfMaps('topPages');
    final sessions = _listOfMaps('sessions');

    if (sessions.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 56),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Center(
          child: Text(
            'No active visitors on ebskrishidukaan.com right now.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13.5, color: textMuted),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (byLocation.isNotEmpty)
              _buildBreakdownCard(
                title: 'BY LOCATION',
                items: byLocation.map((e) => '${e['location']}: ${e['count']}').toList(),
                accent: const Color(0xFF7C3AED),
                surface: surface,
                border: border,
                textPrimary: textPrimary,
                textMuted: textMuted,
              ),
            if (byChannel.isNotEmpty)
              _buildBreakdownCard(
                title: 'BY CHANNEL',
                items: byChannel.map((e) => '${e['channel']}: ${e['count']}').toList(),
                accent: const Color(0xFF059669),
                surface: surface,
                border: border,
                textPrimary: textPrimary,
                textMuted: textMuted,
              ),
            if (byDevice.isNotEmpty)
              _buildBreakdownCard(
                title: 'BY DEVICE',
                items: byDevice.map((e) => '${e['deviceType']}: ${e['count']}').toList(),
                accent: const Color(0xFF2563EB),
                surface: surface,
                border: border,
                textPrimary: textPrimary,
                textMuted: textMuted,
              ),
          ],
        ),
        if (topPages.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOP ACTIVE PAGES',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                ...topPages.take(8).map((p) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.link_rounded, size: 14, color: textMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${p['page'] ?? '/'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '${p['count']} live',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF059669),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ACTIVE SESSIONS (${sessions.length})',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 8),
              ...sessions.map((s) {
                final channel = '${s['channel'] ?? 'Direct'}';
                final page = '${s['currentPage'] ?? '/'}';
                final location = '${s['location'] ?? 'Unknown'}';
                final device = '${s['deviceType'] ?? 'Unknown'}';
                final inApp = '${s['inAppBrowser'] ?? ''}';
                final campaign = '${s['utmCampaign'] ?? ''}';
                final seen = _relativeSeen('${s['lastSeenAt'] ?? ''}');
                final metaParts = [
                  location,
                  device,
                  if (inApp.isNotEmpty) inApp,
                  if (campaign.isNotEmpty) 'Campaign: $campaign',
                ];
                return Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF059669).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          channel,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              page,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              metaParts.join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        seen,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: textMuted,
                        ),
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
  }

  Widget _buildBreakdownCard({
    required String title,
    required List<String> items,
    required Color accent,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: items.map((label) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _SevenDaySalesPainter extends CustomPainter {
  final List<int> dayCounts;
  final List<double> dayGmv;
  final List<DateTime> days;
  final List<String> dayNames;
  final double maxGmv;
  final int maxCount;
  final int? hoveredIndex;
  final bool isDark;
  final Color borderColor;
  final double leftAxisWidth;
  final double rightPadding;

  _SevenDaySalesPainter({
    required this.dayCounts,
    required this.dayGmv,
    required this.days,
    required this.dayNames,
    required this.maxGmv,
    required this.maxCount,
    required this.hoveredIndex,
    required this.isDark,
    required this.borderColor,
    required this.leftAxisWidth,
    required this.rightPadding,
  });

  String _compactVal(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}k';
    return '₹${v.round()}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const double topPad = 10;
    const double bottomPad = 22;
    final double plotW = (size.width - leftAxisWidth - rightPadding).clamp(20.0, size.width);
    final double plotH = (size.height - topPad - bottomPad).clamp(20.0, size.height);
    final double baselineY = topPad + plotH;

    final mutedColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final gridPaint = Paint()
      ..color = borderColor.withValues(alpha: isDark ? 0.5 : 0.75)
      ..strokeWidth = 1;

    final double safeMax = maxGmv > 0 ? maxGmv : (maxCount > 0 ? maxCount * 500.0 : 1000.0);

    // 1. Dashed gridlines + Y-axis labels
    const int steps = 3;
    for (int i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = baselineY - frac * plotH;
      double x = leftAxisWidth;
      while (x < leftAxisWidth + plotW) {
        final nextX = (x + 4.0).clamp(leftAxisWidth, leftAxisWidth + plotW);
        canvas.drawLine(Offset(x, y), Offset(nextX, y), gridPaint);
        x += 8.0;
      }
      final tp = TextPainter(
        text: TextSpan(
          text: maxGmv > 0 ? _compactVal(safeMax * frac) : (i == 0 ? '₹0' : _compactVal(safeMax * frac)),
          style: TextStyle(fontSize: 9.5, color: mutedColor, fontWeight: FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftAxisWidth - tp.width - 6, y - tp.height / 2));
    }

    final slotW = plotW / 7;
    double xFor(int i) => leftAxisWidth + (i + 0.5) * slotW;

    // 2. Gradient bars
    final barW = (slotW * 0.42).clamp(10.0, 24.0);
    for (int i = 0; i < 7; i++) {
      final val = maxGmv > 0 ? dayGmv[i] : dayCounts[i].toDouble();
      final ratio = maxGmv > 0
          ? (val / safeMax).clamp(0.0, 1.0)
          : (maxCount > 0 ? (dayCounts[i] / maxCount).clamp(0.0, 1.0) : 0.0);
      final bh = ratio > 0 ? (ratio * plotH * 0.88).clamp(5.0, plotH) : 3.0;
      final cx = xFor(i);
      final isHov = hoveredIndex == i;
      final isToday = i == 6;

      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW / 2, baselineY - bh, barW, bh),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final barPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: ratio > 0
              ? [
                  const Color(0xFF10B981).withValues(alpha: isHov || isToday ? 0.95 : 0.55),
                  const Color(0xFF059669).withValues(alpha: isHov || isToday ? 0.35 : 0.14),
                ]
              : [
                  borderColor.withValues(alpha: isHov || isToday ? 0.9 : 0.45),
                  borderColor.withValues(alpha: 0.15),
                ],
        ).createShader(rrect.outerRect);
      canvas.drawRRect(rrect, barPaint);
    }

    // 3. Smooth emerald trend line + area overlay
    final pts = <Offset>[];
    for (int i = 0; i < 7; i++) {
      final ratio = maxGmv > 0
          ? (dayGmv[i] / safeMax).clamp(0.0, 1.0)
          : (maxCount > 0 ? (dayCounts[i] / maxCount).clamp(0.0, 1.0) : 0.0);
      pts.add(Offset(xFor(i), baselineY - ratio * plotH * 0.88));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(pts.last.dx, baselineY)
      ..lineTo(pts.first.dx, baselineY)
      ..close();

    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF10B981).withValues(alpha: 0.22),
            const Color(0xFF10B981).withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(leftAxisWidth, topPad, plotW, plotH)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = const Color(0xFF10B981)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    // 4. Data dots & X-axis labels
    for (int i = 0; i < 7; i++) {
      final isHov = hoveredIndex == i;
      final isToday = i == 6;
      if (isHov || isToday || dayCounts[i] > 0) {
        if (isHov) {
          canvas.drawCircle(pts[i], 7, Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.25));
        }
        canvas.drawCircle(pts[i], isHov ? 4.0 : 3.0, Paint()..color = const Color(0xFF10B981));
        canvas.drawCircle(pts[i], isHov ? 1.8 : 1.3, Paint()..color = Colors.white);
      }

      final label = isToday ? 'Today' : dayNames[days[i].weekday - 1];
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: (isToday || isHov) ? FontWeight.w800 : FontWeight.w600,
            color: isHov
                ? const Color(0xFF10B981)
                : (isToday ? (isDark ? Colors.white : const Color(0xFF0F172A)) : mutedColor),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(xFor(i) - tp.width / 2, baselineY + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _SevenDaySalesPainter old) {
    return old.dayCounts != dayCounts ||
        old.dayGmv != dayGmv ||
        old.hoveredIndex != hoveredIndex ||
        old.isDark != isDark ||
        old.maxGmv != maxGmv;
  }
}
