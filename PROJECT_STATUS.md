# SKYLON Competition Update

## Android 2.0.2

The Android window supports screenshots, screen recording and screen sharing. On Android 14, the signed APK installed over 2.0.1, kept the existing PIN and captured the visible SKYLON sign-in screen after unlock. [Release verification](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46864489408) · [Published APK](https://github.com/fsbrussiafederationn-cpu/Skylon-site/releases/tag/v2.0.2)

## Android 2.0.1

Production web deployment restores access for Android WebView and redirects the retired maintenance URL to the homepage. The application loads the production site over HTTPS. On the current site the WebView uses the website's navigation, games, music, store and notifications. The native PIN, biometric lock, offline retry and push registration remain in the shell.

Android 2.0.1 uses versionCode 12 and preserves the package and release certificate. On Android 14, the signed build installed over 2.0.0, kept its configured PIN, and opened the production website after unlock. The separate debug instrumentation run stopped when its test process crashed. The signed upgrade and release check passed. [Release verification](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46812322661) · [Published APK](https://github.com/fsbrussiafederationn-cpu/Skylon-site/releases/tag/v2.0.1)

Working branch: `staging/competition-check`. Version 1.2.1 is an intermediate Android build. Production release is pending.

| Requirement | Status |
| --- | --- |
| Liquid Glass across app and mobile optimizations | Competition theme implemented. Moved 18 unchanged inline images into cacheable asset files and enabled lazy loading where appropriate. Full visual audit and device measurements pending. |
| Side menu and old routes | Legacy links hidden in Competition module. Removal of obsolete code and route audit pending. |
| Competition Collection and Pack | Five tiers, artwork, server sequence, reward grant, history, catalog and banner implemented. |
| YooMoney | Existing SkyCoin checkout is present. Competition checkout and verified provider notification still need integration. |
| Inventory | Competition items, filters, search and details implemented. Unified legacy gifts and frames integration pending. |
| Fragments and Gift Box | Catalogs and transactional opening RPC exist. Fragments odds total 100%. Both cases disabled. Gift economics and missing artwork need resolution before release. |
| Case animation | Client reel, center indicator, result card and persistent request ID exist. Center landing realigns after resize. Award animation reflects rarity and respects reduced motion. Local DOM test covered exact landing, resize, rarity, cleanup and replay. Device timing and live opening still need verification. |
| Profile and gift orbit | Perspective orbit uses avatar occlusion, stops offscreen and honors reduced motion. Isolated depth and lifecycle test passed. Device visual and frame-rate audit pending. |
| XP and frames | Server progression formula and frame selection exist. Server trigger and existing-user backfill added. Twenty frame visuals cropped from the supplied sheet. Active frame and XP now display in the profile. Staging verified automatic grant, permanence, idempotency, selection and account isolation. Frame 9 threshold remains unspecified. |
| Gifts | Legacy collectibles preserved. Individual 3D assets, lifecycle and details need work. |
| Interactive logo | Letter animation implemented. Device verification pending. |
| Bank and PIN / biometric | Existing cards and Android device lock are present. Dedicated bank sessions and transaction verification pending. |
| SkyCoin transfers and simulation | Pending. Investment release remains gated on confirmation that currency cannot be cashed out or requisite review. |
| Avatar | Crop editor exists. Storage upload, ownership policies and avatar selection RPC added. Staging SQL verified ownership, missing-object rejection and profile update. HTTP image upload still needs end-to-end testing. |
| Administration | Existing panel and Evolution access checks preserved. Catalog, economy and progression management need extension. |
| Password recovery | Email request and recovery password form added. Isolated flow test passed, including expired links, password mismatch, update and sign-out. Sending a real email and verifying Supabase redirect configuration remain pending. |
| Schema and security | Eight migrations and three baseline tables installed in Staging, including avatar storage and automatic frame awards. Production backup, migration validation and release pending. |
| Android and production | Signed 1.2.1 and five Android 14 tests passed before latest changes. Protected Vercel Preview built. Production untouched. |
| Release tests | Staging tests covered sequence, idempotency, purchase history, inventory isolation, case settlement and level 310. Production accounts, end-to-end auth/payment and remaining features need verification. |

Last verified build: [Android 1.2.1](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46534676149).
Prior [Staging checks](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46534433936) and [Android device tests](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46535606643).

Frame asset mapping uses four variants each of bronze, silver, gold and elite gold, three blue variants and the final violet frame. This mapping was selected for the twenty numbered rewards from the thirty supplied variants.

[Staging frame and transaction tests](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46631604297) and [Staging avatar policy tests](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46537169208). The supplied red Gift Box image is visible in chat. A repository-readable source file was unavailable during this pass.

Android preview at `59d186c` passed [all five Android 14 tests](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46632207355). The prior attempt on `707ef3f` lost its emulator during the lock test. Vercel reported a successful preview for `67aba45`. The externalized assets were verified byte-for-byte against their previous inlined originals, and the HTML document is 161,038 bytes.

## Legal Center

Exact TXT originals live in `legal/documents/`. The Supabase migration creates
the version registry, accepts/revokes confirmations, records deletion requests,
and exposes administrator publication and statistics. Legal consent is optional.
Staging activates the PostgREST hook and restrictive Storage and public-table
policies. The Staging SQL test verifies exact SHA-256, missing acceptance,
tampered hash, account data preservation, revocation, deletion request replay,
and mandatory publication. [Staging run](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46634246049)

The three supplied originals contain unfilled particulars. Their exact text is
staged for verification. Production needs completed source documents, a backup,
and review of the existing PostgREST hook, non-REST entry points, public Storage,
and Realtime configuration before enforcement is activated. The Android build
loads the established SKYLON web deployment. Legal onboarding on that domain
requires the coordinated web and database rollout.

The expanded [Staging smoke](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46634711262)
passed for mandatory and minor revisions and preserved fixture gifts, medals,
balance and XP. Local DOM checks covered pre-auth drafts, optional consent,
account binding, revocation, deletion requests and refusal. [All five Android
14 tests](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46634447468)
passed. Signed [APK 1.2.2](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46634445863/artifacts/15481037877)
keeps `com.skylon.lumoplatform`, increases versionCode to 10, and uses the
same certificate as 1.2.1. This build requires the coordinated Production
web and Supabase rollout to exercise Legal Center on the existing app domain.

## SKYLON 2.0 integration

The `remaster/v2` candidate integrates production navigation and legacy case
fixes with the stabilization branch. The web application shows administration
links only after a confirmed account passes the server's `is_admin` check.
Production role assignments still require verification. Android builds default
to 2.0.0 (versionCode 11). Production web deployment, backup, signed upgrade
verification and APK publication are pending.

[Staging verification](https://github.com/fsbrussiafederationn-cpu/Skylon-site/actions/runs/46639093795)
passed Competition, frame grants and admin Gold authorization, replay,
negative-balance rejection and audit history. The new web client pauses
Skycoin orders and withdrawal requests while keeping past records visible.
Migration 009 revokes client access to the affected order and withdrawal RPCs.
