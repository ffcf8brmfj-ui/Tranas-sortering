"""Extract the existing wallet proof RPC and schema for disposable tests, no production DDL."""
import pathlib,re
root=pathlib.Path(__file__).resolve().parents[1]
def read(n):return (root/'supabase/migrations'/n).read_text()
a=read('20261222061809_aventyrsakademin_wallet_foundation.sql')
b=read('20261222062314_aventyrsakademin_diagnostic_credit.sql')
c=read('20261222062541_aventyrsakademin_checkpoint_scope.sql')
def get(s,pattern):
 m=re.search(pattern,s,re.S);assert m,pattern;return m.group()
print(get(b,r'create table aa_private\.aa_diagnostic_results \(.*?\n\);'))
print(get(c,r'alter table aa_private\.aa_diagnostic_results add column receipt_fingerprint text not null;\ncreate unique index aa_receipt_fingerprint_once.*?;'))
print("""-- Ledger scaffold only; no real user balances.
alter table aa_private.aa_star_transactions add column profile_id uuid references aa_private.aa_profiles(id),
 add column kind text, add column amount integer, add column diagnostic_result_id uuid references aa_private.aa_diagnostic_results(id);
create unique index quality_wallet_once on aa_private.aa_star_transactions(diagnostic_result_id) where diagnostic_result_id is not null;
""")
print(get(a,r'create function aa_private\.aa_paired_profile\(\).*?\nend \$\$;'))
print(get(c,r'create or replace function aa_private\.aa_claim_diagnostic\(.*?\nend \$\$;'))
print(get(b,r'revoke all on function aa_private\.aa_claim_diagnostic.*?grant execute on function public\.aa_claim_diagnostic\(text,text,text,jsonb\) to authenticated;'))
print('revoke all on function aa_private.aa_paired_profile() from public,anon,authenticated;')
