import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/sms_draft_model.dart';
import 'ui_kit.dart';

/// The bank SMS behind a captured draft, shown as the message bubble it
/// arrived as, so it can be checked before anything is saved.
class SmsMessageCard extends StatelessWidget {
  final SmsDraftModel draft;

  const SmsMessageCard({super.key, required this.draft});

  @override
  Widget build(BuildContext context) {
    final original = draft.originalBody.trim();
    final redacted = draft.rawBody.trim();
    final body = original.isNotEmpty ? original : redacted;
    final isLegacyDraft = original.isEmpty && redacted.isNotEmpty;
    final when = draft.transactionDate ?? draft.createdAt;
    final last4 = draft.accountLast4?.trim() ?? '';
    final source = last4.isEmpty ? draft.bank : '${draft.bank} · ••$last4';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppUi.raised(context),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.sms_outlined,
                  size: 18, color: AppUi.textSecondary(context)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppUi.textPrimary(context),
                    ),
                  ),
                  Text(
                    'From ${draft.sender}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                        fontSize: 13, color: AppUi.textSecondary(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              DateFormat('d MMM, h:mm a').format(when),
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppUi.textSecondary(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: AppUi.raised(context),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
          ),
          child: SelectableText(
            body.isEmpty ? 'The message text is not available' : body,
            style: GoogleFonts.inter(
              fontSize: 15,
              height: 1.45,
              color: AppUi.textPrimary(context),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                isLegacyDraft
                    ? Icons.info_outline_rounded
                    : Icons.lock_outline_rounded,
                size: 16,
                color: AppUi.textSecondary(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isLegacyDraft
                    ? 'This older draft kept only a private version of the '
                        'message, with account details hidden'
                    : 'Stored only on this phone',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  height: 1.35,
                  color: AppUi.textSecondary(context),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
