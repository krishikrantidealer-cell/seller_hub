import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:seller_hub/core/di/injection_container.dart';
import 'package:seller_hub/data/services/marketing_api_service.dart';
import 'package:seller_hub/logic/auth/auth_bloc.dart';

class MarketingWorkspaceView extends StatefulWidget {
  final int initialTab;
  final ValueChanged<int>? onTabChanged;

  const MarketingWorkspaceView({
    super.key,
    this.initialTab = 0,
    this.onTabChanged,
  });

  @override
  State<MarketingWorkspaceView> createState() => _MarketingWorkspaceViewState();
}

class _MarketingWorkspaceViewState extends State<MarketingWorkspaceView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final MarketingApiService _api;

  String _datePreset = '30d';
  late DateTime _fromDate;
  late DateTime _toDate;

  bool _isLoading = true;
  String? _error;

  Map<String, dynamic> _overview = const {};
  Map<String, dynamic> _trends = const {};
  List<Map<String, dynamic>> _channels = const [];

  String? _globalChannelFilter;
  String? _orderStatusFilter;
  String? _paymentStatusFilter;
  String? _deviceFilter;
  String _stateFilter = '';
  String _pincodeFilter = '';
  bool _showFilters = false;
  final TextEditingController _stateCtrl = TextEditingController();
  final TextEditingController _pincodeCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _campaigns = const [];
  List<Map<String, dynamic>> _landingPages = const [];
  Map<String, dynamic> _deliveriesSummary = const {};
  List<Map<String, dynamic>> _deliveries = const [];
  String? _deliveryTargetFilter;
  String? _deliveryStatusFilter;
  String? _retryingDeliveryId;

  List<Map<String, dynamic>> _orders = const [];
  int _ordersTotal = 0;
  int _ordersPage = 0;
  static const int _ordersPageSize = 25;
  bool _ordersLoading = false;
  String? _ordersChannelFilter;
  String _ordersQuery = '';
  final TextEditingController _ordersSearchCtrl = TextEditingController();

  String? _campaignChannelFilter;
  String _campaignQuery = '';
  final TextEditingController _campaignSearchCtrl = TextEditingController();
  int _trafficSubTab = 0;
  bool _isExporting = false;
  String _trendMode = 'combined'; // 'combined' | 'revenue' | 'orders'
  int? _hoveredTrendIndex;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && _tabController.index != widget.initialTab) {
        widget.onTabChanged?.call(_tabController.index);
      }
    });
    _api = MarketingApiService(apiClient: InjectionContainer.instance.apiClient);
    _applyPreset('30d', reload: false);
    _loadAll();
  }

  @override
  void didUpdateWidget(covariant MarketingWorkspaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialTab.clamp(0, 4);
    if (next != oldWidget.initialTab && _tabController.index != next) {
      _tabController.animateTo(next);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _tabController.dispose();
    _campaignSearchCtrl.dispose();
    _ordersSearchCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _applyPreset(String preset, {bool reload = true}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime from = today.subtract(const Duration(days: 29));
    DateTime to = today;

    switch (preset) {
      case 'today':
        from = today;
        to = today;
        break;
      case 'yesterday':
        from = today.subtract(const Duration(days: 1));
        to = today.subtract(const Duration(days: 1));
        break;
      case '7d':
        from = today.subtract(const Duration(days: 6));
        to = today;
        break;
      case '30d':
        from = today.subtract(const Duration(days: 29));
        to = today;
        break;
      case 'this_month':
        from = DateTime(today.year, today.month, 1);
        to = today;
        break;
      case 'last_month':
        final firstThisMonth = DateTime(today.year, today.month, 1);
        to = firstThisMonth.subtract(const Duration(days: 1));
        from = DateTime(to.year, to.month, 1);
        break;
    }

    setState(() {
      _datePreset = preset;
      _fromDate = from;
      _toDate = to;
    });
    if (reload) _loadAll();
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: _fromDate, end: _toDate),
    );
    if (picked != null) {
      setState(() {
        _datePreset = 'custom';
        _fromDate = picked.start;
        _toDate = picked.end;
      });
      _loadAll();
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final from = _fmtDate(_fromDate);
    final to = _fmtDate(_toDate);

    try {
      final results = await Future.wait([
        _api.getOverview(
          from: from,
          to: to,
          channel: _globalChannelFilter,
          orderStatus: _orderStatusFilter,
          paymentStatus: _paymentStatusFilter,
          deviceType: _deviceFilter,
          state: _stateFilter,
          pincode: _pincodeFilter,
        ),
        _api.getChannels(from: from, to: to),
        _api.getCampaigns(
          from: from,
          to: to,
          channel: _campaignChannelFilter,
          query: _campaignQuery,
        ),
        _api.getLandingPages(from: from, to: to),
        _api.getRules(),
        _api.getDeliveries(
          target: _deliveryTargetFilter,
          status: _deliveryStatusFilter,
        ),
        _api.getOrders(
          from: from,
          to: to,
          channel: _ordersChannelFilter ?? _globalChannelFilter,
          orderStatus: _orderStatusFilter,
          paymentStatus: _paymentStatusFilter,
          deviceType: _deviceFilter,
          state: _stateFilter,
          pincode: _pincodeFilter,
          query: _ordersQuery,
          page: _ordersPage,
          size: _ordersPageSize,
        ),
        _api.getTrends(
          from: from,
          to: to,
          channel: _globalChannelFilter,
          orderStatus: _orderStatusFilter,
          paymentStatus: _paymentStatusFilter,
          deviceType: _deviceFilter,
          state: _stateFilter,
          pincode: _pincodeFilter,
        ),
      ]);
      if (!mounted) return;
      final delivRes = results[5] as Map<String, dynamic>;
      final delivSummary = delivRes['summary'] is Map
          ? Map<String, dynamic>.from(delivRes['summary'] as Map)
          : <String, dynamic>{};
      final delivItems = (delivRes['items'] is List)
          ? (delivRes['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final ordersRes = results[6] as Map<String, dynamic>;
      final orderItems = (ordersRes['items'] is List)
          ? (ordersRes['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      final ordersTotal = (ordersRes['total'] as num?)?.toInt() ?? orderItems.length;
      setState(() {
        _overview = results[0] as Map<String, dynamic>;
        _channels = results[1] as List<Map<String, dynamic>>;
        _campaigns = results[2] as List<Map<String, dynamic>>;
        _landingPages = results[3] as List<Map<String, dynamic>>;
        _deliveriesSummary = delivSummary;
        _deliveries = delivItems;
        _orders = orderItems;
        _ordersTotal = ordersTotal;
        _trends = results[7] as Map<String, dynamic>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _reloadCampaigns() async {
    try {
      final rows = await _api.getCampaigns(
        from: _fmtDate(_fromDate),
        to: _fmtDate(_toDate),
        channel: _campaignChannelFilter,
        query: _campaignQuery,
      );
      if (mounted) setState(() => _campaigns = rows);
    } catch (_) {}
  }

  double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0.0;
  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

  String _fmtCurrency(dynamic v) {
    final val = _num(v);
    return val % 1 == 0 ? '₹${val.toStringAsFixed(0)}' : '₹${val.toStringAsFixed(2)}';
  }

  String _fmtPct(dynamic v) => '${_num(v).toStringAsFixed(1)}%';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
    final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final session = context.watch<AuthBloc>().state.session;
    final canExport = (session?.isAdmin ?? false) || (session?.hasPermission('MARKETING_EXPORT') ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Header & Date Range Presets
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Marketing Attribution & Intelligence',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'First-party attribution truth (${_fmtDate(_fromDate)} to ${_fmtDate(_toDate)} IST)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: textMuted,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final entry in const [
                          ('today', 'Today'),
                          ('yesterday', 'Yesterday'),
                          ('7d', '7D'),
                          ('30d', '30D'),
                          ('this_month', 'This Month'),
                          ('last_month', 'Last Month'),
                        ])
                          InkWell(
                            borderRadius: BorderRadius.circular(7),
                            onTap: () => _applyPreset(entry.$1),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: _datePreset == entry.$1
                                    ? const Color(0xFF059669)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                entry.$2,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _datePreset == entry.$1 ? Colors.white : textMuted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: _pickCustomRange,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: _datePreset == 'custom'
                            ? const Color(0xFF059669).withValues(alpha: 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: _datePreset == 'custom' ? const Color(0xFF059669) : border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.date_range_rounded,
                            size: 15,
                            color: _datePreset == 'custom' ? const Color(0xFF059669) : textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _datePreset == 'custom'
                                ? '${_fmtDate(_fromDate)} → ${_fmtDate(_toDate)}'
                                : 'Custom',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _datePreset == 'custom' ? const Color(0xFF059669) : textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Builder(builder: (_) {
                    final activeCount = [
                      _globalChannelFilter,
                      _orderStatusFilter,
                      _paymentStatusFilter,
                      _deviceFilter,
                      _stateFilter.isNotEmpty ? _stateFilter : null,
                      _pincodeFilter.isNotEmpty ? _pincodeFilter : null,
                    ].where((e) => e != null && e.isNotEmpty).length;
                    final active = _showFilters || activeCount > 0;
                    return InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => setState(() => _showFilters = !_showFilters),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF059669).withValues(alpha: 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: active ? const Color(0xFF059669) : border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _showFilters ? Icons.filter_list_off_rounded : Icons.filter_list_rounded,
                              size: 15,
                              color: active ? const Color(0xFF059669) : textMuted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              activeCount > 0 ? 'Filters ($activeCount)' : 'Filters',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: active ? const Color(0xFF059669) : textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: _loadAll,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: border),
                      ),
                      child: Icon(Icons.refresh_rounded, size: 17, color: textMuted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_showFilters) ...[
          const SizedBox(height: 10),
          _buildGranularFiltersBar(surface, border, textMuted),
        ],
        const SizedBox(height: 14),

        // Sub-navigation Tabs
        Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: const Color(0xFF059669),
            unselectedLabelColor: textMuted,
            indicatorColor: const Color(0xFF059669),
            labelStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w800),
            tabs: const [
              Tab(icon: Icon(Icons.analytics_outlined, size: 16), text: 'Overview'),
              Tab(icon: Icon(Icons.shopping_bag_outlined, size: 16), text: 'Orders'),
              Tab(icon: Icon(Icons.hub_outlined, size: 16), text: 'Traffic & Campaigns'),
              Tab(icon: Icon(Icons.download_rounded, size: 16), text: 'Reports'),
              Tab(icon: Icon(Icons.sync_alt_rounded, size: 16), text: 'Ad Platform Sync'),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_error != null)
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFDC2626).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_error!, style: const TextStyle(color: Color(0xFFDC2626))),
          ),

        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 60),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          SizedBox(
            height: 760,
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(surface, border, textPrimary, textMuted),
                _buildOrdersTab(surface, border, textPrimary, textMuted),
                _buildTrafficAndCampaignsTab(surface, border, textPrimary, textMuted),
                _buildReportsAndRulesTab(
                  surface,
                  border,
                  textPrimary,
                  textMuted,
                  canExport: canExport,
                ),
                _buildDeliveriesTab(surface, border, textPrimary, textMuted),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildOverviewTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    final current = _overview['current'] is Map
        ? Map<String, dynamic>.from(_overview['current'] as Map)
        : _overview;
    final previous = _overview['previous'] is Map
        ? Map<String, dynamic>.from(_overview['previous'] as Map)
        : const <String, dynamic>{};

    final totalOrders = _int(current['totalOrders']);
    final paidOrders = _int(current['paidOrders']);
    final deliveredOrders = _int(current['deliveredOrders']);
    final cancelledOrders = _int(current['cancelledOrders']);
    final rtoOrders = _int(current['rtoOrders']);
    final visitors = _int(current['visitors']);
    final firstTime = _int(current['firstTimeCustomers']);
    final returning = _int(current['returningCustomers']);
    final paidVal = _fmtCurrency(current['paidOrderValue']);
    final delivRev = _fmtCurrency(current['deliveredRevenue']);
    final aov = _fmtCurrency(current['aov']);
    final convRate = _fmtPct(current['conversionRate']);

    final topChannel = _channels.isNotEmpty
        ? (_channels.first['channel']?.toString() ?? 'Direct')
        : '—';

    Widget summaryCard({
      required IconData icon,
      required String title,
      required String primaryValue,
      required Color accent,
      required String explanation,
      String? secondaryLine,
      String? prevLine,
    }) {
      return Container(
        constraints: const BoxConstraints(minHeight: 168),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 17, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              primaryValue,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              explanation,
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
            ),
            if (secondaryLine != null) ...[
              const SizedBox(height: 6),
              Text(
                secondaryLine,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ],
            if (prevLine != null) ...[
              const SizedBox(height: 4),
              Text(
                prevLine,
                style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: textMuted),
              ),
            ],
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF059669).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.insights_rounded, color: Color(0xFF059669), size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'In this period, $visitors website visitors generated $totalOrders orders ($paidOrders paid, $paidVal total paid value) at a $convRate conversion rate. Top traffic source: $topChannel.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 1000 ? 4 : (box.maxWidth >= 560 ? 2 : 1);
              final cardWidth = (box.maxWidth - (12 * (cols - 1))) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: summaryCard(
                      icon: Icons.payments_outlined,
                      title: 'Revenue & Paid Orders',
                      primaryValue: paidVal,
                      accent: const Color(0xFF059669),
                      explanation: '$paidOrders paid orders • Avg order $aov',
                      secondaryLine: 'Delivered revenue: $delivRev',
                      prevLine: previous.isNotEmpty
                          ? 'Prev period: ${_fmtCurrency(previous['paidOrderValue'])}'
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: summaryCard(
                      icon: Icons.shopping_bag_outlined,
                      title: 'Orders & Fulfilment',
                      primaryValue: '$totalOrders Orders',
                      accent: const Color(0xFF2563EB),
                      explanation: '$deliveredOrders delivered • $cancelledOrders cancelled • $rtoOrders RTO',
                      secondaryLine: 'Click Orders tab for attribution per order',
                      prevLine: previous.isNotEmpty
                          ? 'Prev period: ${_int(previous['totalOrders'])} orders'
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: summaryCard(
                      icon: Icons.trending_up_rounded,
                      title: 'Traffic & Conversion',
                      primaryValue: '$visitors Visitors',
                      accent: const Color(0xFF0284C7),
                      explanation: 'Order conversion rate: $convRate',
                      secondaryLine: 'Top source: $topChannel',
                      prevLine: previous.isNotEmpty
                          ? 'Prev period: ${_int(previous['visitors'])} visitors'
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: summaryCard(
                      icon: Icons.people_outline_rounded,
                      title: 'Customer Mix',
                      primaryValue: '$firstTime New / $returning Repeat',
                      accent: const Color(0xFF7C3AED),
                      explanation: 'First-time vs repeat buyers',
                      secondaryLine: 'Average order value: $aov',
                      prevLine: previous.isNotEmpty
                          ? 'Prev period AOV: ${_fmtCurrency(previous['aov'])}'
                          : null,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _buildOverviewChartsSection(surface, border, textPrimary, textMuted),
        ],
      ),
    );
  }

  Widget _infoBanner(IconData icon, Color accent, String message, Color textPrimary) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrafficAndCampaignsTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              for (final item in const [
                (0, Icons.hub_outlined, 'Traffic Channels'),
                (1, Icons.campaign_outlined, 'Ad Campaigns'),
                (2, Icons.web_outlined, 'Landing Pages'),
              ])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _trafficSubTab = item.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                      decoration: BoxDecoration(
                        color: _trafficSubTab == item.$1
                            ? const Color(0xFF059669)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.$2,
                            size: 16,
                            color: _trafficSubTab == item.$1 ? Colors.white : textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            item.$3,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _trafficSubTab == item.$1 ? Colors.white : textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _trafficSubTab == 0
              ? _buildChannelsTab(surface, border, textPrimary, textMuted)
              : (_trafficSubTab == 1
                  ? _buildCampaignsTab(surface, border, textPrimary, textMuted)
                  : _buildLandingPagesTab(surface, border, textPrimary, textMuted)),
        ),
      ],
    );
  }

  Widget _channelPill(String channel) {
    final lower = channel.toLowerCase();
    final Color color = lower.contains('meta')
        ? const Color(0xFF2563EB)
        : (lower.contains('google ads')
            ? const Color(0xFF059669)
            : (lower.contains('organic')
                ? const Color(0xFF0284C7)
                : (lower.contains('direct')
                    ? const Color(0xFF7C3AED)
                    : const Color(0xFFD97706))));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        channel,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Widget _buildChannelsTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoBanner(
            Icons.hub_outlined,
            const Color(0xFF7C3AED),
            'Compare where your visitors and sales come from (Meta Ads, Google Ads, Google Search, Direct, WhatsApp). Click any row to view its specific ad campaigns.',
            textPrimary,
          ),
          Text(
            'Traffic Source Performance',
            style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _channels.isEmpty
                ? Center(child: Text('No channel data for selected period.', style: TextStyle(color: textMuted)))
                : LayoutBuilder(
                    builder: (context, constraints) => Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              showCheckboxColumn: false,
                              headingRowHeight: 44,
                              dataRowMinHeight: 48,
                              dataRowMaxHeight: 54,
                              horizontalMargin: 18,
                              columnSpacing: 22,
                              headingRowColor: WidgetStatePropertyAll(
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF8FAFC),
                              ),
                              headingTextStyle: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textMuted,
                              ),
                              columns: const [
                                DataColumn(label: Text('Channel')),
                                DataColumn(label: Text('Visits'), numeric: true),
                                DataColumn(label: Text('Customers'), numeric: true),
                                DataColumn(label: Text('Orders'), numeric: true),
                                DataColumn(label: Text('Paid'), numeric: true),
                                DataColumn(label: Text('Delivered'), numeric: true),
                                DataColumn(label: Text('Cancelled'), numeric: true),
                                DataColumn(label: Text('RTO'), numeric: true),
                                DataColumn(label: Text('Revenue'), numeric: true),
                                DataColumn(label: Text('AOV'), numeric: true),
                                DataColumn(label: Text('Conv %'), numeric: true),
                                DataColumn(label: Text('Avg Days'), numeric: true),
                              ],
                              rows: _channels.map((c) {
                                final ch = c['channel']?.toString() ?? 'Direct';
                                return DataRow(
                                  onSelectChanged: (_) {
                                    setState(() {
                                      _campaignChannelFilter = ch;
                                      _trafficSubTab = 1;
                                    });
                                    _reloadCampaigns();
                                  },
                                  cells: [
                                    DataCell(_channelPill(ch)),
                                    DataCell(Text('${_int(c['visitors'])}')),
                                    DataCell(Text('${_int(c['uniqueCustomers'])}')),
                                    DataCell(Text('${_int(c['orders'])}')),
                                    DataCell(Text('${_int(c['paidOrders'])}')),
                                    DataCell(Text('${_int(c['deliveredOrders'])}')),
                                    DataCell(Text('${_int(c['cancelledOrders'])}')),
                                    DataCell(Text('${_int(c['rtoOrders'])}')),
                                    DataCell(Text(_fmtCurrency(c['paidOrderValue'] ?? c['deliveredRevenue'] ?? c['createdOrderValue']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF059669)))),
                                    DataCell(Text(_fmtCurrency(c['aov']))),
                                    DataCell(Text(_fmtPct(c['conversionRate']))),
                                    DataCell(Text(_num(c['avgDaysToConvert']).toStringAsFixed(1))),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCampaignsTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    final channelOptions = <String>{'All', ..._channels.map((e) => e['channel']?.toString() ?? 'Direct')};
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoBanner(
            Icons.campaign_outlined,
            const Color(0xFF059669),
            'Shows performance for individual ad campaigns (from utm_campaign links in Meta Ads or Google Ads). Campaigns appear automatically once shoppers click your ads.',
            textPrimary,
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _campaignSearchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search campaign, source, or ID...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onChanged: (v) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                      _campaignQuery = v.trim();
                      _reloadCampaigns();
                    });
                  },
                  onSubmitted: (v) {
                    _searchDebounce?.cancel();
                    _campaignQuery = v.trim();
                    _reloadCampaigns();
                  },
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: channelOptions.contains(_campaignChannelFilter) ? _campaignChannelFilter! : 'All',
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Channel',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: channelOptions
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _campaignChannelFilter = (v == null || v == 'All') ? null : v);
                    _reloadCampaigns();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _campaigns.isEmpty
                ? Center(child: Text('No campaign attribution records found.', style: TextStyle(color: textMuted)))
                : LayoutBuilder(
                    builder: (context, constraints) => Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              showCheckboxColumn: false,
                              headingRowHeight: 44,
                              dataRowMinHeight: 48,
                              dataRowMaxHeight: 54,
                              horizontalMargin: 18,
                              columnSpacing: 22,
                              headingRowColor: WidgetStatePropertyAll(
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF8FAFC),
                              ),
                              headingTextStyle: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textMuted,
                              ),
                              columns: const [
                                DataColumn(label: Text('Campaign')),
                                DataColumn(label: Text('Channel')),
                                DataColumn(label: Text('Source / Medium')),
                                DataColumn(label: Text('UTM ID')),
                                DataColumn(label: Text('Orders'), numeric: true),
                                DataColumn(label: Text('Paid'), numeric: true),
                                DataColumn(label: Text('Delivered'), numeric: true),
                                DataColumn(label: Text('Cancelled'), numeric: true),
                                DataColumn(label: Text('RTO'), numeric: true),
                                DataColumn(label: Text('Revenue'), numeric: true),
                                DataColumn(label: Text('AOV'), numeric: true),
                              ],
                              rows: _campaigns.map((c) {
                                final ch = c['channel']?.toString() ?? 'Direct';
                                return DataRow(cells: [
                                  DataCell(Text(c['utmCampaign']?.toString() ?? '(not set)', style: const TextStyle(fontWeight: FontWeight.w700))),
                                  DataCell(_channelPill(ch)),
                                  DataCell(Text('${c['utmSource'] ?? '-'} / ${c['utmMedium'] ?? '-'}')),
                                  DataCell(Text(c['utmId']?.toString() ?? '-')),
                                  DataCell(Text('${_int(c['orders'])}')),
                                  DataCell(Text('${_int(c['paidOrders'])}')),
                                  DataCell(Text('${_int(c['deliveredOrders'])}')),
                                  DataCell(Text('${_int(c['cancelledOrders'])}')),
                                  DataCell(Text('${_int(c['rtoOrders'])}')),
                                  DataCell(Text(_fmtCurrency(c['paidOrderValue'] ?? c['deliveredRevenue'] ?? c['createdOrderValue']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF059669)))),
                                  DataCell(Text(_fmtCurrency(c['aov']))),
                                ]);
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandingPagesTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoBanner(
            Icons.web_outlined,
            const Color(0xFF0284C7),
            'Shows which pages on ebskrishidukaan.com shoppers land on first, and how often those pages turn into orders.',
            textPrimary,
          ),
          Expanded(
            child: _landingPages.isEmpty
                ? Center(child: Text('No landing page visits recorded yet.', style: TextStyle(color: textMuted)))
                : LayoutBuilder(
                    builder: (context, constraints) => Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: constraints.maxWidth),
                            child: DataTable(
                              showCheckboxColumn: false,
                              headingRowHeight: 44,
                              dataRowMinHeight: 48,
                              dataRowMaxHeight: 54,
                              horizontalMargin: 18,
                              columnSpacing: 22,
                              headingRowColor: WidgetStatePropertyAll(
                                Theme.of(context).brightness == Brightness.dark
                                    ? const Color(0xFF0F172A)
                                    : const Color(0xFFF8FAFC),
                              ),
                              headingTextStyle: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textMuted,
                              ),
                              columns: const [
                                DataColumn(label: Text('Landing Page URL')),
                                DataColumn(label: Text('Visits'), numeric: true),
                                DataColumn(label: Text('Orders'), numeric: true),
                                DataColumn(label: Text('Revenue'), numeric: true),
                                DataColumn(label: Text('Conv %'), numeric: true),
                              ],
                              rows: _landingPages.map((lp) {
                                final rawUrl = lp['landingPageUrl']?.toString() ?? '/';
                                final cleanUrl = rawUrl.replaceAll('/#/', '/');
                                return DataRow(cells: [
                                  DataCell(Text(cleanUrl, style: const TextStyle(fontWeight: FontWeight.w600))),
                                  DataCell(Text('${_int(lp['visitors'])}')),
                                  DataCell(Text('${_int(lp['orders'])}')),
                                  DataCell(Text(_fmtCurrency(lp['deliveredRevenue']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF059669)))),
                                  DataCell(Text(_fmtPct(lp['conversionRate']))),
                                ]);
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsAndRulesTab(
    Color surface,
    Color border,
    Color textPrimary,
    Color textMuted, {
    required bool canExport,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateRange = '${_fmtDate(_fromDate)} to ${_fmtDate(_toDate)}';

    Widget exportCard({
      required IconData icon,
      required Color accent,
      required String title,
      required String description,
      required List<String> fields,
      required String buttonLabel,
      required VoidCallback onPressed,
    }) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accent.withValues(alpha: 0.3)),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: border),
                  ),
                  child: Text(
                    'UTF-8 CSV',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              description,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                height: 1.45,
                color: textMuted,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: fields
                  .map(
                    (f) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        f,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.date_range_rounded, size: 14, color: textMuted),
                const SizedBox(width: 6),
                Text(
                  dateRange,
                  style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton.icon(
                onPressed: (!canExport || _isExporting) ? null : onPressed,
                icon: Icon(
                  _isExporting ? Icons.hourglass_top_rounded : Icons.download_rounded,
                  size: 17,
                ),
                label: Text(
                  _isExporting ? 'Generating CSV...' : buttonLabel,
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final cards = [
      exportCard(
        icon: Icons.receipt_long_rounded,
        accent: const Color(0xFF059669),
        title: 'Order Attribution Report',
        description:
            'Complete order-by-order breakdown with first-touch & last-touch journeys, UTM parameters, ad click IDs, and conversion time.',
        fields: const ['Order ID', 'Channel', 'First/Last Touch', 'UTMs & Click IDs', 'Revenue'],
        buttonLabel: 'Download Orders CSV',
        onPressed: () async {
          setState(() => _isExporting = true);
          try {
            await _api.downloadAttributionCsv(
              from: _fmtDate(_fromDate),
              to: _fmtDate(_toDate),
              channel: _campaignChannelFilter,
            );
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Export failed: $e')),
              );
            }
          } finally {
            if (mounted) setState(() => _isExporting = false);
          }
        },
      ),
      exportCard(
        icon: Icons.hub_outlined,
        accent: const Color(0xFF0284C7),
        title: 'Traffic Channels Report',
        description:
            'Channel-level ROI summary comparing Direct, Meta Ads, Google Ads, Organic Search, and Social across visits and paid revenue.',
        fields: const ['Channel', 'Visits', 'Orders', 'Paid Revenue', 'AOV', 'Conv %'],
        buttonLabel: 'Download Channels CSV',
        onPressed: () async {
          setState(() => _isExporting = true);
          try {
            await _api.downloadChannelsCsv(
              from: _fmtDate(_fromDate),
              to: _fmtDate(_toDate),
            );
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Channel export failed: $e')),
              );
            }
          } finally {
            if (mounted) setState(() => _isExporting = false);
          }
        },
      ),
      exportCard(
        icon: Icons.campaign_outlined,
        accent: const Color(0xFF7C3AED),
        title: 'Ad Campaigns Report',
        description:
            'Granular UTM campaign performance showing source, medium, campaign ID, orders, revenue, and conversion rate per ad campaign.',
        fields: const ['utm_campaign', 'Source / Medium', 'UTM ID', 'Orders', 'Revenue'],
        buttonLabel: 'Download Campaigns CSV',
        onPressed: () async {
          setState(() => _isExporting = true);
          try {
            await _api.downloadCampaignsCsv(
              from: _fmtDate(_fromDate),
              to: _fmtDate(_toDate),
              channel: _campaignChannelFilter,
              query: _campaignQuery,
            );
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Campaign export failed: $e')),
              );
            }
          } finally {
            if (mounted) setState(() => _isExporting = false);
          }
        },
      ),
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _infoBanner(
            Icons.download_rounded,
            const Color(0xFF059669),
            'Download Excel-ready CSV reports for orders, traffic channels, or ad campaigns. All exports respect your selected date range.',
            textPrimary,
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 960) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[1]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[2]),
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cards[0],
                  const SizedBox(height: 12),
                  cards[1],
                  const SizedBox(height: 12),
                  cards[2],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _reloadDeliveries() async {
    try {
      final delivRes = await _api.getDeliveries(
        target: _deliveryTargetFilter,
        status: _deliveryStatusFilter,
      );
      if (!mounted) return;
      setState(() {
        _deliveriesSummary = delivRes['summary'] is Map
            ? Map<String, dynamic>.from(delivRes['summary'] as Map)
            : <String, dynamic>{};
        _deliveries = (delivRes['items'] is List)
            ? (delivRes['items'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
            : <Map<String, dynamic>>[];
      });
    } catch (_) {}
  }

  Future<void> _retryDelivery(String id) async {
    setState(() => _retryingDeliveryId = id);
    try {
      final updated = await _api.retryDelivery(id);
      if (!mounted) return;
      await _reloadDeliveries();
      if (!mounted) return;
      final st = updated['status']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            st == 'SENT'
                ? 'Delivery succeeded!'
                : 'Retry finished with status: $st',
          ),
          backgroundColor:
              st == 'SENT' ? const Color(0xFF059669) : const Color(0xFFD97706),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Retry failed: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _retryingDeliveryId = null);
    }
  }

  Widget _buildDeliveriesTab(
      Color surface, Color border, Color textPrimary, Color textMuted) {
    final total = _int(_deliveriesSummary['total']);
    final sent = _int(_deliveriesSummary['sent']);
    final pendingRetry = _int(_deliveriesSummary['pendingRetry']);
    final deadLetter = _int(_deliveriesSummary['deadLetter']);
    final skipped = _int(_deliveriesSummary['skipped']);

    Widget statPill(String label, String helper, int val, Color color, double width) {
      return Container(
        width: width,
        height: 112,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5, fontWeight: FontWeight.w700, color: textPrimary),
            ),
            Text('$val',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 22, fontWeight: FontWeight.w800, color: color)),
            Text(
              helper,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(fontSize: 10.5, color: textMuted),
            ),
          ],
        ),
      );
    }

    String friendlyTarget(String target) {
      switch (target.toUpperCase()) {
        case 'META_CAPI':
          return 'Meta Ads (Facebook / IG)';
        case 'GA4_MP':
          return 'Google Analytics (GA4)';
        default:
          return target;
      }
    }

    String friendlyStatus(String status) {
      switch (status.toUpperCase()) {
        case 'SENT':
          return 'DELIVERED';
        case 'FAILED':
          return 'FAILED';
        case 'PENDING':
          return 'WAITING';
        case 'DEAD_LETTER':
          return 'NEEDS ATTENTION';
        case 'SKIPPED':
          return 'NOT CONFIGURED';
        default:
          return status;
      }
    }

    Color statusColor(String status) {
      switch (status.toUpperCase()) {
        case 'SENT':
          return const Color(0xFF059669);
        case 'FAILED':
        case 'DEAD_LETTER':
          return const Color(0xFFDC2626);
        case 'SKIPPED':
        case 'PENDING':
          return const Color(0xFFD97706);
        default:
          return textMuted;
      }
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.sync_alt_rounded, color: Color(0xFF0284C7), size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Whenever a customer places a paid order, the system automatically notifies Meta Ads and Google Analytics so your ad campaigns know which ads brought sales. If a send fails, it retries automatically — or you can click Retry below.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 900 ? 5 : (box.maxWidth >= 520 ? 3 : 2);
              final cardWidth = (box.maxWidth - (12 * (cols - 1))) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  statPill('Total Sales Synced', 'Orders reported to ad platforms', total, textPrimary, cardWidth),
                  statPill('Delivered OK', 'Received by Meta & Google', sent, const Color(0xFF059669), cardWidth),
                  statPill('Waiting to Retry', 'System will retry automatically', pendingRetry, const Color(0xFFD97706), cardWidth),
                  statPill('Needs Attention', 'Failed 5+ times — click Retry', deadLetter, const Color(0xFFDC2626), cardWidth),
                  statPill('Not Configured', 'Old orders before token setup', skipped, textMuted, cardWidth),
                ],
              );
            },
          ),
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
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Order Sync History (Meta Ads & Google Analytics)',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    SizedBox(
                      width: 215,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _deliveryTargetFilter,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'Platform',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const [
                          DropdownMenuItem(value: null, child: Text('All Platforms')),
                          DropdownMenuItem(value: 'META_CAPI', child: Text('Meta Ads (Facebook/IG)')),
                          DropdownMenuItem(value: 'GA4_MP', child: Text('Google Analytics (GA4)')),
                        ],
                        onChanged: (v) {
                          setState(() => _deliveryTargetFilter = v);
                          _reloadDeliveries();
                        },
                      ),
                    ),
                    SizedBox(
                      width: 175,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _deliveryStatusFilter,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: 'Status',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: const [
                          DropdownMenuItem(value: null, child: Text('All Statuses')),
                          DropdownMenuItem(value: 'SENT', child: Text('Delivered')),
                          DropdownMenuItem(value: 'FAILED', child: Text('Failed')),
                          DropdownMenuItem(value: 'SKIPPED', child: Text('Not Configured')),
                        ],
                        onChanged: (v) {
                          setState(() => _deliveryStatusFilter = v);
                          _reloadDeliveries();
                        },
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _reloadDeliveries,
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text('Refresh'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_deliveries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No order sync records yet. As soon as a customer completes a paid order, you will see here whether Meta Ads and Google Analytics received it.',
                        style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textMuted),
                      ),
                    ),
                  )
                else
                  ...() {
                    final grouped = <String, List<Map<String, dynamic>>>{};
                    for (final d in _deliveries) {
                      final evId = d['eventId']?.toString() ?? d['id']?.toString() ?? '';
                      grouped.putIfAbsent(evId, () => <Map<String, dynamic>>[]).add(d);
                    }
                    return grouped.entries.map((entry) {
                      final evId = entry.key;
                      final cleanOrderNo = evId.startsWith('pur_') ? evId.substring(4) : evId;
                      final rows = entry.value;
                      final anyFailed = rows.any((r) {
                        final s = r['status']?.toString().toUpperCase() ?? '';
                        return s == 'FAILED' || s == 'DEAD_LETTER';
                      });
                      final allSent = rows.every((r) => (r['status']?.toString().toUpperCase() ?? '') == 'SENT');
                      final overallStatus = allSent ? 'SENT' : (anyFailed ? 'FAILED' : (rows.first['status']?.toString() ?? 'PENDING'));
                      final overallLabel = allSent ? 'SYNCED' : friendlyStatus(overallStatus);
                      final overallCol = statusColor(overallStatus);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: overallCol.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    overallLabel,
                                    style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11, fontWeight: FontWeight.w800, color: overallCol),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Order #$cleanOrderNo',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: rows.map((d) {
                                final id = d['id']?.toString() ?? '';
                                final target = d['target']?.toString() ?? '';
                                final st = d['status']?.toString() ?? '';
                                final httpCode = d['lastHttpStatus'];
                                final err = d['lastError']?.toString() ?? '';
                                final canRetry = d['canRetry'] == true;
                                final isRetrying = _retryingDeliveryId == id;
                                final col = statusColor(st);
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: col.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: col.withValues(alpha: 0.25)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        st.toUpperCase() == 'SENT'
                                            ? Icons.check_circle_outline_rounded
                                            : Icons.error_outline_rounded,
                                        size: 14,
                                        color: col,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          '${friendlyTarget(target)}: ${friendlyStatus(st)}'
                                          '${httpCode != null ? ' ($httpCode)' : ''}'
                                          '${st.toUpperCase() != 'SENT' && err.isNotEmpty ? ' • $err' : ''}',
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (canRetry) ...[
                                        const SizedBox(width: 8),
                                        InkWell(
                                          onTap: isRetrying ? null : () => _retryDelivery(id),
                                          child: Text(
                                            isRetrying ? 'Retrying...' : 'Retry',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF059669),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      );
                    });
                  }(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reloadOrders({int? page}) async {
    final targetPage = page ?? _ordersPage;
    setState(() {
      _ordersLoading = true;
      _ordersPage = targetPage;
    });
    try {
      final res = await _api.getOrders(
        from: _fmtDate(_fromDate),
        to: _fmtDate(_toDate),
        channel: _ordersChannelFilter ?? _globalChannelFilter,
        orderStatus: _orderStatusFilter,
        paymentStatus: _paymentStatusFilter,
        deviceType: _deviceFilter,
        state: _stateFilter,
        pincode: _pincodeFilter,
        query: _ordersQuery,
        page: targetPage,
        size: _ordersPageSize,
      );
      if (!mounted) return;
      final items = (res['items'] is List)
          ? (res['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _orders = items;
        _ordersTotal = (res['total'] as num?)?.toInt() ?? items.length;
        _ordersLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _ordersLoading = false);
    }
  }

  Widget _buildOrdersTab(Color surface, Color border, Color textPrimary, Color textMuted) {
    final totalPages = (_ordersTotal / _ordersPageSize).ceil().clamp(1, 999999);
    final channelOptions = <String>{
      ..._channels.map((c) => c['channel']?.toString() ?? '').where((s) => s.isNotEmpty),
      'Meta Ads',
      'Google Ads',
      'Organic Search',
      'Direct',
      'WhatsApp',
      'Unattributed',
    }.toList()
      ..sort();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoBanner(
            Icons.shopping_bag_outlined,
            const Color(0xFF2563EB),
            'Every order along with where the customer came from (Meta Ads, Google Ads, Organic Search, Direct). Click any order row to inspect its full journey.',
            textPrimary,
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _ordersSearchCtrl,
                  onChanged: (v) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
                      _ordersQuery = v.trim();
                      _reloadOrders(page: 0);
                    });
                  },
                  onSubmitted: (v) {
                    _searchDebounce?.cancel();
                    _ordersQuery = v.trim();
                    _reloadOrders(page: 0);
                  },
                  decoration: InputDecoration(
                    hintText: 'Search order #, customer, campaign...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String?>(
                  initialValue: _ordersChannelFilter,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Channel',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('All Channels')),
                    ...channelOptions.map((ch) => DropdownMenuItem<String?>(value: ch, child: Text(ch))),
                  ],
                  onChanged: (v) {
                    setState(() => _ordersChannelFilter = v);
                    _reloadOrders(page: 0);
                  },
                ),
              ),
              Text(
                '$_ordersTotal order${_ordersTotal == 1 ? '' : 's'} • Click any order to inspect full source details',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_ordersLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_orders.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'No attributed orders found for the selected range & filters.',
                  style: GoogleFonts.plusJakartaSans(color: textMuted),
                ),
              ),
            )
          else
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final isDark = Theme.of(context).brightness == Brightness.dark;
                    final headerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
                    return SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: box.maxWidth),
                          child: DataTable(
                            showCheckboxColumn: false,
                            columnSpacing: 24,
                            horizontalMargin: 16,
                            headingRowHeight: 42,
                            dataRowMinHeight: 48,
                            dataRowMaxHeight: 54,
                            headingRowColor: WidgetStatePropertyAll(headerBg),
                            dividerThickness: 1,
                            headingTextStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: textMuted,
                            ),
                            dataTextStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textPrimary),
                            columns: const [
                              DataColumn(label: Text('Order #')),
                              DataColumn(label: Text('Customer')),
                              DataColumn(label: Text('Date')),
                              DataColumn(label: Text('Value'), numeric: true),
                              DataColumn(label: Text('Status')),
                              DataColumn(label: Text('Channel')),
                              DataColumn(label: Text('Campaign')),
                              DataColumn(label: Text('Journey')),
                              DataColumn(label: Text('Device')),
                              DataColumn(label: Text('')),
                            ],
                            rows: _orders.map((row) {
                              final orderId = row['orderId']?.toString() ?? '';
                              final orderNo = row['orderNumber']?.toString() ?? orderId;
                              final cust = row['customerName']?.toString() ?? 'Customer';
                              final placed = _fmtShortTimestamp(row['placedAt']?.toString());
                              final val = (row['orderValue'] as num?)?.toDouble() ?? 0.0;
                              final status = row['orderStatus']?.toString() ?? '';
                              final payStatus = row['paymentStatus']?.toString() ?? '';
                              final ch = row['channel']?.toString() ?? 'Unattributed';
                              final camp = row['utmCampaign']?.toString() ?? '';
                              final ft = row['firstTouchChannel']?.toString() ?? ch;
                              final lt = row['lastTouchChannel']?.toString() ?? ch;
                              final rawDev = (row['deviceType']?.toString() ?? '').trim();
                              final dev = (rawDev.isEmpty || rawDev.toLowerCase() == 'unknown')
                                  ? '—'
                                  : '${rawDev[0].toUpperCase()}${rawDev.substring(1)}';

                              final stUpper = status.toUpperCase();
                              final stColor = stUpper == 'DELIVERED'
                                  ? const Color(0xFF059669)
                                  : (stUpper == 'CANCELLED'
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFFD97706));

                              final chColor = ch == 'Direct'
                                  ? const Color(0xFF0284C7)
                                  : (ch.contains('Meta')
                                      ? const Color(0xFF7C3AED)
                                      : const Color(0xFF059669));

                              void openDrawer() {
                                if (orderId.isEmpty) return;
                                _openOrderAttributionDrawer(
                                  orderId: orderId,
                                  orderNumber: orderNo,
                                  surface: surface,
                                  border: border,
                                  textPrimary: textPrimary,
                                  textMuted: textMuted,
                                );
                              }

                              return DataRow(
                                onSelectChanged: orderId.isEmpty ? null : (_) => openDrawer(),
                                cells: [
                                  DataCell(Text(
                                    orderNo,
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF059669)),
                                  )),
                                  DataCell(Text(cust, style: const TextStyle(fontWeight: FontWeight.w600))),
                                  DataCell(Text(placed, style: TextStyle(color: textMuted, fontSize: 12))),
                                  DataCell(Text(
                                    '₹${val.toStringAsFixed(0)}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  )),
                                  DataCell(Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: stColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '$status${payStatus.isNotEmpty ? ' • $payStatus' : ''}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: stColor,
                                      ),
                                    ),
                                  )),
                                  DataCell(Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: chColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      ch,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: chColor,
                                      ),
                                    ),
                                  )),
                                  DataCell(Text(camp.isEmpty ? '—' : camp)),
                                  DataCell(Text(ft == lt ? ft : '$ft → $lt')),
                                  DataCell(Text(dev)),
                                  DataCell(
                                    TextButton(
                                      onPressed: orderId.isEmpty ? null : openDrawer,
                                      child: const Text('Details →'),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Page ${_ordersPage + 1} of $totalPages',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _ordersPage > 0 && !_ordersLoading
                    ? () => _reloadOrders(page: _ordersPage - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: const Text('Prev'),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: (_ordersPage + 1) < totalPages && !_ordersLoading
                    ? () => _reloadOrders(page: _ordersPage + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtShortTimestamp(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final local = dt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openOrderAttributionDrawer({
    required String orderId,
    required String orderNumber,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
  }) async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close attribution drawer',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) {
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: surface,
            child: Container(
              width: 560,
              height: double.infinity,
              decoration: BoxDecoration(
                color: surface,
                border: Border(left: BorderSide(color: border)),
              ),
              child: FutureBuilder<Map<String, dynamic>>(
                future: _api.getOrderAttributionRaw(orderId),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Order #$orderNumber',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text('Failed to load attribution: ${snap.error}',
                              style: const TextStyle(color: Color(0xFFDC2626))),
                        ],
                      ),
                    );
                  }
                  final data = snap.data ?? const <String, dynamic>{};
                  final ft = data['firstTouch'] is Map
                      ? Map<String, dynamic>.from(data['firstTouch'] as Map)
                      : const <String, dynamic>{};
                  final lt = data['lastTouch'] is Map
                      ? Map<String, dynamic>.from(data['lastTouch'] as Map)
                      : const <String, dynamic>{};
                  final orderValue = (data['orderValue'] as num?)?.toDouble();

                  Widget kvRow(String label, dynamic val) {
                    final s = val == null ? '' : val.toString().trim();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 150,
                            child: Text(
                              label,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: textMuted,
                              ),
                            ),
                          ),
                          Expanded(
                            child: SelectableText(
                              s.isEmpty ? '—' : s,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  Widget section(String title, List<Widget> children) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...children,
                        ],
                      ),
                    );
                  }

                  String pickClickId(String key) {
                    final l = lt[key]?.toString().trim() ?? '';
                    if (l.isNotEmpty) return l;
                    return ft[key]?.toString().trim() ?? '';
                  }

                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: border))),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Order #$orderNumber • Marketing Source',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Channel: ${data['channel'] ?? 'Unattributed'} • Days to convert: ${data['daysToConvert'] ?? 0}',
                                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              section('1. Order & Payment Summary', [
                                kvRow('Order Number', data['orderNumber'] ?? orderNumber),
                                kvRow('Customer', data['customerName']),
                                kvRow('Order Value', orderValue != null ? '₹${orderValue.toStringAsFixed(2)}' : null),
                                kvRow('Order Status', data['orderStatus']),
                                kvRow('Payment Status', data['paymentStatus']),
                                kvRow('Returning Customer', data['isReturningCustomer'] == true ? 'Yes' : 'No'),
                              ]),
                              section('2. First-Touch Attribution (90d)', [
                                kvRow('Channel', ft['channel']),
                                kvRow('utm_source', ft['utmSource']),
                                kvRow('utm_medium', ft['utmMedium']),
                                kvRow('utm_campaign', ft['utmCampaign']),
                                kvRow('utm_content', ft['utmContent']),
                                kvRow('utm_term', ft['utmTerm']),
                                kvRow('utm_id', ft['utmId']),
                              ]),
                              section('3. Last-Touch Attribution (30d)', [
                                kvRow('Channel', lt['channel']),
                                kvRow('utm_source', lt['utmSource']),
                                kvRow('utm_medium', lt['utmMedium']),
                                kvRow('utm_campaign', lt['utmCampaign']),
                                kvRow('utm_content', lt['utmContent']),
                                kvRow('utm_term', lt['utmTerm']),
                                kvRow('utm_id', lt['utmId']),
                              ]),
                              section('4. Advertising Click IDs', [
                                kvRow('fbclid', pickClickId('fbclid')),
                                kvRow('gclid', pickClickId('gclid')),
                                kvRow('gbraid', pickClickId('gbraid')),
                                kvRow('wbraid', pickClickId('wbraid')),
                                kvRow('srsltid', pickClickId('srsltid')),
                                kvRow('msclkid', pickClickId('msclkid')),
                                kvRow('fbp', pickClickId('fbp')),
                                kvRow('fbc', pickClickId('fbc')),
                                kvRow('gaClientId', pickClickId('gaClientId')),
                              ]),
                              section('5. Landing Page & Referrer', [
                                kvRow('First Landing Page', ft['landingPageUrl']),
                                kvRow('First Referrer', ft['referrerUrl']),
                                kvRow('Last Landing Page', lt['landingPageUrl']),
                                kvRow('Last Referrer', lt['referrerUrl']),
                              ]),
                              section('6. Device, Browser & Location', [
                                kvRow('Device Type', (data['deviceType']?.toString().toLowerCase() == 'unknown') ? null : data['deviceType']),
                                kvRow('Browser', (data['browser']?.toString().toLowerCase() == 'unknown') ? null : data['browser']),
                                kvRow('In-App Browser', data['inAppBrowser']),
                                kvRow('State', data['state']),
                                kvRow('Pincode', data['pincode']),
                                if (data.containsKey('ipAddress')) kvRow('IP Address (Admin)', data['ipAddress']),
                              ]),
                              section('7. Conversion Timeline', [
                                kvRow('First Visit', _fmtShortTimestamp(data['firstVisitAt']?.toString())),
                                kvRow('Last Visit', _fmtShortTimestamp(data['lastVisitAt']?.toString())),
                                kvRow('Order Placed', _fmtShortTimestamp((data['orderAt'] ?? data['placedAt'])?.toString())),
                                kvRow('Days to Convert', data['daysToConvert']),
                              ]),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        return SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          ),
          child: child,
        );
      },
    );
  }

  Widget _buildGranularFiltersBar(Color surface, Color border, Color textMuted) {
    final channels = <String>{
      ..._channels.map((c) => c['channel']?.toString() ?? '').where((s) => s.isNotEmpty),
      'Meta Ads',
      'Google Ads',
      'Organic Search',
      'Direct',
      'WhatsApp',
      'Unattributed',
    }.toList()
      ..sort();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<String?>(
              initialValue: _globalChannelFilter,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Channel',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('All Channels')),
                ...channels.map((c) => DropdownMenuItem<String?>(value: c, child: Text(c))),
              ],
              onChanged: (v) {
                setState(() => _globalChannelFilter = v);
                _loadAll();
              },
            ),
          ),
          SizedBox(
            width: 160,
            child: DropdownButtonFormField<String?>(
              initialValue: _orderStatusFilter,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Order Status',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('All Statuses')),
                DropdownMenuItem<String?>(value: 'DELIVERED', child: Text('Delivered')),
                DropdownMenuItem<String?>(value: 'CONFIRMED', child: Text('Confirmed')),
                DropdownMenuItem<String?>(value: 'SHIPPED', child: Text('Shipped')),
                DropdownMenuItem<String?>(value: 'CANCELLED', child: Text('Cancelled')),
                DropdownMenuItem<String?>(value: 'RTO', child: Text('RTO')),
              ],
              onChanged: (v) {
                setState(() => _orderStatusFilter = v);
                _loadAll();
              },
            ),
          ),
          SizedBox(
            width: 155,
            child: DropdownButtonFormField<String?>(
              initialValue: _paymentStatusFilter,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Payment',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('All Payments')),
                DropdownMenuItem<String?>(value: 'PAID', child: Text('Paid')),
                DropdownMenuItem<String?>(value: 'PENDING', child: Text('Pending')),
                DropdownMenuItem<String?>(value: 'FAILED', child: Text('Failed')),
                DropdownMenuItem<String?>(value: 'REFUNDED', child: Text('Refunded')),
              ],
              onChanged: (v) {
                setState(() => _paymentStatusFilter = v);
                _loadAll();
              },
            ),
          ),
          SizedBox(
            width: 135,
            child: DropdownButtonFormField<String?>(
              initialValue: _deviceFilter,
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Device',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('All Devices')),
                DropdownMenuItem<String?>(value: 'desktop', child: Text('Desktop')),
                DropdownMenuItem<String?>(value: 'mobile', child: Text('Mobile')),
                DropdownMenuItem<String?>(value: 'tablet', child: Text('Tablet')),
              ],
              onChanged: (v) {
                setState(() => _deviceFilter = v);
                _loadAll();
              },
            ),
          ),
          SizedBox(
            width: 130,
            child: TextField(
              controller: _stateCtrl,
              onSubmitted: (v) {
                _stateFilter = v.trim();
                _loadAll();
              },
              decoration: InputDecoration(
                labelText: 'State',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          SizedBox(
            width: 115,
            child: TextField(
              controller: _pincodeCtrl,
              onSubmitted: (v) {
                _pincodeFilter = v.trim();
                _loadAll();
              },
              decoration: InputDecoration(
                labelText: 'Pincode',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              _stateFilter = _stateCtrl.text.trim();
              _pincodeFilter = _pincodeCtrl.text.trim();
              _ordersPage = 0;
              _loadAll();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            child: const Text('Filter'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _globalChannelFilter = null;
                _orderStatusFilter = null;
                _paymentStatusFilter = null;
                _deviceFilter = null;
                _stateFilter = '';
                _pincodeFilter = '';
                _stateCtrl.clear();
                _pincodeCtrl.clear();
                _ordersPage = 0;
              });
              _loadAll();
            },
            child: Text('Clear', style: TextStyle(color: textMuted)),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewChartsSection(Color surface, Color border, Color textPrimary, Color textMuted) {
    final daily = (_trends['daily'] is List)
        ? (_trends['daily'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final touchList = (_trends['firstVsLastTouch'] is List)
        ? (_trends['firstVsLastTouch'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final funnel = (_trends['funnel'] is Map)
        ? Map<String, dynamic>.from(_trends['funnel'] as Map)
        : <String, dynamic>{};

    final fVisitors = (funnel['visitors'] as num?)?.toInt() ?? 0;
    final fOrders = (funnel['orders'] as num?)?.toInt() ?? 0;
    final fPaid = (funnel['paidOrders'] as num?)?.toInt() ?? 0;
    final fDelivered = (funnel['deliveredOrders'] as num?)?.toInt() ?? 0;
    final maxFunnel = [fVisitors, fOrders, fPaid, fDelivered, 1].reduce((a, b) => a > b ? a : b);

    double maxDailyRev = 1;
    int maxDailyOrd = 1;
    for (final d in daily) {
      final r = (d['paidValue'] as num?)?.toDouble() ?? (d['revenue'] as num?)?.toDouble() ?? 0.0;
      final o = (d['orders'] as num?)?.toInt() ?? 0;
      if (r > maxDailyRev) maxDailyRev = r;
      if (o > maxDailyOrd) maxDailyOrd = o;
    }

    final cancelChannels = _channels
        .where((c) => ((c['cancelledOrders'] as num?)?.toInt() ?? 0) > 0 || ((c['rtoOrders'] as num?)?.toInt() ?? 0) > 0)
        .toList();

    Widget funnelBar(String label, int val, Color color) {
      final pct = maxFunnel > 0 ? (val / maxFunnel).clamp(0.0, 1.0) : 0.0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 110,
              child: Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 16,
                  backgroundColor: border.withValues(alpha: 0.35),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 60,
              child: Text('$val', textAlign: TextAlign.right, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w800, color: textPrimary)),
            ),
          ],
        ),
      );
    }

    final funnelCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Customer Journey Funnel', style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary)),
          const SizedBox(height: 2),
          Text('How visitors turn into paid & delivered orders', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
          const SizedBox(height: 10),
          funnelBar('Visitors', fVisitors, const Color(0xFF0284C7)),
          funnelBar('Orders Placed', fOrders, const Color(0xFF7C3AED)),
          funnelBar('Paid Orders', fPaid, const Color(0xFF059669)),
          funnelBar('Delivered', fDelivered, const Color(0xFF16A34A)),
        ],
      ),
    );

    final topChannelsCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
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
                  Text('Where Traffic & Orders Come From', style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary)),
                  const SizedBox(height: 2),
                  Text('Top 5 channels by performance', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
                ],
              ),
              TextButton(
                onPressed: () => _tabController.animateTo(2),
                child: const Text('View All →'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_channels.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('No channel traffic recorded in this period yet.', style: TextStyle(fontSize: 12, color: textMuted)),
            )
          else
            ..._channels.take(5).map((c) {
              final ch = c['channel']?.toString() ?? 'Direct';
              final vis = _int(c['visitors']);
              final ord = _int(c['orders']);
              final rev = _fmtCurrency(c['paidOrderValue'] ?? c['deliveredRevenue'] ?? c['createdOrderValue']);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(ch, style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700, color: textPrimary)),
                    ),
                    Text('$vis visits • $ord orders', style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted)),
                    const SizedBox(width: 12),
                    Text(rev, style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w800, color: const Color(0xFF059669))),
                  ],
                ),
              );
            }),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 860) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: funnelCard),
                  const SizedBox(width: 14),
                  Expanded(child: topChannelsCard),
                ],
              );
            }
            return Column(
              children: [
                funnelCard,
                const SizedBox(height: 14),
                topChannelsCard,
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        _buildDailyTrendCard(daily, maxDailyRev, maxDailyOrd.toDouble(), surface, border, textPrimary, textMuted),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(
              'Detailed Attribution & Cancellations / RTO Breakdown',
              style: GoogleFonts.plusJakartaSans(fontSize: 13.5, fontWeight: FontWeight.w800, color: textPrimary),
            ),
            subtitle: Text(
              'First-Touch vs Last-Touch comparison and cancelled/RTO value by channel',
              style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text('First-Touch vs Last-Touch Attribution', style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800, color: textPrimary)),
              ),
              const SizedBox(height: 6),
              if (touchList.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('No attributed orders in this period yet.', style: TextStyle(fontSize: 12, color: textMuted)),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Channel')),
                      DataColumn(label: Text('First-Touch Orders'), numeric: true),
                      DataColumn(label: Text('First-Touch Rev'), numeric: true),
                      DataColumn(label: Text('Last-Touch Orders'), numeric: true),
                      DataColumn(label: Text('Last-Touch Rev'), numeric: true),
                    ],
                    rows: touchList.map((r) {
                      return DataRow(cells: [
                        DataCell(Text(r['channel']?.toString() ?? 'Direct', style: const TextStyle(fontWeight: FontWeight.w700))),
                        DataCell(Text('${_int(r['firstTouchOrders'])}')),
                        DataCell(Text(_fmtCurrency(r['firstTouchRevenue']))),
                        DataCell(Text('${_int(r['lastTouchOrders'])}')),
                        DataCell(Text(_fmtCurrency(r['lastTouchRevenue']), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF059669)))),
                      ]);
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Cancelled & RTO Order Analysis by Channel', style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w800, color: textPrimary)),
              ),
              const SizedBox(height: 6),
              if (cancelChannels.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Zero cancelled or RTO orders in this period.', style: TextStyle(fontSize: 12, color: textMuted)),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Channel')),
                      DataColumn(label: Text('Cancelled'), numeric: true),
                      DataColumn(label: Text('Cancelled Value'), numeric: true),
                      DataColumn(label: Text('RTO'), numeric: true),
                      DataColumn(label: Text('RTO Value'), numeric: true),
                    ],
                    rows: cancelChannels.map((c) {
                      return DataRow(cells: [
                        DataCell(Text(c['channel']?.toString() ?? 'Direct', style: const TextStyle(fontWeight: FontWeight.w700))),
                        DataCell(Text('${_int(c['cancelledOrders'])}', style: const TextStyle(color: Color(0xFFDC2626)))),
                        DataCell(Text(_fmtCurrency(c['cancelledValue']))),
                        DataCell(Text('${_int(c['rtoOrders'])}', style: const TextStyle(color: Color(0xFFD97706)))),
                        DataCell(Text(_fmtCurrency(c['rtoValue']))),
                      ]);
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDailyTrendCard(
    List<Map<String, dynamic>> daily,
    double maxDailyRev,
    double maxDailyOrd,
    Color surface,
    Color border,
    Color textPrimary,
    Color textMuted,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    double totalRev = 0;
    int totalOrd = 0;
    String peakDate = '-';
    double peakRev = -1;
    int peakOrd = -1;

    for (final d in daily) {
      final ord = (d['orders'] as num?)?.toInt() ?? 0;
      final rev = (d['paidValue'] as num?)?.toDouble() ??
          (d['revenue'] as num?)?.toDouble() ??
          0.0;
      totalRev += rev;
      totalOrd += ord;
      if (rev > peakRev || (rev == peakRev && ord > peakOrd)) {
        peakRev = rev;
        peakOrd = ord;
        final ds = d['date']?.toString() ?? '';
        peakDate = ds.length >= 10 ? ds.substring(5) : ds;
      }
    }

    Widget modeChip(String key, String label, IconData icon) {
      final selected = _trendMode == key;
      return InkWell(
        onTap: () => setState(() => _trendMode = key),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF059669)
                : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? const Color(0xFF059669) : border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13.5, color: selected ? Colors.white : textMuted),
              const SizedBox(width: 5),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : textPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget metricPill(String label, String value, Color accent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$label: ',
              style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted),
            ),
            Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ],
        ),
      );
    }

    final hovered = (_hoveredTrendIndex != null &&
            _hoveredTrendIndex! >= 0 &&
            _hoveredTrendIndex! < daily.length)
        ? daily[_hoveredTrendIndex!]
        : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daily Order & Paid Revenue Trend',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Interactive timeline • Hover anywhere to inspect daily revenue, orders & AOV',
                    style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textMuted),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  metricPill('Total Paid', _fmtCurrency(totalRev), const Color(0xFF10B981)),
                  metricPill('Orders', '$totalOrd', const Color(0xFF6366F1)),
                  if (peakRev > 0)
                    metricPill('Peak ($peakDate)', _fmtCurrency(peakRev), const Color(0xFF0284C7)),
                  const SizedBox(width: 4),
                  modeChip('combined', 'Combined', Icons.stacked_line_chart_rounded),
                  modeChip('revenue', 'Revenue ₹', Icons.show_chart_rounded),
                  modeChip('orders', 'Orders', Icons.bar_chart_rounded),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (daily.isEmpty)
            Container(
              height: 180,
              alignment: Alignment.center,
              child: Text('No daily trend data for this range.', style: TextStyle(fontSize: 12, color: textMuted)),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                const double leftAxisW = 54;
                const double rightPad = 14;
                const double chartH = 210;
                final plotW = (constraints.maxWidth - leftAxisW - rightPad).clamp(120.0, 4000.0);

                void updateHover(Offset localPos) {
                  final dx = localPos.dx - leftAxisW;
                  if (dx < 0 || dx > plotW) {
                    if (_hoveredTrendIndex != null) {
                      setState(() => _hoveredTrendIndex = null);
                    }
                    return;
                  }
                  final idx = daily.length == 1
                      ? 0
                      : ((dx / plotW) * (daily.length - 1)).round().clamp(0, daily.length - 1);
                  if (_hoveredTrendIndex != idx) {
                    setState(() => _hoveredTrendIndex = idx);
                  }
                }

                double? tooltipLeft;
                if (_hoveredTrendIndex != null && daily.isNotEmpty) {
                  final ratio = daily.length == 1 ? 0.5 : _hoveredTrendIndex! / (daily.length - 1);
                  final px = leftAxisW + ratio * plotW;
                  tooltipLeft = (px - 88).clamp(leftAxisW, constraints.maxWidth - 185);
                }

                return MouseRegion(
                  onHover: (ev) => updateHover(ev.localPosition),
                  onExit: (_) {
                    if (_hoveredTrendIndex != null) {
                      setState(() => _hoveredTrendIndex = null);
                    }
                  },
                  child: GestureDetector(
                    onTapDown: (d) => updateHover(d.localPosition),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      height: chartH,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CustomPaint(
                            size: Size(constraints.maxWidth, chartH),
                            painter: _RevenueTrendPainter(
                              daily: daily,
                              maxRev: maxDailyRev,
                              maxOrd: maxDailyOrd,
                              mode: _trendMode,
                              hoveredIndex: _hoveredTrendIndex,
                              isDark: isDark,
                              borderColor: border,
                              textMuted: textMuted,
                              leftAxisWidth: leftAxisW,
                              rightPadding: rightPad,
                            ),
                          ),
                          if (hovered != null && tooltipLeft != null)
                            Positioned(
                              left: tooltipLeft,
                              top: 6,
                              child: IgnorePointer(
                                child: Container(
                                  width: 176,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF0B1220).withValues(alpha: 0.96)
                                        : const Color(0xFF0F172A).withValues(alpha: 0.95),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.28),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Builder(
                                    builder: (_) {
                                      final ds = hovered['date']?.toString() ?? '';
                                      final ord = (hovered['orders'] as num?)?.toInt() ?? 0;
                                      final rev = (hovered['paidValue'] as num?)?.toDouble() ??
                                          (hovered['revenue'] as num?)?.toDouble() ??
                                          0.0;
                                      final aov = ord > 0 ? rev / ord : 0.0;
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            ds,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text('Paid Revenue', style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
                                              Text(
                                                _fmtCurrency(rev),
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF34D399)),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text('Orders', style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
                                              Text(
                                                '$ord',
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFA5B4FC)),
                                              ),
                                            ],
                                          ),
                                          if (ord > 0) ...[
                                            const SizedBox(height: 2),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                const Text('Avg Order', style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8))),
                                                Text(
                                                  _fmtCurrency(aov),
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_trendMode != 'orders') ...[
                Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('Paid Revenue (₹)', style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted)),
                const SizedBox(width: 16),
              ],
              if (_trendMode != 'revenue') ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Text('Orders Count', style: GoogleFonts.plusJakartaSans(fontSize: 11, color: textMuted)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RevenueTrendPainter extends CustomPainter {
  final List<Map<String, dynamic>> daily;
  final double maxRev;
  final double maxOrd;
  final String mode;
  final int? hoveredIndex;
  final bool isDark;
  final Color borderColor;
  final Color textMuted;
  final double leftAxisWidth;
  final double rightPadding;

  _RevenueTrendPainter({
    required this.daily,
    required this.maxRev,
    required this.maxOrd,
    required this.mode,
    required this.hoveredIndex,
    required this.isDark,
    required this.borderColor,
    required this.textMuted,
    required this.leftAxisWidth,
    required this.rightPadding,
  });

  String _compactAxisLabel(double val, bool isOrdersOnly) {
    if (isOrdersOnly) return val.round().toString();
    if (val >= 100000) return '₹${(val / 100000).toStringAsFixed(1)}L';
    if (val >= 1000) return '₹${(val / 1000).toStringAsFixed(1)}k';
    return '₹${val.round()}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (daily.isEmpty) return;

    const double topPad = 14;
    const double bottomPad = 26;
    final double plotW = (size.width - leftAxisWidth - rightPadding).clamp(10.0, size.width);
    final double plotH = (size.height - topPad - bottomPad).clamp(20.0, size.height);
    final double baselineY = topPad + plotH;

    final bool ordersOnly = mode == 'orders';
    final double safeMaxRev = maxRev > 0 ? maxRev : 100.0;
    final double safeMaxOrd = maxOrd > 0 ? maxOrd : 1.0;

    // 1. Horizontal dashed gridlines & Y-axis labels
    final gridPaint = Paint()
      ..color = borderColor.withValues(alpha: isDark ? 0.55 : 0.75)
      ..strokeWidth = 1;

    const int steps = 4;
    for (int i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = baselineY - frac * plotH;

      // Dashed line
      const dashW = 4.0;
      const gapW = 4.0;
      double x = leftAxisWidth;
      while (x < leftAxisWidth + plotW) {
        final nextX = (x + dashW).clamp(leftAxisWidth, leftAxisWidth + plotW);
        canvas.drawLine(Offset(x, y), Offset(nextX, y), gridPaint);
        x += dashW + gapW;
      }

      final axisVal = ordersOnly ? (safeMaxOrd * frac) : (safeMaxRev * frac);
      final tp = TextPainter(
        text: TextSpan(
          text: _compactAxisLabel(axisVal, ordersOnly),
          style: TextStyle(fontSize: 10, color: textMuted, fontWeight: FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftAxisWidth - tp.width - 8, y - tp.height / 2));
    }

    double xFor(int idx) {
      if (daily.length == 1) return leftAxisWidth + plotW / 2;
      return leftAxisWidth + (idx / (daily.length - 1)) * plotW;
    }

    // 2. Order bars (in 'combined' or 'orders' mode)
    if (mode != 'revenue') {
      final barSlot = daily.length == 1 ? 26.0 : (plotW / daily.length);
      final barW = (barSlot * 0.52).clamp(4.0, 22.0);

      for (int i = 0; i < daily.length; i++) {
        final ord = (daily[i]['orders'] as num?)?.toInt() ?? 0;
        if (ord <= 0) continue;
        final cx = xFor(i);
        final frac = (ord / safeMaxOrd).clamp(0.0, 1.0);
        final bh = (frac * plotH * (mode == 'combined' ? 0.72 : 0.92)).clamp(4.0, plotH);
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, baselineY - bh, barW, bh),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        final isHov = hoveredIndex == i;
        final barPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF6366F1).withValues(alpha: isHov ? 0.95 : (mode == 'orders' ? 0.85 : 0.45)),
              const Color(0xFF6366F1).withValues(alpha: mode == 'orders' ? 0.35 : 0.14),
            ],
          ).createShader(rect.outerRect);
        canvas.drawRRect(rect, barPaint);
      }
    }

    // 3. Smooth revenue area curve (in 'combined' or 'revenue' mode)
    if (mode != 'orders') {
      final pts = <Offset>[];
      for (int i = 0; i < daily.length; i++) {
        final rev = (daily[i]['paidValue'] as num?)?.toDouble() ??
            (daily[i]['revenue'] as num?)?.toDouble() ??
            0.0;
        final frac = (rev / safeMaxRev).clamp(0.0, 1.0);
        pts.add(Offset(xFor(i), baselineY - frac * plotH * 0.92));
      }

      if (pts.length >= 2) {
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

        final areaPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF10B981).withValues(alpha: 0.32),
              const Color(0xFF10B981).withValues(alpha: 0.02),
            ],
          ).createShader(Rect.fromLTWH(leftAxisWidth, topPad, plotW, plotH));
        canvas.drawPath(areaPath, areaPaint);

        final strokePaint = Paint()
          ..color = const Color(0xFF10B981)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(linePath, strokePaint);
      }

      // Data dots on active revenue days or hovered point
      for (int i = 0; i < pts.length; i++) {
        final rev = (daily[i]['paidValue'] as num?)?.toDouble() ??
            (daily[i]['revenue'] as num?)?.toDouble() ??
            0.0;
        final isHov = hoveredIndex == i;
        if (rev > 0 || isHov) {
          if (isHov) {
            canvas.drawCircle(
              pts[i],
              8,
              Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.22),
            );
          }
          canvas.drawCircle(
            pts[i],
            isHov ? 4.5 : 3.5,
            Paint()..color = const Color(0xFF10B981),
          );
          canvas.drawCircle(
            pts[i],
            isHov ? 2.0 : 1.5,
            Paint()..color = Colors.white,
          );
        }
      }
    }

    // 4. Vertical hover crosshair
    if (hoveredIndex != null && hoveredIndex! >= 0 && hoveredIndex! < daily.length) {
      final hx = xFor(hoveredIndex!);
      final crossPaint = Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      double y = topPad;
      while (y < baselineY) {
        final nextY = (y + 4).clamp(topPad, baselineY);
        canvas.drawLine(Offset(hx, y), Offset(hx, nextY), crossPaint);
        y += 8;
      }
    }

    // 5. Smart X-axis date labels (prevent overlap)
    final maxLabels = (plotW / 56).floor().clamp(2, 10);
    final step = (daily.length / maxLabels).ceil().clamp(1, daily.length);
    for (int i = 0; i < daily.length; i++) {
      final isEdge = i == 0 || i == daily.length - 1;
      final isTick = i % step == 0;
      if (!isEdge && !isTick) continue;
      if (isTick && i != daily.length - 1 && (daily.length - 1 - i) < (step * 0.5)) continue;

      final ds = daily[i]['date']?.toString() ?? '';
      final shortDate = ds.length >= 10 ? ds.substring(5) : ds;
      final tp = TextPainter(
        text: TextSpan(
          text: shortDate,
          style: TextStyle(
            fontSize: 10,
            fontWeight: hoveredIndex == i ? FontWeight.w700 : FontWeight.w500,
            color: hoveredIndex == i ? const Color(0xFF10B981) : textMuted,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (xFor(i) - tp.width / 2).clamp(leftAxisWidth, leftAxisWidth + plotW - tp.width);
      tp.paint(canvas, Offset(x, baselineY + 7));
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueTrendPainter oldDelegate) {
    return oldDelegate.daily != daily ||
        oldDelegate.mode != mode ||
        oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.isDark != isDark ||
        oldDelegate.maxRev != maxRev ||
        oldDelegate.maxOrd != maxOrd;
  }
}
