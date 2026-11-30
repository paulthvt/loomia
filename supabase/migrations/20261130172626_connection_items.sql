-- Connections (#574): goals and tasks become things a connection shares.
-- Alone in its migration: a new enum value can't be used in the
-- transaction that adds it.
alter type public.share_item add value if not exists 'goals';
alter type public.share_item add value if not exists 'tasks';
