from hashlib import sha256
from pathlib import Path

print("begin;")
for kind in ("offer", "privacy", "consent"):
    data = Path(f"legal/documents/{kind}.txt").read_bytes()
    body = data.decode("utf-8")
    assert "$legal_source$" not in body
    print(f"""insert into public.legal_documents(kind,version,body,effective_at)
values ('{kind}','1.0',$legal_source${body}$legal_source$,'2026-12-01 00:00+00')
on conflict (kind,version) do nothing;
do $$ begin
  if not exists (select from public.legal_documents where kind='{kind}' and version='1.0'
                 and checksum='{sha256(data).hexdigest()}') then
    raise exception 'Document bytes do not match source';
  end if;
end $$;""")
print("commit;")
