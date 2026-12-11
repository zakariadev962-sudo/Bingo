-- غيّر YOUR_EMAIL إلى بريدك (بأحرف صغيرة) في كل المواضع
create table items(id bigint generated always as identity primary key, kind text not null, name text not null, free boolean default false, price text, img text, hidden boolean default false);
create table site(id int primary key, ann text);
alter table items enable row level security;
alter table site enable row level security;
create policy read_items on items for select using (not hidden or auth.jwt()->>'email'='YOUR_EMAIL');
create policy admin_items on items for all using (auth.jwt()->>'email'='YOUR_EMAIL') with check (auth.jwt()->>'email'='YOUR_EMAIL');
create policy read_site on site for select using (true);
create policy admin_site on site for all using (auth.jwt()->>'email'='YOUR_EMAIL') with check (auth.jwt()->>'email'='YOUR_EMAIL');
