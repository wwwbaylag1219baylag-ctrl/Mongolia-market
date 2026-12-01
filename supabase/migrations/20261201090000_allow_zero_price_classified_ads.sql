create or replace function public.nexora_validate_classified_ad_package()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_config jsonb;
  v_package jsonb;
  v_expected_days integer;
  v_expected_amount integer;
begin
  -- Public ad posting remains available without registration.
  if auth.uid() is null then
    if new.owner_id is not null then
      raise exception 'Зар нийтлэгчийн бүртгэл шаардахгүй. owner_id хоосон байх ёстой.';
    end if;
  elsif new.owner_id is distinct from auth.uid() then
    raise exception 'Зарын эзэмшигчийн мэдээлэл буруу байна.';
  end if;

  select s.ad_package_config into v_config
  from public.nexora_settings s
  where s.id = 1;
  if not found then
    raise exception 'Зарын үнийн тохиргоо олдсонгүй.';
  end if;

  v_package := v_config -> new.package_type;
  if v_package is null or jsonb_typeof(v_package) <> 'object' then
    raise exception 'Сонгосон зарын багц идэвхгүй байна.';
  end if;

  v_expected_days := nullif(v_package ->> 'days', '')::integer;
  v_expected_amount := nullif(v_package ->> 'amount', '')::integer;
  if v_expected_days is null or v_expected_days < 1 or v_expected_days > 365
     or v_expected_amount is null or v_expected_amount < 0 then
    raise exception 'Зарын багцын үнэ эсвэл хугацааны тохиргоо буруу байна.';
  end if;

  if new.package_days is distinct from v_expected_days
     or new.package_amount is distinct from v_expected_amount then
    raise exception 'Зарын багцын үнэ эсвэл хугацаа админы одоогийн тохиргоотой таарахгүй байна.';
  end if;

  if new.status is distinct from
     (case when v_expected_amount = 0 then 'pending_review' else 'pending_payment' end) then
    raise exception 'Зарын төлөв багцын төлбөртэй тохирохгүй байна.';
  end if;

  new.expires_at := now() + make_interval(days => v_expected_days);
  return new;
end;
$function$;