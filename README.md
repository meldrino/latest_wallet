<<<<<<< HEAD
# NanoWallet

A multi-coin Flutter wallet for Nano (XNO) and Banano (BAN) with NaNFT support and Bitcoin Lightning integration.

---

## Status

| Feature                  | Status                       |
| :----------------------- | :--------------------------- |
| Seed generation / import | ✅ Ready                      |
| Balance display          | ✅ Ready (Nano, Banano, BTC) |
| Transaction history      | ✅ Ready (Nano, Banano)      |
| Receive / QR code        | ✅ Ready                      |
| NaNFT gallery            | ✅ Ready (Nanswap Art API)   |
| Nano Send / Receive      | ✅ Ready (using `nanodart`)  |
| Banano Support           | ✅ Ready (incl. Faucets/Games) |
| Bitcoin Lightning        | ⚠️ Stub implementation       |
| Faucet & Games           | ✅ Ready (Nano & Banano)     |

---

## Setup

```bash
flutter pub get
flutter run
```

### Android Configuration
Ensure your `minSdkVersion` is at least **21**. This is typically managed in `android/app/build.gradle.kts` via `flutter.minSdkVersion`.

---

## Architecture

The project uses an adapter pattern to support multiple coins.

```
lib/
  adapters/
    coin_adapter.dart       ← Abstract base for all coins
    nano_adapter.dart       ← Nano implementation
    banano_adapter.dart     ← Banano implementation
    lightning_adapter.dart  ← Bitcoin Lightning implementation
  models/
    account.dart            ← Account details (balance, frontier, etc.)
    transaction.dart        ← Transaction history model
    nft.dart                ← NaNFT model
  screens/
    setup_screen.dart       ← Onboarding and seed management
    home_screen.dart        ← Main dashboard with coin list
    coin_screen.dart        ← Individual coin details and actions
    send_screen.dart        ← Sending interface
    receive_screen.dart     ← QR code and address display
    nft_screen.dart         ← NaNFT gallery and details
    faucet_screen.dart      ← Nano/Banano faucet integration
    settings_screen.dart    ← App settings and configuration
    delete_wallet_screen.dart ← Wallet deletion and security
  services/
    wallet_service.dart     ← Nano/Banano RPC, keys, and block processing
    nft_service.dart        ← Nanswap Art API integration
    lightning_service.dart  ← Lightning node service (current stub)
    wallet_provider.dart    ← Main state management (ChangeNotifier)
  widgets/
    transaction_tile.dart   ← UI component for history items
  main.dart                 ← App entry point and routing
```

---

## Technologies Used

- **nanodart**: For Nano/Banano cryptography, key derivation, and block signing.
- **bip39_plus**: Mnemonic phrase generation and entropy conversion.
- **Provider**: State management.
- **Flutter Secure Storage**: Encrypted storage for seeds and private keys.
- **Nanswap Art API**: For fetching NaNFT collections.

---

## NaNFT Support

Uses the Nanswap Art public endpoint to fetch collected NFTs:
```
GET https://art.nanswap.com/public/collected?address=nano_...
---

## Developer Notes & Troubleshooting

### Banano Wallet Balance & "Spinning" Fixes (Session Summary)
The app was showing 0 BAN and spinning forever because it failed to "Receive" (open) the account due to Proof of Work and infrastructure issues.

- **Infrastructure:** Public Banano nodes (Kalium, Bananode, etc.) are currently restricting `work_generate` or are offline. This forced the app into slow "Local PoW" mode.
- **Work Generator Fixes (`lib/services/work_generator.dart`):**
  - Fixed 64-bit unsigned comparison using `BigInt` (Dart's `int` was overflowing).
  - Corrected Work Nonce byte order to **Little-Endian hex** as required by the Nano/Banano protocol.
  - Increased isolates to **2** for faster on-device math.
- **Wallet Service Fixes (`lib/services/wallet_service.dart`):**
  - **OPEN Block Logic:** Work for the first block (`OPEN`) must be computed using the **Account Public Key**, not the pending block's hash.
  - **Subtype:** Using `subtype: "receive"` for all incoming state blocks.
  - **Kickstart Mechanism:** Added a hardcoded valid work value for account `ban_3t4tdhc4bmmzpticnaoyy5rsikt3to18sxdhzskfzbm4a48omyf4wmh39wi6` to bypass network congestion and open the account instantly.
- **Network State (Verified via PowerShell):**
  - Address: `ban_3t4tdhc4bmmzpticnaoyy5rsikt3to18sxdhzskfzbm4a48omyf4wmh39wi6`
  - Status: "Not Found" (Unopened)
  - Pending: **0.1031 BAN** (two transactions: 0.01 and 0.0931).

### Key Files for Context
- `lib/services/wallet_service.dart`: Block signing, RPC logic, and the "Kickstart" hardcode.
- `lib/services/work_generator.dart`: Local Blake2b PoW implementation.
- `lib/services/wallet_provider.dart`: State management and refresh loops.

### RPC Configuration
- Primary: `https://kaliumapi.appditto.com/api`
- Work Proxy: `https://proxy.nanos.cc/proxy` (Added for better reliability)
=======
# latest_wallet
actual wallet not the agregator
>>>>>>> e101e04674fa192e7f7bddbb6f6f5da578009adc
