-- Reset the demo. Run by hand in the Supabase SQL editor.
--
-- Puts the 5 sample sites and their gate checks back to the starting state in
-- seed.sql and clears the audit log. Users and profiles are not touched.
-- Site and check ids are kept, so links to them still work.
-- Keep the values below in step with seed.sql. CI checks that they match.

begin;

-- Clear the log first: a site with history cannot be changed back otherwise.
delete from public.audit_log;

insert into public.sites (name, area, homes, stage) values
  ('Orchard Rise',   'Northfield', 64,  'land'),
  ('Mill Lane',      'Easton',     28,  'land'),
  ('Kestrel Fields', 'Westbrook',  112, 'planning'),
  ('Station Yard',   'Southgate',  45,  'technical'),
  ('Bramble Way',    'Ashby Vale', 80,  'build')
on conflict (name) do update
set area = excluded.area,
    homes = excluded.homes,
    stage = excluded.stage;

create temporary table demo_checks (
  site_name text not null,
  stage public.site_stage not null,
  label text not null,
  done boolean not null
) on commit drop;

insert into demo_checks (site_name, stage, label, done) values
  ('Orchard Rise',   'land',      'Land title checked',             true),
  ('Orchard Rise',   'land',      'Option agreement signed',        false),
  ('Orchard Rise',   'land',      'Site visit completed',           false),
  ('Orchard Rise',   'planning',  'Outline consent granted',        false),
  ('Orchard Rise',   'planning',  'Section 106 terms agreed',       false),
  ('Orchard Rise',   'planning',  'Ground investigation received',  false),
  ('Orchard Rise',   'planning',  'Appraisal refreshed',            false),
  ('Orchard Rise',   'technical', 'Drainage design approved',       false),
  ('Orchard Rise',   'technical', 'Highways agreement in place',    false),
  ('Orchard Rise',   'technical', 'Build contract signed',          false),

  ('Mill Lane',      'land',      'Land title checked',             true),
  ('Mill Lane',      'land',      'Option agreement signed',        true),
  ('Mill Lane',      'land',      'Site visit completed',           true),
  ('Mill Lane',      'planning',  'Outline consent granted',        false),
  ('Mill Lane',      'planning',  'Section 106 terms agreed',       false),
  ('Mill Lane',      'planning',  'Ground investigation received',  false),
  ('Mill Lane',      'planning',  'Appraisal refreshed',            false),
  ('Mill Lane',      'technical', 'Drainage design approved',       false),
  ('Mill Lane',      'technical', 'Highways agreement in place',    false),
  ('Mill Lane',      'technical', 'Build contract signed',          false),

  ('Kestrel Fields', 'land',      'Land title checked',             true),
  ('Kestrel Fields', 'land',      'Option agreement signed',        true),
  ('Kestrel Fields', 'land',      'Site visit completed',           true),
  ('Kestrel Fields', 'planning',  'Outline consent granted',        true),
  ('Kestrel Fields', 'planning',  'Section 106 terms agreed',       true),
  ('Kestrel Fields', 'planning',  'Ground investigation received',  false),
  ('Kestrel Fields', 'planning',  'Appraisal refreshed',            false),
  ('Kestrel Fields', 'technical', 'Drainage design approved',       false),
  ('Kestrel Fields', 'technical', 'Highways agreement in place',    false),
  ('Kestrel Fields', 'technical', 'Build contract signed',          false),

  ('Station Yard',   'land',      'Land title checked',             true),
  ('Station Yard',   'land',      'Option agreement signed',        true),
  ('Station Yard',   'land',      'Site visit completed',           true),
  ('Station Yard',   'planning',  'Outline consent granted',        true),
  ('Station Yard',   'planning',  'Section 106 terms agreed',       true),
  ('Station Yard',   'planning',  'Ground investigation received',  true),
  ('Station Yard',   'planning',  'Appraisal refreshed',            true),
  ('Station Yard',   'technical', 'Drainage design approved',       true),
  ('Station Yard',   'technical', 'Highways agreement in place',    false),
  ('Station Yard',   'technical', 'Build contract signed',          false),

  ('Bramble Way',    'land',      'Land title checked',             true),
  ('Bramble Way',    'land',      'Option agreement signed',        true),
  ('Bramble Way',    'land',      'Site visit completed',           true),
  ('Bramble Way',    'planning',  'Outline consent granted',        true),
  ('Bramble Way',    'planning',  'Section 106 terms agreed',       true),
  ('Bramble Way',    'planning',  'Ground investigation received',  true),
  ('Bramble Way',    'planning',  'Appraisal refreshed',            true),
  ('Bramble Way',    'technical', 'Drainage design approved',       true),
  ('Bramble Way',    'technical', 'Highways agreement in place',    true),
  ('Bramble Way',    'technical', 'Build contract signed',          true);

-- Remove checks on the sample sites that are not in the starting state.
delete from public.gate_checks g
using public.sites s
where s.id = g.site_id
  and s.name in (select site_name from demo_checks)
  and not exists (
    select 1 from demo_checks d
    where d.site_name = s.name and d.stage = g.stage and d.label = g.label
  );

-- Put back every starting check, adding any that were removed.
insert into public.gate_checks (site_id, stage, label, done, done_by, done_at)
select s.id, d.stage, d.label, d.done, null, case when d.done then now() end
from demo_checks d
join public.sites s on s.name = d.site_name
on conflict (site_id, stage, label) do update
set done = excluded.done,
    done_by = null,
    done_at = excluded.done_at;

commit;
