-- EDU-SPARE Supabase Schema
-- Run this in the Supabase SQL Editor (Project > SQL Editor > New Query)

-- Enable UUID generation
create extension if not exists "pgcrypto";

-- =========================================
-- USERS / PROFILES
-- =========================================
-- We use Supabase Auth (auth.users) for credentials + password hashing.
-- This table stores role + profile info linked to that auth user.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('admin', 'teacher', 'student', 'guardian')),
  full_name text not null,
  student_id text unique, -- only for students
  school_class text,      -- e.g. "Class 9 - Section A"
  avatar_url text,
  bio text,
  status text not null default 'pending' check (status in ('pending', 'approved', 'suspended')),
  created_at timestamptz not null default now()
);

-- Guardian <-> Student linking (a guardian can view multiple students)
create table if not exists public.guardian_links (
  id uuid primary key default gen_random_uuid(),
  guardian_id uuid not null references public.profiles(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (guardian_id, student_id)
);

-- =========================================
-- ADMIN CONFIG (AI provider keys, system prompt)
-- =========================================
create table if not exists public.admin_config (
  id int primary key default 1,
  active_ai_provider text not null default 'groq' check (active_ai_provider in ('groq', 'gemini', 'custom')),
  ai_system_prompt text not null default 'You are a helpful, professional educational assistant for students, teachers, and guardians.',
  custom_endpoint_url text,
  updated_at timestamptz not null default now(),
  constraint single_row check (id = 1)
);
insert into public.admin_config (id) values (1) on conflict (id) do nothing;

-- NOTE: actual API keys (Groq, Gemini) are stored as Netlify environment
-- variables, NOT in the database, for security. The admin_config table only
-- stores which provider is currently active + the system prompt.

-- =========================================
-- ACADEMIC DATA
-- =========================================
create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.profiles(id) on delete cascade,
  class_name text not null,
  title text not null,
  description text,
  due_date date,
  created_at timestamptz not null default now()
);

create table if not exists public.grades (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  teacher_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null,
  score numeric,
  max_score numeric,
  note text,
  created_at timestamptz not null default now()
);

-- =========================================
-- AI PAPER SOLVER HISTORY
-- =========================================
create table if not exists public.paper_solves (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  question_text text not null,
  ai_response text,
  created_at timestamptz not null default now()
);

-- =========================================
-- WELLNESS CHECK-INS
-- =========================================
create table if not exists public.wellness_checkins (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  mood text not null, -- e.g. 'great' | 'okay' | 'stressed' | 'low'
  note text,
  visible_to_guardian boolean not null default true,
  created_at timestamptz not null default now()
);

-- =========================================
-- ROW LEVEL SECURITY
-- =========================================
alter table public.profiles enable row level security;
alter table public.guardian_links enable row level security;
alter table public.admin_config enable row level security;
alter table public.assignments enable row level security;
alter table public.grades enable row level security;
alter table public.paper_solves enable row level security;
alter table public.wellness_checkins enable row level security;

-- Helper: is the current user an admin?
create or replace function public.is_admin()
returns boolean as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin' and status = 'approved'
  );
$$ language sql security definer stable;

-- Profiles: users can read/update their own row; admins can read/update all
drop policy if exists "profiles_select_own_or_admin" on public.profiles;
create policy "profiles_select_own_or_admin" on public.profiles
  for select using (id = auth.uid() or public.is_admin());
drop policy if exists "profiles_update_own_or_admin" on public.profiles;
create policy "profiles_update_own_or_admin" on public.profiles
  for update using (id = auth.uid() or public.is_admin());
drop policy if exists "profiles_insert_self" on public.profiles;
create policy "profiles_insert_self" on public.profiles
  for insert with check (id = auth.uid());
drop policy if exists "profiles_admin_delete" on public.profiles;
create policy "profiles_admin_delete" on public.profiles
  for delete using (public.is_admin());

-- Guardian links: guardian sees their own links, admin sees all
drop policy if exists "guardian_links_select" on public.guardian_links;
create policy "guardian_links_select" on public.guardian_links
  for select using (guardian_id = auth.uid() or public.is_admin());
drop policy if exists "guardian_links_admin_write" on public.guardian_links;
create policy "guardian_links_admin_write" on public.guardian_links
  for all using (public.is_admin());

-- Admin config: only admins can read/write
drop policy if exists "admin_config_admin_only" on public.admin_config;
create policy "admin_config_admin_only" on public.admin_config
  for all using (public.is_admin());

-- Assignments: teacher who owns it + admin can write; students/guardians can read
drop policy if exists "assignments_select_all_authenticated" on public.assignments;
create policy "assignments_select_all_authenticated" on public.assignments
  for select using (auth.uid() is not null);
drop policy if exists "assignments_write_teacher_or_admin" on public.assignments;
create policy "assignments_write_teacher_or_admin" on public.assignments
  for all using (teacher_id = auth.uid() or public.is_admin());

-- Grades: student sees own, teacher who gave it can write, guardian sees linked student's
drop policy if exists "grades_select" on public.grades;
create policy "grades_select" on public.grades
  for select using (
    student_id = auth.uid()
    or teacher_id = auth.uid()
    or public.is_admin()
    or exists (select 1 from public.guardian_links gl where gl.student_id = grades.student_id and gl.guardian_id = auth.uid())
  );
drop policy if exists "grades_write_teacher_or_admin" on public.grades;
create policy "grades_write_teacher_or_admin" on public.grades
  for all using (teacher_id = auth.uid() or public.is_admin());

-- Paper solves: student sees only their own
drop policy if exists "paper_solves_own" on public.paper_solves;
create policy "paper_solves_own" on public.paper_solves
  for all using (student_id = auth.uid() or public.is_admin());

-- Wellness check-ins: student sees own; guardian sees linked student's IF visible_to_guardian
drop policy if exists "wellness_select" on public.wellness_checkins;
create policy "wellness_select" on public.wellness_checkins
  for select using (
    student_id = auth.uid()
    or public.is_admin()
    or (visible_to_guardian = true and exists (
      select 1 from public.guardian_links gl
      where gl.student_id = wellness_checkins.student_id and gl.guardian_id = auth.uid()
    ))
  );
drop policy if exists "wellness_write_own" on public.wellness_checkins;
create policy "wellness_write_own" on public.wellness_checkins
  for insert with check (student_id = auth.uid());
drop policy if exists "wellness_update_own" on public.wellness_checkins;
create policy "wellness_update_own" on public.wellness_checkins
  for update using (student_id = auth.uid());
