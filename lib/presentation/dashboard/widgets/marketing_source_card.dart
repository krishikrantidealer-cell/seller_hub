import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/models/attribution.dart';

class MarketingSourceCard extends StatelessWidget {
  final FullAttributionDetail? detail;
  final bool isLoading;
  final bool isAdmin;

  const MarketingSourceCard({
    super.key,
    required this.detail,
    this.isLoading = false,
    this.isAdmin = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
    final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF059669).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.campaign_rounded, size: 16, color: Color(0xFF059669)),
              ),
              const SizedBox(width: 10),
              Text(
                'Marketing Source',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              const Spacer(),
              if (detail != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    detail!.channel,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF059669),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF059669)),
              ),
            )
          else if (detail == null)
            Text(
              'No attribution data recorded (legacy order or direct checkout).',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textMuted),
            )
          else ...[
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                _meta('Device', detail!.deviceType ?? '—', textPrimary, textMuted),
                _meta('Browser', detail!.browser ?? '—', textPrimary, textMuted),
                if ((detail!.inAppBrowser ?? '').isNotEmpty)
                  _meta('In-App Browser', detail!.inAppBrowser!, textPrimary, textMuted),
                _meta('Days to Convert', '${detail!.daysToConvert} day(s)', textPrimary, textMuted),
                if (isAdmin && (detail!.ipAddress ?? '').isNotEmpty)
                  _meta('IP Address (Admin)', detail!.ipAddress!, textPrimary, textMuted),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 680;
                final ftBox = _touchBox('First Touch', detail!.firstTouch, isDark, border, textPrimary, textMuted);
                final ltBox = _touchBox('Last Touch', detail!.lastTouch, isDark, border, textPrimary, textMuted);
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: ftBox),
                      const SizedBox(width: 12),
                      Expanded(child: ltBox),
                    ],
                  );
                }
                return Column(
                  children: [
                    ftBox,
                    const SizedBox(height: 10),
                    ltBox,
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _meta(String label, String value, Color textPrimary, Color textMuted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w700, color: textMuted)),
        const SizedBox(height: 2),
        Text(value, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary)),
      ],
    );
  }

  Widget _touchBox(
    String title,
    AttributionTouchPoint? tp,
    bool isDark,
    Color border,
    Color textPrimary,
    Color textMuted,
  ) {
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final clickIds = [
      if ((tp?.gclid ?? '').isNotEmpty) 'gclid: ${tp!.gclid}',
      if ((tp?.gbraid ?? '').isNotEmpty) 'gbraid: ${tp!.gbraid}',
      if ((tp?.wbraid ?? '').isNotEmpty) 'wbraid: ${tp!.wbraid}',
      if ((tp?.fbclid ?? '').isNotEmpty) 'fbclid: ${tp!.fbclid}',
      if ((tp?.srsltid ?? '').isNotEmpty) 'srsltid: ${tp!.srsltid}',
      if ((tp?.msclkid ?? '').isNotEmpty) 'msclkid: ${tp!.msclkid}',
    ].join(' • ');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w800, color: textPrimary)),
              Text(
                tp?.channel ?? '—',
                style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFF059669)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _kv('Source / Medium', '${tp?.utmSource ?? '—'} / ${tp?.utmMedium ?? '—'}', textPrimary, textMuted),
          _kv('Campaign', tp?.utmCampaign ?? '—', textPrimary, textMuted),
          _kv('Term / Content', '${tp?.utmTerm ?? '—'} / ${tp?.utmContent ?? '—'}', textPrimary, textMuted),
          if (clickIds.isNotEmpty) _kv('Click IDs', clickIds, textPrimary, textMuted),
          _kv('Referrer', tp?.referrer ?? '—', textPrimary, textMuted),
          _kv('Landing Page', tp?.landingPageUrl ?? '—', textPrimary, textMuted),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, Color textPrimary, Color textMuted) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(k, style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w600, color: textMuted)),
          ),
          Expanded(
            child: Text(
              v,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.plusJakartaSans(fontSize: 10.5, fontWeight: FontWeight.w600, color: textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
