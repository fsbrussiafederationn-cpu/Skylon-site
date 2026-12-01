begin;

do $$
declare
  manager uuid := gen_random_uuid();
  member uuid := gen_random_uuid();
  request_id uuid := gen_random_uuid();
begin
  insert into auth.users(id,email) values
    (manager,manager||'@example.invalid'),(member,member||'@example.invalid');
  update public.profiles set is_admin=true where id=manager;
  update public.profiles set gold=20 where id=member;

  perform set_config('request.jwt.claim.sub',member::text,true);
  set local role authenticated;
  begin
    perform public.skylon_admin_adjust_gold(member,5,request_id);
    raise exception 'Non-admin adjusted Gold';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',manager::text,true);
  if public.skylon_admin_adjust_gold(member,5,request_id) is distinct from 25
     or public.skylon_admin_adjust_gold(member,5,request_id) is distinct from 25 then
    raise exception 'Gold adjustment or replay returned an incorrect balance';
  end if;
  begin
    perform public.skylon_admin_adjust_gold(member,6,request_id);
    raise exception 'Conflicting replay accepted';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.skylon_admin_adjust_gold(member,-26,gen_random_uuid());
    raise exception 'Negative balance accepted';
  exception when invalid_parameter_value then null;
  end;
  reset role;
  if (select gold from public.profiles where id=member) is distinct from 25
     or (select count(*) from public.skylon_gold_adjustments where target_id=member) <> 1
     or not exists (select from public.skylon_gold_adjustments where operation_id=request_id and actor_id=manager and delta=5) then
    raise exception 'Unexpected balance or audit history';
  end if;
  raise notice 'Admin Gold checks passed';
end
$$;

rollback;
