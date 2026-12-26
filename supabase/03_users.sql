create or replace function public.activate_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.members (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

revoke execute on function public.activate_new_user() from public, anon, authenticated;

drop trigger if exists activate_new_user on auth.users;

create trigger activate_new_user
after insert on auth.users
for each row execute function public.activate_new_user();

insert into public.members (user_id)
select id from auth.users
on conflict do nothing;

select u.email, m.user_id is not null as active
from auth.users u
left join public.members m on m.user_id = u.id
order by u.created_at;
