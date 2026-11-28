// Copyright 2026 Ferrite Engineering LLC
// SPDX-License-Identifier: Apache-2.0

import 'package:crux_license/crux_license.dart';

/// One policy as the 1.2 release shipped it: the id a 1.x licence key carries,
/// and what that id must still resolve to.
class ShippedPolicy {
  const ShippedPolicy(this.id, this.name, this.tier, this.products);

  final String id;
  final String name;
  final LicenseTier tier;
  final Set<CruxProduct> products;
}

const Set<CruxProduct> _wave = <CruxProduct>{CruxProduct.waveCrux};
const Set<CruxProduct> _net = <CruxProduct>{CruxProduct.netCrux};
const Set<CruxProduct> _lint = <CruxProduct>{CruxProduct.lintCrux};
const Set<CruxProduct> _sim = <CruxProduct>{CruxProduct.simCrux};
const Set<CruxProduct> _suite = <CruxProduct>{
  CruxProduct.waveCrux,
  CruxProduct.netCrux,
  CruxProduct.lintCrux,
  CruxProduct.simCrux,
};

/// The policy table at the 1.2 pin, copied from the artefact that shipped
/// (`keygen_policy_table.dart` at the commit the 1.2 products pin), so the
/// expectation comes from outside the code under test.
///
/// A licence key carries a policy id and nothing else. A 1.x key therefore
/// keeps working in a later release exactly as long as every id below still
/// resolves to the same tier and products. The live table may grow; it must
/// never lose or re-tier an id here.
const List<ShippedPolicy> kShippedPolicies12 = <ShippedPolicy>[
  ShippedPolicy(
    'd605860a-3fd7-405e-b280-020e8bc0e9a2',
    'wavecrux-pro-monthly',
    LicenseTier.pro,
    _wave,
  ),
  ShippedPolicy(
    'acc0c1df-11b5-464b-bcec-e171a233c601',
    'wavecrux-pro-annual',
    LicenseTier.pro,
    _wave,
  ),
  ShippedPolicy(
    '372af53a-4181-4fe0-b260-f9e0865ef356',
    'wavecrux-ent-monthly',
    LicenseTier.enterprise,
    _wave,
  ),
  ShippedPolicy(
    'fbc21fcb-89a2-412b-a24e-c811f44fc042',
    'wavecrux-ent-annual',
    LicenseTier.enterprise,
    _wave,
  ),
  ShippedPolicy(
    'a1442d59-4738-4459-be8c-2a6c94ffeebb',
    'netcrux-pro-monthly',
    LicenseTier.pro,
    _net,
  ),
  ShippedPolicy(
    '6c4c2f26-71f7-4166-bd68-f0b98ebc33a4',
    'netcrux-pro-annual',
    LicenseTier.pro,
    _net,
  ),
  ShippedPolicy(
    'a157dc45-9f46-4bb2-a333-8a9d450ffe1d',
    'netcrux-ent-monthly',
    LicenseTier.enterprise,
    _net,
  ),
  ShippedPolicy(
    '9ab20bd8-0cd1-462f-80ae-6ce723ddb9b5',
    'netcrux-ent-annual',
    LicenseTier.enterprise,
    _net,
  ),
  ShippedPolicy(
    '9247e8e4-43be-42a4-bd30-2ac6d84f469e',
    'lintcrux-pro-monthly',
    LicenseTier.pro,
    _lint,
  ),
  ShippedPolicy(
    'b4494625-d265-4bcb-8fab-c1baded97ea3',
    'lintcrux-pro-annual',
    LicenseTier.pro,
    _lint,
  ),
  ShippedPolicy(
    'c7188c0c-d17d-408a-932c-41a2834c3920',
    'lintcrux-ent-monthly',
    LicenseTier.enterprise,
    _lint,
  ),
  ShippedPolicy(
    'e29d04c0-ecee-4d89-addc-15fd4cdab8dc',
    'lintcrux-ent-annual',
    LicenseTier.enterprise,
    _lint,
  ),
  ShippedPolicy(
    '416eacca-6f06-4714-8d9f-b3ce78f6eae5',
    'simcrux-pro-monthly',
    LicenseTier.pro,
    _sim,
  ),
  ShippedPolicy(
    'fff95c60-e89b-4d27-a7c3-dd5f34cec31e',
    'simcrux-pro-annual',
    LicenseTier.pro,
    _sim,
  ),
  ShippedPolicy(
    'f0042fb8-17a1-417f-83f8-9e37597168a6',
    'simcrux-ent-monthly',
    LicenseTier.enterprise,
    _sim,
  ),
  ShippedPolicy(
    '997e030e-2e88-42aa-88d5-e313267437fe',
    'simcrux-ent-annual',
    LicenseTier.enterprise,
    _sim,
  ),
  ShippedPolicy(
    'a4af38e8-417a-43c3-8191-66807ee7ff7c',
    'suite-pro-monthly',
    LicenseTier.pro,
    _suite,
  ),
  ShippedPolicy(
    '1efa72c0-b310-48eb-a72c-dda64820f9da',
    'suite-pro-annual',
    LicenseTier.pro,
    _suite,
  ),
  ShippedPolicy(
    '2e44ce1d-b74a-4b22-8339-289d2b25d520',
    'suite-ent-monthly',
    LicenseTier.enterprise,
    _suite,
  ),
  ShippedPolicy(
    '0c0dfcf4-d62a-4b23-aa41-d54f13ce25e5',
    'suite-ent-annual',
    LicenseTier.enterprise,
    _suite,
  ),
  ShippedPolicy(
    '3385bb71-4305-4ccb-b389-5339492fa2ee',
    'edu-annual',
    LicenseTier.edu,
    _suite,
  ),
];
