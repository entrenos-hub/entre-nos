-- Entre Nós: rode este arquivo inteiro no Supabase (SQL Editor > New query > Run).
-- Antes de rodar, desligue a tradução automática do navegador nessa página.

-- 1) Perfis: quem é editora, colaboradora ou leitora
create table if not exists profiles (
  id uuid primary key references auth.users on delete cascade,
  nome text,
  papel text not null default 'pendente' check (papel in ('pendente','editora','colaboradora','leitora')),
  email text
);
alter table profiles enable row level security;

create or replace function meu_papel() returns text
language sql security definer set search_path = public stable
as $$ select papel from profiles where id = auth.uid() $$;

create policy "ver perfis" on profiles for select to authenticated
  using (id = auth.uid() or meu_papel() in ('editora','colaboradora','leitora'));
create policy "editoras gerenciam perfis" on profiles for all to authenticated
  using (meu_papel() = 'editora') with check (meu_papel() = 'editora');

create or replace function novo_usuario() returns trigger
language plpgsql security definer set search_path = public
as $$ begin
  insert into profiles (id, nome, email)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'nome',''), split_part(new.email, '@', 1)), new.email);
  return new;
end $$;
drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users
  for each row execute function novo_usuario();

-- 2) Dados do app (tarefas, encontros, eventos, ideias, equipe e marcas)
create table if not exists entries (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('task','meeting','event','idea','member','brand','card')),
  data jsonb not null default '{}',
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
alter table entries enable row level security;

-- marcas só para editoras; o resto, todas leem; editoras e colaboradoras escrevem
create policy "ler" on entries for select to authenticated
  using (meu_papel() in ('editora','colaboradora','leitora') and (kind <> 'brand' or meu_papel() = 'editora'));
create policy "criar" on entries for insert to authenticated
  with check (meu_papel() in ('editora','colaboradora') and (kind <> 'brand' or meu_papel() = 'editora'));
create policy "editar" on entries for update to authenticated
  using (meu_papel() in ('editora','colaboradora') and (kind <> 'brand' or meu_papel() = 'editora'))
  with check (meu_papel() in ('editora','colaboradora') and (kind <> 'brand' or meu_papel() = 'editora'));
create policy "apagar" on entries for delete to authenticated
  using (meu_papel() in ('editora','colaboradora') and (kind <> 'brand' or meu_papel() = 'editora'));

-- 3) Permissões de acesso (sem isso dá erro 42501) e atualização em tempo real
grant select, insert, update, delete on entries to authenticated;
grant select, insert, update, delete on profiles to authenticated;
alter publication supabase_realtime add table entries;

-- 4) Depois de criar o seu usuário em Authentication > Users, torne-se editora:
-- update profiles set papel = 'editora' where id = (select id from auth.users where email = 'nicoledagostim@gmail.com');
