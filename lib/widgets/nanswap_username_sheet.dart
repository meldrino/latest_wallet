import 'package:flutter/material.dart';
import '../services/wallet_provider.dart';

/// Optional merge when [NftService] already queried by Nano address and Nanswap
/// returned nothing useful. Profile slug (e.g. `nans-svy`) is not your email —
/// it is shown on nanswap.com/art next to your avatar.
void showNanswapUsernameSheet(
  BuildContext context,
  WalletProvider wallet, {
  VoidCallback? onSaved,
}) {
  final controller =
      TextEditingController(text: wallet.nanswapArtUsername ?? '');
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF16213E),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Optional: Nanswap profile name',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'The wallet always loads NaNFTs by your Nano address first. '
              'If that list is empty, enter the short name shown next to your '
              'avatar on nanswap.com/art (e.g. nans-svy) — not your email — '
              'so we can merge what their API returns for that profile.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'e.g. nans-svy',
                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                filled: true,
                fillColor: const Color(0xFF1A1A2E),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: const Color(0xFF4A90E2).withValues(alpha: 0.5)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF4A90E2)),
                ),
              ),
              autocorrect: false,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  onPressed: () async {
                    if (ctx.mounted) Navigator.pop(ctx);
                    await wallet.setNanswapArtUsername(null);
                    onSaved?.call();
                  },
                  child: const Text('Clear',
                      style: TextStyle(color: Colors.white38)),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: () async {
                    final newUsername = controller.text;
                    if (ctx.mounted) Navigator.pop(ctx);
                    await wallet.setNanswapArtUsername(newUsername);
                    onSaved?.call();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4A90E2),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      );
    },
  ).whenComplete(controller.dispose);
}
