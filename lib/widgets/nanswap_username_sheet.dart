// lib/widgets/nanswap_username_sheet.dart
import 'package:flutter/material.dart';
import '../services/wallet_provider.dart';

void showNanswapUsernameSheet(
  BuildContext context,
  WalletProvider wallet, {
  VoidCallback? onSaved,
}) {
  final usernameController =
      TextEditingController(text: wallet.nanswapArtUsername ?? '');
  final emailController =
      TextEditingController(text: wallet.nanswapArtEmail ?? '');
  String loginType = wallet.nanswapArtLoginType ?? 'email';

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF16213E),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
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
                  'Nanswap Art Account',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Enter the short profile name shown on nanswap.com/art next to your avatar, '
                  'plus the login details so you can always get back in.',
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
                const SizedBox(height: 16),

                // Username
                TextField(
                  controller: usernameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Profile username (e.g. andy-ub7)',
                    labelStyle: const TextStyle(color: Colors.white54),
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
                const SizedBox(height: 12),

                // Login type selector
                const Text('Login method',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _LoginTypeChip(
                      label: 'Email',
                      icon: Icons.email_outlined,
                      selected: loginType == 'email',
                      onTap: () => setSheetState(() => loginType = 'email'),
                    ),
                    const SizedBox(width: 8),
                    _LoginTypeChip(
                      label: 'Google',
                      icon: Icons.account_circle_outlined,
                      selected: loginType == 'google',
                      onTap: () => setSheetState(() => loginType = 'google'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Email address
                TextField(
                  controller: emailController,
                  style: const TextStyle(color: Colors.white),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: loginType == 'google'
                        ? 'Google account email'
                        : 'Email address (magic link sent here)',
                    labelStyle: const TextStyle(color: Colors.white54),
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
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    TextButton(
                      onPressed: () async {
                        if (ctx.mounted) Navigator.pop(ctx);
                        await wallet.setNanswapArtAccount(null, null, null);
                        onSaved?.call();
                      },
                      child: const Text('Clear',
                          style: TextStyle(color: Colors.white38)),
                    ),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () async {
                        if (ctx.mounted) Navigator.pop(ctx);
                        await wallet.setNanswapArtAccount(
                          usernameController.text.trim(),
                          loginType,
                          emailController.text.trim(),
                        );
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
      );
    },
  ).whenComplete(() {
    usernameController.dispose();
    emailController.dispose();
  });
}

class _LoginTypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _LoginTypeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF4A90E2).withValues(alpha: 0.2)
              : const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF4A90E2)
                : Colors.white24,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 16,
                color: selected ? const Color(0xFF4A90E2) : Colors.white38),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: selected
                        ? const Color(0xFF4A90E2)
                        : Colors.white38,
                    fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
