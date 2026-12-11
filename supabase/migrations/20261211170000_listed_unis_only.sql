-- Sign-ups, endorsements and Discord checks accept only schools on the U.S. list (`uni_domains`).
-- Before this, an address on any .edu domain was accepted even when the school was not on the list, with the
-- bare domain as its name. Some .edu domains belong to schools outside the U.S. or to high schools, so those
-- got in. Now an address resolves only when its domain, or a parent of it, is on the list (aliases included).
-- Existing sign-ups are not touched. To let a missing U.S. college in, add its domain to `uni_domains`.
create or replace function public.lookup_uni(p_email text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare d text; l text[]; n int; s text; nm text; al text;
begin
  d := lower(split_part(trim(p_email), '@', 2));
  if d !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' then return null; end if;
  if is_test_dom(d) and split_part(trim(p_email), '@', 1) !~ '^(0|[1-9][0-9]{0,2})$' then return null; end if;
  l := string_to_array(d, '.'); n := array_length(l, 1);
  for i in 1..n-1 loop
    s := array_to_string(l[i:n], '.');
    select name, alias_of into nm, al from uni_domains where domain = s;
    if found then
      if al is not null then select domain, name into s, nm from uni_domains where domain = al; end if;
      return jsonb_build_object('dom', s, 'name', nm);
    end if;
  end loop;
  return null;
end $$;
