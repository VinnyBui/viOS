-- Workouts take turns in ten colours instead of six. Names that already have
-- a colour keep it; new names get slots 6 to 9 once the first six are used.

alter table public.fitness_workout_colours
  drop constraint fitness_workout_colours_palette_index_check;

alter table public.fitness_workout_colours
  add constraint fitness_workout_colours_palette_index_check
  check (palette_index between 0 and 9);
