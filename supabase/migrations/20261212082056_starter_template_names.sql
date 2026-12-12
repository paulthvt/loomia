-- Starter template names (#637): topic first, then what the message does,
-- so they read on their own and sort together ("Échantillons · réception"
-- rather than "Bien reçus ?"). Same signature and body as in
-- 20261208211553_message_templates; only the names change. Accounts already
-- seeded keep theirs: nothing is renamed. Additive: safe for the released
-- app. Grants survive `create or replace`.
create or replace function public.seed_message_templates(p_lang text) returns void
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
      ('Samples · offer', 'Échantillons · proposition',
       E'Hi {first_name}! I hope you\'re well 🙂 I was thinking of you and I\'d love to give you some essential oil samples to help with your physical and emotional niggles 😊 If you like, tell me your 3 main concerns (for example: digestion, sleep, stress, immunity, aches…) and I\'ll put together samples that suit you, with how to use them 🙂 I\'ll check in with you afterwards to see if they help.\n\n{my_first_name}',
       E'Coucou {first_name} ! J\'espère que tu vas bien 🙂 Je pensais à toi et j\'aimerais t\'offrir des échantillons d\'huiles essentielles pour t\'aider à accompagner tes bobos physiques et émotionnels 😊 Si tu le souhaites, je te laisse me partager tes 3 problématiques principales (par exemple : digestion, sommeil, stress, immunité, douleurs…) et je te prépare des échantillons adaptés avec le protocole d\'utilisation 🙂 Je viendrai ensuite prendre de tes nouvelles et voir si cela t\'aide avec tes problématiques.\n\n{my_first_name}',
       'First contact (offer)', 'Premier contact (proposition)'),
      ('Samples · did they arrive?', 'Échantillons · réception',
       E'Hi {first_name}, I hope you\'re well! Your samples went out a few days ago, so they should reach you soon. Let me know when you have them 😊',
       E'Coucou {first_name}, j\'espère que tu vas bien ! Tes échantillons sont partis il y a quelques jours, tu ne devrais pas tarder à les recevoir chez toi. Tiens-moi au courant quand tu les as entre les mains 😊',
       'Check they arrived', 'Confirmation de réception'),
      ('Samples · feedback', 'Échantillons · retour',
       E'Hi {first_name}, how are you? Have you had a chance to try the samples? If so, tell me how it went 😊',
       E'Coucou {first_name}, comment vas-tu ? As-tu eu l\'occasion de tester les échantillons ? Si c\'est le cas, raconte-moi ton expérience 😊',
       'Ask for feedback', 'Feedback'),
      ('Wellness check or workshop · offer', 'Bilan ou atelier · proposition',
       E'Hi {first_name}! What you tried with your samples is just the tip of the iceberg of what essential oils can do! If you\'d like to go further, I can do a wellness check just for you, or you could come to my next workshop. What sounds good?',
       E'Coucou {first_name} ! Ce que tu as expérimenté avec tes échantillons, ce n\'est que la partie émergée de l\'iceberg de tout ce qu\'on peut faire avec les huiles essentielles ! Si tu veux aller plus loin, je te propose un bilan bien-être rien que pour toi, ou de venir à mon prochain atelier. Qu\'est-ce qui te tente ?',
       'Offer a wellness check or a workshop', 'Proposition de bilan bien-être ou atelier'),
      ('Wellness check · invite', 'Bilan bien-être · invitation',
       E'Hi {first_name}! How are things at home? I\'d love to offer you a little wellness check, would you be interested? It\'s time we take together, where I bring you natural solutions with essential oils based on your needs and your family\'s. You fill in a short questionnaire, then we take 30 minutes on a video call so I can share it all with you. Let me know what time suits you 😊',
       E'Coucou {first_name} ! Comment ça va à la maison ? Je souhaitais t\'offrir un petit bilan bien-être, est-ce que ça t\'intéresserait ? Il s\'agit d\'un temps qu\'on prend ensemble, où je viens t\'apporter des solutions naturelles avec les huiles essentielles en fonction de tes problématiques et de celles de ta famille. Tu remplis un petit questionnaire, puis on prend 30 minutes en visio pour que je te partage tout ça. Dis-moi quel moment t\'arrange 😊',
       'Offer and book the wellness check', 'Proposer et caler le bilan'),
      ('Workshop · invite', 'Atelier · invitation',
       E'Hi {first_name}! I\'m running an essential oils workshop soon and I\'d love you to come. Shall I send you the details?',
       E'Coucou {first_name} ! J\'organise bientôt un atelier sur les huiles essentielles et ça me ferait plaisir que tu viennes. Je t\'envoie les infos ?',
       'Invite to a workshop', 'Inviter à un atelier'),
      ('Unboxing · book the call', 'Unboxing · caler l''appel',
       E'Hi {first_name}! Your order is on its way 🎉 Shall we book a quick call to open it together, so I can show you how to use your products? Let me know when suits you.',
       E'Coucou {first_name} ! Ta commande arrive bientôt 🎉 On se cale un petit appel pour l\'ouvrir ensemble et que je t\'explique comment utiliser tes produits ? Dis-moi quand ça t\'arrange.',
       'Book the unboxing call', 'Caler l''appel d''unboxing'),
      ('Wellness consultation · offer', 'Consultation bien-être · proposition',
       E'Hi {first_name}! Would you like to take a moment for your wellness consultation? We\'ll go over what you use and what could help.',
       E'Coucou {first_name} ! Ça te dirait qu\'on prenne un moment pour ta consultation bien-être ? On fait le point sur ce que tu utilises et ce qui pourrait t\'aider.',
       'Offer a wellness consultation', 'Proposer une consultation bien-être'),
      ('Mentoring · book the session', 'Mentorat · caler le point',
       E'Hi {first_name}! I hope all is well with you. Shall we book our mentoring session? Are you free this week? 😊',
       E'Coucou {first_name} ! J\'espère que tout va bien pour toi. On se cale notre point de mentorat ? Es-tu disponible dans la semaine ? 😊',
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
