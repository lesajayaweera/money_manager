import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../models/transaction_model.dart';
import '../providers/lend_borrow_provider.dart';
import '../screens/lend_borrow_detail_screen.dart';

/// A transaction made by a lend or borrow record is changed from that record,
/// so the two never disagree. Returns true when [tx] belongs to one: the user
/// has then been told, and offered the record.
Future<bool> redirectIfLoanLinked(
    BuildContext context, TransactionModel tx) async {
  final id = tx.lendBorrowId;
  if (id == null) return false;
  final loans = context.read<LendBorrowProvider>();
  if (loans.entries.every((e) => e.id != id)) await loans.loadEntries();
  if (!context.mounted) return true;
  final matches = loans.entries.where((e) => e.id == id);
  // The record is gone, so this is an ordinary transaction now.
  if (matches.isEmpty) return false;
  final entry = matches.first;

  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(entry.isLent ? 'Part of a loan' : 'Part of a borrowing',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
      content: Text(
        'This belongs to your record with ${entry.personName}. Change or '
        'delete it there, so the record and your accounts stay the same.',
        style: GoogleFonts.inter(fontSize: 15, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Open record'),
        ),
      ],
    ),
  );
  if (open == true && context.mounted) {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => LendBorrowDetailScreen(entry: entry),
    ));
  }
  return true;
}
