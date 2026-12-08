-- Message templates (#628): a name and a plain-text body per user, with
-- {first_name}, {full_name} and {my_first_name} filled in by the app. A
-- workflow step may point to one; deleting the template only clears that.
-- Additive: safe for the released app, which never reads these.

create table public.message_template (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid()
    references auth.users on delete cascade,
  name text not null check (length(trim(name)) > 0),
  body text not null check (length(trim(body)) > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, owner_id)
);

create trigger message_template_set_updated_at
  before update on public.message_template
  for each row execute function public.set_updated_at();

alter table public.message_template enable row level security;

create policy message_template_select_own on public.message_template
  for select to authenticated using (owner_id = (select auth.uid()));
create policy message_template_insert_own on public.message_template
  for insert to authenticated with check (owner_id = (select auth.uid()));
create policy message_template_update_own on public.message_template
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
create policy message_template_delete_own on public.message_template
  for delete to authenticated using (owner_id = (select auth.uid()));

revoke all on public.message_template from anon, authenticated;
grant select, insert, delete on public.message_template to authenticated;
grant update (name, body) on public.message_template to authenticated;

-- The composite key keeps a step on its owner's templates; a delete clears
-- only the template column, the step's owner stays.
alter table public.workflow_step
  add column message_template_id uuid,
  add foreign key (message_template_id, owner_id)
    references public.message_template (id, owner_id)
    on delete set null (message_template_id);

create index workflow_step_message_template_id_owner_id_idx
  on public.workflow_step (message_template_id, owner_id);

-- Seeded once per account, ever, like workflow_seeded.
create table public.message_template_seeded (
  owner_id uuid primary key default auth.uid()
    references auth.users on delete cascade
);

alter table public.message_template_seeded enable row level security;

create policy message_template_seeded_select_own
  on public.message_template_seeded
  for select to authenticated using (owner_id = (select auth.uid()));
create policy message_template_seeded_insert_own
  on public.message_template_seeded
  for insert to authenticated with check (owner_id = (select auth.uid()));

revoke all on public.message_template_seeded from anon, authenticated;
grant select, insert on public.message_template_seeded to authenticated;

-- The starter templates in p_lang, each linked to the caller's steps that
-- still carry its default label (English or French) and no template yet.
-- New accounts and those seeded before #628 take the same path. The app
-- calls it after seed_workflows.
create function public.seed_message_templates(p_lang text) returns void
language plpgsql security invoker set search_path = '' as $$
declare
  fr constant boolean := p_lang = 'fr';
  t record;
  new_id uuid;
begin
  perform pg_advisory_xact_lock(hashtext('message_template:' || (select auth.uid())::text));
  if exists (
    select 1 from public.message_template_seeded
    where owner_id = (select auth.uid())
  ) then
    return;
  end if;

  for t in
    select * from (values
      ('Samples offer', 'Proposer des échantillons',
       E'Hi {first_name}! I was thinking of you: I have a few samples that might help. Would you like me to send you some? 😊\n\n{my_first_name}',
       E'Coucou {first_name} ! Je pensais à toi : j\'ai quelques échantillons qui pourraient t\'aider. Ça te dit que je t\'en envoie ? 😊\n\n{my_first_name}',
       'First contact (offer)', 'Premier contact (proposition)'),
      ('Did they arrive?', 'Bien reçus ?',
       E'Hi {first_name}! Did your samples arrive safely? 😊',
       E'Coucou {first_name} ! Tes échantillons sont bien arrivés ? 😊',
       'Check they arrived', 'Confirmation de réception'),
      ('Samples feedback', 'Retour sur les échantillons',
       E'Hi {first_name}! Did you get to try the samples? I\'d love to hear what you thought 😊',
       E'Coucou {first_name} ! Alors, tu as pu tester les échantillons ? J\'ai hâte de savoir ce que tu en as pensé 😊',
       'Ask for feedback', 'Feedback'),
      ('Wellness check or workshop', 'Bilan ou atelier',
       E'Hi {first_name}! If you\'d like to go further, I can do a wellness check just for you, or you could come to one of my workshops. What sounds good?',
       E'Coucou {first_name} ! Si tu veux aller plus loin, je te propose un bilan bien-être rien que pour toi, ou de venir à un de mes ateliers. Qu\'est-ce qui te tente ?',
       'Offer a wellness check or a workshop', 'Proposition de bilan bien-être ou atelier'),
      ('Wellness check invite', 'Invitation au bilan',
       E'Hi {first_name}! How about we book a wellness check? We\'ll look at what you need together. Let me know what time suits you 😊',
       E'Coucou {first_name} ! Ça te dirait qu\'on se cale un bilan bien-être ? On regarde ensemble ce dont tu as besoin. Dis-moi quel moment t\'arrange 😊',
       'Offer and book the wellness check', 'Proposer et caler le bilan'),
      ('Workshop invite', 'Invitation à l''atelier',
       E'Hi {first_name}! I\'m running a workshop soon and I\'d love you to come. Shall I send you the details?',
       E'Coucou {first_name} ! J\'organise bientôt un atelier et ça me ferait plaisir que tu viennes. Je t\'envoie les infos ?',
       'Invite to a workshop', 'Inviter à un atelier'),
      ('Unboxing call', 'Appel d''unboxing',
       E'Hi {first_name}! Your order is on its way 🎉 Shall we book a quick call to open it together? Let me know when suits you.',
       E'Coucou {first_name} ! Ta commande arrive bientôt 🎉 On se cale un petit appel pour l\'ouvrir ensemble ? Dis-moi quand ça t\'arrange.',
       'Book the unboxing call', 'Caler l''appel d''unboxing'),
      ('Wellness consultation', 'Consultation bien-être',
       E'Hi {first_name}! Would you like to take a moment for a wellness consultation? We\'ll go over what you use and what could help.',
       E'Coucou {first_name} ! Ça te dirait qu\'on prenne un moment pour une consultation bien-être ? On fait le point sur ce que tu utilises et ce qui pourrait t\'aider.',
       'Offer a wellness consultation', 'Proposer une consultation bien-être'),
      ('Mentoring', 'Mentorat',
       E'Hi {first_name}! Shall we book our mentoring session? Let me know what time suits you 😊',
       E'Coucou {first_name} ! On se cale notre point de mentorat ? Dis-moi quel moment t\'arrange 😊',
       'Plan the mentoring', 'Planifier le mentorat')
    ) as v(name_en, name_fr, body_en, body_fr, label_en, label_fr)
  loop
    insert into public.message_template (name, body)
      values (case when fr then t.name_fr else t.name_en end,
              case when fr then t.body_fr else t.body_en end)
      returning id into new_id;
    update public.workflow_step
      set message_template_id = new_id
      where owner_id = (select auth.uid())
        and message_template_id is null
        and label in (t.label_en, t.label_fr);
  end loop;

  insert into public.message_template_seeded default values;
end;
$$;

revoke execute on function public.seed_message_templates(text) from public, anon;
grant execute on function public.seed_message_templates(text) to authenticated;
