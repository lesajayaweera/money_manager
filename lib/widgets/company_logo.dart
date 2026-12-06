import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/cse_service.dart';
import 'ui_kit.dart';

/// A listed company's logo from the exchange's image server. While it loads,
/// or when the company has none, the first letters of its symbol stand in.
class CompanyLogo extends StatelessWidget {
  /// Path on the image server, as the exchange lists it.
  final String? path;

  /// Symbol, with or without the share class, for the stand-in.
  final String ticker;
  final double size;

  const CompanyLogo({
    super.key,
    required this.path,
    required this.ticker,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final url = CseService.logoUrl(path);
    final radius = BorderRadius.circular(size * 0.28);
    final letters = ticker.split('.').first;
    final stand = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppUi.raised(context),
        borderRadius: radius,
      ),
      child: _Letters(letters, size, onWhite: false),
    );
    if (url == null) return ExcludeSemantics(child: stand);

    // Logos are drawn on white, so they keep a white tile in dark mode too.
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.08),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: radius,
          border: Border.all(color: AppUi.border(context)),
        ),
        child: Image.network(
          url,
          fit: BoxFit.contain,
          cacheWidth: (size * 3).round(),
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => _Letters(letters, size, onWhite: true),
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : _Letters(letters, size, onWhite: true),
        ),
      ),
    );
  }
}

class _Letters extends StatelessWidget {
  final String text;
  final double size;
  final bool onWhite;
  const _Letters(this.text, this.size, {required this.onWhite});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text.length > 2 ? text.substring(0, 2) : text,
        style: GoogleFonts.inter(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w700,
          color:
              onWhite ? const Color(0xFF6B7280) : AppUi.textSecondary(context),
        ),
      ),
    );
  }
}
