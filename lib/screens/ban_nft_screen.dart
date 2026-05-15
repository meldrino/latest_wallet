// lib/screens/ban_nft_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class BanNftScreen extends StatelessWidget {
  const BanNftScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Banano NFTs', style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.info_outline, color: Color(0xFFFBDD11), size: 64),
              const SizedBox(height: 24),
              const Text(
                'No Banano NFTs Here',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              const Text(
                'To the best of our knowledge, there are currently no NFTs on the Banano network.\n\n'
                'There used to be, but they were moved to the WAX network.',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 14,
                  height: 1.6,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: () async {
                  final uri = Uri.parse('https://wax.atomichub.io/market?collection_name=banano');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Browse Banano NFTs on WAX'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFBDD11),
                  side: const BorderSide(color: Color(0xFFFBDD11)),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
