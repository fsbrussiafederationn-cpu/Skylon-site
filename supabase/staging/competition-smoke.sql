begin;

do $$
declare
  buyer uuid := gen_random_uuid();
  outsider uuid := gen_random_uuid();
  operation uuid := gen_random_uuid();
  order_id uuid;
  order_data jsonb;
  prize jsonb;
  progression jsonb;
  state jsonb;
  tier_no integer;
  price integer;
  prices integer[] := array[5000,10000,50000,89900,199900];
begin
  insert into auth.users(id,email) values
    (buyer,buyer::text || '@example.invalid'), (outsider,outsider::text || '@example.invalid');
  update public.profiles set gold=100, level=310, xp=166 where id=buyer;
  perform set_config('request.jwt.claim.sub',buyer::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',buyer)::text,true);

  set local role authenticated;
  if has_function_privilege(current_user,'public.competition_confirm_payment(uuid,text,integer,text)','execute')
     or has_function_privilege(current_user,'public.competition_open_case(text,uuid)','execute')
     or public.is_admin() is distinct from false then
    raise exception 'Unexpected privileges for a regular user';
  end if;
  state := public.competition_collection();
  if (state->0->>'unlocked')::boolean is distinct from true
     or (state->1->>'unlocked')::boolean is distinct from false then
    raise exception 'Incorrect initial collection state';
  end if;
  reset role;

  set local role service_role;
  begin
    perform public.competition_create_order(buyer,2);
    raise exception 'Silver accepted without Bronze';
  exception when invalid_parameter_value then
    if sqlerrm <> 'Previous levels must be paid first' then raise; end if;
  end;
  foreach price in array prices loop
    tier_no := array_position(prices,price);
    order_data := public.competition_create_order(buyer,tier_no);
    order_id := (order_data->>'id')::uuid;
    if (order_data->>'amount_kopecks')::integer is distinct from price
       or public.competition_create_order(buyer,tier_no) is distinct from order_data then
      raise exception 'Incorrect price or order replay at tier %', tier_no;
    end if;
    begin
      perform public.competition_confirm_payment(order_id,order_id::text,price-1,'RUB');
      raise exception 'Incorrect amount accepted';
    exception when invalid_parameter_value then
      if sqlerrm <> 'Amount mismatch' then raise; end if;
    end;
    perform public.competition_confirm_payment(order_id,order_id::text,price,'RUB');
    perform public.competition_confirm_payment(order_id,order_id::text,price,'RUB');
  end loop;
  reset role;

  set local role authenticated;
  progression := public.competition_progression();
  if jsonb_array_length(public.competition_checkout_history()) <> 5
     or (select count(*) from jsonb_array_elements(public.competition_inventory()) as item
         where item->>'source' = 'competition') <> 10
     or (progression->>'level')::integer is distinct from 310
     or (progression->>'required_xp')::numeric is distinct from ceil(100*power(310::numeric,1.25)) then
    raise exception 'Incorrect history, reward count or XP';
  end if;
  reset role;

  if (select sum(approved_milli_percent) from skylon_competition.case_probability_drafts
      where case_code='fragments') is distinct from 100000::bigint then
    raise exception 'Fragments probabilities do not sum to 100%%';
  end if;
  if (select count(*) from skylon_competition.case_catalog where code in ('fragments','gift-box') and not opening_enabled) <> 2 then
    raise exception 'Expected both case openings to be disabled outside the test';
  end if;
  update skylon_competition.case_catalog set opening_enabled=true where code='fragments';
  set local role service_role;
  begin
    perform public.competition_open_case('fragments',operation);
    raise exception 'Incomplete case configuration accepted';
  exception when invalid_parameter_value then
    if sqlerrm <> 'Incomplete case configuration' then raise; end if;
  end;
  reset role;

  update skylon_competition.case_item_drafts
    set image_url='https://example.invalid/test-only.webp'
    where case_code='fragments' and item_code='fragment-epic';
  set local role service_role;
  prize := public.competition_open_case('fragments',operation);
  if (prize->>'balance_after')::bigint is distinct from 90
     or public.competition_open_case('fragments',operation) is distinct from prize then
    raise exception 'Incorrect case price or replay';
  end if;
  reset role;
  if (select gold from public.profiles where id=buyer) is distinct from 90::bigint
     or (select count(*) from skylon_competition.case_openings where owner_id=buyer) <> 1
     or (select count(*) from skylon_competition.inventory where owner_id=buyer and source='case') <> 1 then
    raise exception 'Case transaction duplicated the charge or reward';
  end if;

  perform set_config('request.jwt.claim.sub',outsider::text,true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',outsider)::text,true);
  set local role authenticated;
  if jsonb_array_length(public.competition_inventory()) <> 0
     or jsonb_array_length(public.competition_checkout_history()) <> 0 then
    raise exception 'Buyer data was visible to another account';
  end if;
  reset role;
end;
$$;

rollback;
\echo 'Competition staging checks passed; all test changes rolled back.'
