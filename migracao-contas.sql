alter table profiles add column if not exists email text;
update profiles p set email = u.email from auth.users u where u.id = p.id and p.email is null;
alter table profiles drop constraint if exists profiles_papel_check;
alter table profiles add constraint profiles_papel_check check (papel in ('pendente','editora','colaboradora','leitora'));
alter table profiles alter column papel set default 'pendente';

create or replace function novo_usuario() returns trigger
language plpgsql security definer set search_path = public
as $$ begin
  insert into profiles (id, nome, email)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'nome',''), split_part(new.email, '@', 1)), new.email);
  return new;
end $$;

drop policy if exists "ver perfis" on profiles;
create policy "ver perfis" on profiles for select to authenticated
  using (id = auth.uid() or meu_papel() in ('editora','colaboradora','leitora'));

drop policy if exists "ler" on entries;
create policy "ler" on entries for select to authenticated
  using (meu_papel() in ('editora','colaboradora','leitora') and (kind <> 'brand' or meu_papel() = 'editora'));

-- Fluxo (quadro de tarefas): novo tipo de registro
alter table entries drop constraint if exists entries_kind_check;
alter table entries add constraint entries_kind_check check (kind in ('task','meeting','event','idea','member','brand','card'));
