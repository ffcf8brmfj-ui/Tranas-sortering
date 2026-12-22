# Spargrisen – status 2026-12-22

Public app stays on 2.36. Development branch: `aventyrsakademin-2.37-spargris`.

Supabase project Aventyrsakademin, EU North, project ref `llxsqbvbrocjexrdxhqk`. Cost quoted by Supabase for creating project: 0 USD/month. No paid project branch or paid feature activated.

## Applied and verified

- Migration `20261222061809_aventyrsakademin_wallet_foundation`: 7 RLS-enabled, non-exposed tables in `aa_private`; no direct authenticated/anon table access.
- 10 public SECURITY INVOKER wrappers, private SECURITY DEFINER implementations with pinned search_path and session/ownership checks.
- Parent creates family with existing local profile keys 9, 11, 12, pairs and revokes child device sessions, manages rewards, opens balance once, credits manually.
- Child can reserve server-priced rewards from own wallet; parent approves/rejects; available/reserved/spent/earned separated. Per-profile locks and unique keys prevent double credit/reservation/decision.
- `tests/wallet-foundation.sql` executed successfully against actual database: 23 scenarios. All synthetic users and data rolled back.
- Supabase issues: security, performance and health checks complete, no warning-level issues. Seven INFO notices for intentionally no permissive RLS policy (deny direct table access). No public SECURITY DEFINER functions.
- Database verified empty of actual users, families, profiles and transactions after test.

## Remaining before release

1. Configure and verify real parent login and child device pairing; anonymous Auth must be reviewed before enabling, including rate-limiting and abuse prevention. Never put a secret/service role key in the public app.
2. Confirm reward credit rule and legacy-star import with parent. Implement verifiable, idempotent checkpoint claims (grade/profile/subject/checkpoint validation, server-controlled award amount). Public client-side question bank cannot by itself prove that a child actually answered without help; no promise of tamper-proof offline evidence.
3. Build mobile wallet and parent view, clear online/offline state, session handling, automatic sync. Maintain `aventyrsakademin-block-v1` unchanged; reward balance independent of local learning stars and XP.
4. Database/API/CI regressions, separate browser tests with parent and paired child, actual physical mobile tests if possible. Publish only after passing. Do not copy learning data or personal names into this DB without defined consent and purpose.

The previous `wallet-foundation.draft.sql` is superseded; use recorded migration only.
