import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/models/attribution.dart';
import '../../../core/models/partner_lead.dart';
import '../../../data/services/marketing_api_service.dart';
import '../../../data/services/partner_lead_api_service.dart';
import '../../../logic/auth/auth_bloc.dart';
import '../widgets/marketing_source_card.dart';

class PartnerLeadsView extends StatefulWidget {
  const PartnerLeadsView({super.key});

  @override
  State<PartnerLeadsView> createState() => _PartnerLeadsViewState();
}

class _PartnerLeadsViewState extends State<PartnerLeadsView> {
  final _api = PartnerLeadApiService.instance;
  final _searchCtrl = TextEditingController();

  List<PartnerLead> _leads = [];
  bool _loading = true;
  String? _error;
  String _statusFilter = 'ALL';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() => _query = _searchCtrl.text.trim().toLowerCase());
    });
    _loadLeads();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLeads() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.listLeads();
      if (!mounted) return;
      setState(() {
        _leads = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _updateStatus(PartnerLead lead, String nextStatus) async {
    try {
      final updated = await _api.updateLead(lead.id, status: nextStatus);
      if (!mounted) return;
      setState(() {
        final idx = _leads.indexWhere((e) => e.id == lead.id);
        if (idx >= 0) _leads[idx] = updated;
      });
      _showToast('Marked ${lead.companyName} as $nextStatus');
    } catch (e) {
      _showToast('Failed to update status: $e', isError: true);
    }
  }

  Future<void> _editNotes(PartnerLead lead) async {
    final ctrl = TextEditingController(text: lead.notes);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Notes for ${lead.companyName}', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: ctrl,
            maxLines: 4,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Add follow-up remarks, call outcome, etc.',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Save Notes'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null) return;
    try {
      final updated = await _api.updateLead(lead.id, notes: saved);
      if (!mounted) return;
      setState(() {
        final idx = _leads.indexWhere((e) => e.id == lead.id);
        if (idx >= 0) _leads[idx] = updated;
      });
      _showToast('Notes saved');
    } catch (e) {
      _showToast('Failed to save notes: $e', isError: true);
    }
  }

  Future<void> _deleteLead(PartnerLead lead) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Partner Lead?'),
        content: Text('Remove inquiry from ${lead.name} (${lead.companyName})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.deleteLead(lead.id);
      if (!mounted) return;
      setState(() => _leads.removeWhere((e) => e.id == lead.id));
      _showToast('Partner lead deleted');
    } catch (e) {
      _showToast('Delete failed: $e', isError: true);
    }
  }

  void _showToast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF059669),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hh = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final mm = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} • $hh:$mm $ampm';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'NEW':
        return const Color(0xFF2563EB);
      case 'CONTACTED':
        return const Color(0xFFD97706);
      case 'APPROVED':
        return const Color(0xFF059669);
      case 'REJECTED':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF161E2E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final filtered = _leads.where((l) {
      if (_statusFilter != 'ALL' && l.status != _statusFilter) return false;
      if (_query.isEmpty) return true;
      final hay = '${l.name} ${l.companyName} ${l.phone} ${l.email} ${l.city} ${l.state} ${l.pincode} ${l.productCategories} ${l.gstNumber} ${l.companyActivities}'.toLowerCase();
      return hay.contains(_query);
    }).toList();

    final newCount = _leads.where((l) => l.status == 'NEW').length;
    final contactedCount = _leads.where((l) => l.status == 'CONTACTED').length;
    final approvedCount = _leads.where((l) => l.status == 'APPROVED').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Partner Leads',
                    style: GoogleFonts.plusJakartaSans(fontSize: 22, fontWeight: FontWeight.w800, color: textPrimary),
                  ),
                  Text(
                    'Inquiries submitted via the "Be a Partner" form on the customer website',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, color: textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: _loadLeads,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: textPrimary,
                backgroundColor: surfaceColor,
                side: BorderSide(color: borderColor),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // KPI Summary Chips
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildStatCard('Total Leads', _leads.length, textPrimary, surfaceColor, borderColor, textSecondary),
            _buildStatCard('New', newCount, const Color(0xFF2563EB), surfaceColor, borderColor, textSecondary),
            _buildStatCard('Contacted', contactedCount, const Color(0xFFD97706), surfaceColor, borderColor, textSecondary),
            _buildStatCard('Approved', approvedCount, const Color(0xFF059669), surfaceColor, borderColor, textSecondary),
          ],
        ),
        const SizedBox(height: 18),

        // Search & Filter Bar
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                height: 38,
                child: TextField(
                  controller: _searchCtrl,
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search name, company, phone, city...',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                    prefixIcon: Icon(Icons.search_rounded, size: 17, color: textSecondary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              for (final st in ['ALL', 'NEW', 'CONTACTED', 'APPROVED', 'REJECTED'])
                ChoiceChip(
                  label: Text(st == 'ALL' ? 'All (${_leads.length})' : st),
                  selected: _statusFilter == st,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _statusFilter = st),
                  selectedColor: const Color(0xFF059669),
                  labelStyle: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _statusFilter == st ? Colors.white : textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Body
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator(color: Color(0xFF059669))),
          )
        else if (_error != null)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                Text('Failed to load partner leads: $_error', style: TextStyle(color: textPrimary)),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: _loadLeads, child: const Text('Retry')),
              ],
            ),
          )
        else if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                Icon(Icons.handshake_outlined, size: 42, color: textSecondary),
                const SizedBox(height: 10),
                Text(
                  'No partner leads found.',
                  style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700, color: textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Submissions from the Be a Partner page will appear here immediately.',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textSecondary),
                ),
              ],
            ),
          )
        else
          Column(
            children: filtered.map((lead) {
              final stColor = _statusColor(lead.status);
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: stColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.business_rounded, color: stColor, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    lead.companyName,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: stColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      lead.status,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: stColor,
                                      ),
                                    ),
                                  ),
                                  if (lead.attributionSummary != null)
                                    InkWell(
                                      onTap: () => _showAttributionDialog(lead),
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
                                          ),
                                        ),
                                        child: Text(
                                          lead.attributionSummary!.utmCampaign?.isNotEmpty == true
                                              ? '${lead.attributionSummary!.channel} • ${lead.attributionSummary!.utmCampaign}'
                                              : lead.attributionSummary!.channel,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF7C3AED),
                                          ),
                                        ),
                                      ),
                                    )
                                  else
                                    TextButton.icon(
                                      onPressed: () => _showAttributionDialog(lead),
                                      icon: const Icon(Icons.campaign_rounded, size: 14),
                                      label: const Text('Source', style: TextStyle(fontSize: 11)),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                                        minimumSize: const Size(0, 24),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [lead.name, lead.phone, lead.email]
                                    .where((s) => s.trim().isNotEmpty)
                                    .join(' • '),
                                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: textPrimary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${lead.city}${lead.state.isNotEmpty ? ', ${lead.state}' : ''}${lead.pincode.isNotEmpty ? ' - ${lead.pincode}' : ''}${lead.webAddress.isNotEmpty ? ' • ${lead.webAddress}' : ''} • ${_formatDate(lead.createdAt)}',
                                style: GoogleFonts.plusJakartaSans(fontSize: 11.5, color: textSecondary),
                              ),
                            ],
                          ),
                        ),
                        if ((context.read<AuthBloc>().state.session?.isAdmin ?? false) ||
                            (context.read<AuthBloc>().state.session?.hasPermission('LEADS_MANAGE') ?? false))
                          Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            PopupMenuButton<String>(
                              tooltip: 'Change Status',
                              onSelected: (v) => _updateStatus(lead, v),
                              itemBuilder: (_) => [
                                for (final opt in const [
                                  ('NEW', 'New', Color(0xFF2563EB)),
                                  ('CONTACTED', 'Contacted', Color(0xFFD97706)),
                                  ('APPROVED', 'Approved', Color(0xFF059669)),
                                  ('REJECTED', 'Rejected', Color(0xFFDC2626)),
                                ])
                                  PopupMenuItem<String>(
                                    value: opt.$1,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: opt.$3,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            opt.$2,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 12.5,
                                              fontWeight: lead.status == opt.$1
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (lead.status == opt.$1)
                                          Icon(Icons.check_rounded, size: 16, color: opt.$3),
                                      ],
                                    ),
                                  ),
                              ],
                              child: Container(
                                height: 34,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: stColor.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: stColor.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: stColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      lead.status.isEmpty ? 'NEW' : lead.status,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: stColor,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: stColor),
                                  ],
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => _editNotes(lead),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                height: 34,
                                padding: const EdgeInsets.symmetric(horizontal: 11),
                                decoration: BoxDecoration(
                                  color: lead.notes.trim().isNotEmpty
                                      ? const Color(0xFFD97706).withValues(alpha: 0.09)
                                      : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: lead.notes.trim().isNotEmpty
                                        ? const Color(0xFFD97706).withValues(alpha: 0.35)
                                        : borderColor,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      lead.notes.trim().isNotEmpty
                                          ? Icons.edit_note_rounded
                                          : Icons.note_add_outlined,
                                      size: 16,
                                      color: lead.notes.trim().isNotEmpty
                                          ? const Color(0xFFD97706)
                                          : textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      lead.notes.trim().isNotEmpty ? 'Edit Note' : 'Add Note',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: lead.notes.trim().isNotEmpty
                                            ? const Color(0xFFD97706)
                                            : textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Tooltip(
                              message: 'Delete Lead',
                              child: InkWell(
                                onTap: () => _deleteLead(lead),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.25)),
                                  ),
                                  child: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 17,
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (lead.productCategories.isNotEmpty ||
                        lead.approxSkuCount.isNotEmpty ||
                        lead.gstNumber.isNotEmpty ||
                        lead.companyActivities.isNotEmpty ||
                        lead.notes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor.withValues(alpha: 0.6)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (lead.productCategories.isNotEmpty ||
                                lead.approxSkuCount.isNotEmpty ||
                                lead.gstNumber.isNotEmpty)
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  if (lead.productCategories.isNotEmpty)
                                    _buildDetailPill(
                                      Icons.category_outlined,
                                      'Categories',
                                      lead.productCategories,
                                      isDark,
                                      textPrimary,
                                      textSecondary,
                                    ),
                                  if (lead.approxSkuCount.isNotEmpty)
                                    _buildDetailPill(
                                      Icons.inventory_2_outlined,
                                      'Approx. SKUs',
                                      lead.approxSkuCount,
                                      isDark,
                                      textPrimary,
                                      textSecondary,
                                    ),
                                  if (lead.gstNumber.isNotEmpty)
                                    _buildDetailPill(
                                      Icons.receipt_long_outlined,
                                      'GSTIN',
                                      lead.gstNumber,
                                      isDark,
                                      textPrimary,
                                      textSecondary,
                                    ),
                                ],
                              ),
                            if (lead.companyActivities.isNotEmpty) ...[
                              if (lead.productCategories.isNotEmpty ||
                                  lead.approxSkuCount.isNotEmpty ||
                                  lead.gstNumber.isNotEmpty)
                                const SizedBox(height: 8),
                              Text(
                                'Company Activities',
                                style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w800, color: textSecondary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                lead.companyActivities,
                                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textPrimary),
                              ),
                            ],
                            if (lead.notes.isNotEmpty) ...[
                              if (lead.productCategories.isNotEmpty ||
                                  lead.approxSkuCount.isNotEmpty ||
                                  lead.gstNumber.isNotEmpty ||
                                  lead.companyActivities.isNotEmpty)
                                const Divider(height: 16),
                              Text(
                                'Admin Notes: ${lead.notes}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF059669),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Future<void> _showAttributionDialog(PartnerLead lead) async {
    final isAdmin = context.read<AuthBloc>().state.session?.isAdmin ?? false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FutureBuilder<FullAttributionDetail?>(
              future: MarketingApiService(
                apiClient: InjectionContainer.instance.apiClient,
              ).getLeadAttribution('PARTNER_LEAD', lead.id),
              builder: (context, snap) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lead Attribution • ${lead.companyName}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  MarketingSourceCard(
                    detail: snap.data,
                    isLoading: snap.connectionState == ConnectionState.waiting,
                    isAdmin: isAdmin,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPill(
    IconData icon,
    String label,
    String value,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161E2E) : Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF059669)),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: textSecondary,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, int value, Color accent, Color surfaceColor, Color borderColor, Color textSecondary) {
    return Container(
      width: 170,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: textSecondary)),
          const SizedBox(height: 4),
          Text('$value', style: GoogleFonts.plusJakartaSans(fontSize: 22, fontWeight: FontWeight.w800, color: accent)),
        ],
      ),
    );
  }
}
