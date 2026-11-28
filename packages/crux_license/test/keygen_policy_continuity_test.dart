// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_license/crux_license.dart';
import 'package:crux_license/src/keygen_policy_table.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/keygen_policy_table_1_2.dart';
import 'support/license_fixtures.dart';

/// Every licence key a 1.x build issued still opens in a later release.
///
/// A key carries a policy id and no entitlements, so continuity is exactly the
/// claim that each id the earlier release knew still resolves to the same tier
/// and the same products. `keygen_policy_table_test.dart` counts entries, which
/// a regenerated table with one id swapped for another would still satisfy;
/// this file compares by id against the table as that release shipped it.
void main() {
  /// What is wrong with [table] against the shipped policies, one line each.
  List<String> continuityProblems(Map<String, KeygenPolicy> table) {
    final problems = <String>[];
    for (final shipped in kShippedPolicies12) {
      final now = table[shipped.id];
      if (now == null) {
        problems.add('${shipped.name} (${shipped.id}) is gone');
        continue;
      }
      if (now.tier != shipped.tier) {
        problems.add(
          '${shipped.name} was ${shipped.tier.name}, now ${now.tier.name}',
        );
      }
      if (now.products.length != shipped.products.length ||
          !now.products.containsAll(shipped.products)) {
        problems.add('${shipped.name} products changed');
      }
    }
    return problems;
  }

  group('the shipped policy list', () {
    test('is the full table the earlier release shipped', () {
      expect(kShippedPolicies12, hasLength(21));
      expect(
        kShippedPolicies12.map((p) => p.id).toSet(),
        hasLength(21),
        reason: 'ids are unique',
      );
    });
  });

  group('the table keeps every shipped policy', () {
    test('each id resolves to the same tier and products', () {
      expect(continuityProblems(kKeygenPolicies), isEmpty);
    });

    test('each id still carries the same SKU name', () {
      for (final shipped in kShippedPolicies12) {
        expect(
          kKeygenPolicies[shipped.id]?.name,
          shipped.name,
          reason: shipped.id,
        );
      }
    });

    test('a dropped id is reported, by id, even at the same size', () {
      final dropped = <String, KeygenPolicy>{...kKeygenPolicies}
        ..remove(kShippedPolicies12.first.id);
      // A stand-in under a fresh id keeps the count at 21, which is the
      // regeneration the count assertion cannot see.
      dropped['00000000-0000-4000-8000-000000000000'] = const KeygenPolicy(
        id: '00000000-0000-4000-8000-000000000000',
        name: 'stand-in',
        tier: LicenseTier.pro,
        products: <CruxProduct>{CruxProduct.waveCrux},
        duration: Duration(days: 31),
      );
      expect(dropped, hasLength(kKeygenPolicies.length));
      expect(continuityProblems(dropped), hasLength(1));
      expect(continuityProblems(dropped).single, contains('is gone'));
    });

    test('a re-tiered id is reported', () {
      final shipped = kShippedPolicies12.first;
      final live = kKeygenPolicies[shipped.id]!;
      final retiered = <String, KeygenPolicy>{
        ...kKeygenPolicies,
        shipped.id: KeygenPolicy(
          id: live.id,
          name: live.name,
          tier: LicenseTier.enterprise,
          products: live.products,
          duration: live.duration,
          stripeLookupKey: live.stripeLookupKey,
        ),
      };
      expect(continuityProblems(retiered), hasLength(1));
      expect(continuityProblems(retiered).single, contains('was pro'));
    });

    test('a changed product set is reported', () {
      final shipped = kShippedPolicies12.first;
      final live = kKeygenPolicies[shipped.id]!;
      final narrowed = <String, KeygenPolicy>{
        ...kKeygenPolicies,
        shipped.id: KeygenPolicy(
          id: live.id,
          name: live.name,
          tier: live.tier,
          products: const <CruxProduct>{CruxProduct.netCrux},
          duration: live.duration,
          stripeLookupKey: live.stripeLookupKey,
        ),
      };
      expect(continuityProblems(narrowed), hasLength(1));
    });

    test('a grown table is not a problem', () {
      final grown = <String, KeygenPolicy>{
        ...kKeygenPolicies,
        'ffffffff-0000-4000-8000-000000000000': const KeygenPolicy(
          id: 'ffffffff-0000-4000-8000-000000000000',
          name: 'a-later-sku',
          tier: LicenseTier.pro,
          products: <CruxProduct>{CruxProduct.simCrux},
          duration: Duration(days: 31),
        ),
      };
      expect(continuityProblems(grown), isEmpty);
    });
  });

  group('a key minted for each shipped policy validates', () {
    late TestIssuerKeys keys;
    late KeygenLicenseIssuer issuer;
    final duringTerm = DateTime.utc(2026, 9);

    setUpAll(() async {
      keys = await TestIssuerKeys.fromSeed(11);
      issuer = KeygenLicenseIssuer(
        accountId: testAccountId,
        verifyKey: keys.verifyKey,
      );
    });

    for (final shipped in kShippedPolicies12) {
      test('${shipped.name} (${shipped.id})', () async {
        final key = await keys.mintKey(keyPayload(policy: shipped.id));
        for (final product in CruxProduct.values) {
          final result = await CruxLicenseValidator(
            product: product,
            issuers: <LicenseIssuer>[issuer],
          ).validate(key, now: duringTerm);
          if (shipped.products.contains(product)) {
            expect(result, isA<LicenseAccepted>(), reason: product.name);
            expect(result.grant!.tier, shipped.tier, reason: product.name);
            expect(result.grant!.products, shipped.products);
          } else {
            expect(
              result,
              isNot(isA<LicenseAccepted>()),
              reason: '${product.name} is not in ${shipped.name}',
            );
          }
        }
      });
    }
  });
}
