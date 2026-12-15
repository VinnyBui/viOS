import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';

/// A slice of the real library (assets/fitness/exercises.json), covering
/// every group and the examples the spec uses. "Mixed Grip Chin" is the
/// upstream entry for a wrongly tagged exercise (middle back, not lats); the
/// bundled asset leaves it out because its equipment is "other".
final fakeCatalog = ExerciseCatalog.fromJson(_json);

/// Use in `overrides:` so screens get [fakeCatalog] at once.
final fakeCatalogOverride = exerciseCatalogProvider.overrideWithValue(
  AsyncData(fakeCatalog),
);

const _json = r'''
[
{"id":"Ab_Crunch_Machine","name":"Ab Crunch Machine","primary":["abdominals"],"secondary":[],"equipment":"machine"},
{"id":"Barbell_Bench_Press_-_Medium_Grip","name":"Barbell Bench Press - Medium Grip","primary":["chest"],"secondary":["shoulders","triceps"],"equipment":"barbell","part":"mid chest"},
{"id":"Barbell_Curl","name":"Barbell Curl","primary":["biceps"],"secondary":["forearms"],"equipment":"barbell"},
{"id":"Barbell_Deadlift","name":"Barbell Deadlift","primary":["lower back"],"secondary":["calves","forearms","glutes","hamstrings","lats","middle back","quadriceps","traps"],"equipment":"barbell"},
{"id":"Barbell_Hip_Thrust","name":"Barbell Hip Thrust","primary":["glutes"],"secondary":["calves","hamstrings"],"equipment":"barbell"},
{"id":"Barbell_Shrug","name":"Barbell Shrug","primary":["traps"],"secondary":[],"equipment":"barbell"},
{"id":"Barbell_Squat","name":"Barbell Squat","primary":["quadriceps"],"secondary":["calves","glutes","hamstrings","lower back"],"equipment":"barbell"},
{"id":"Chin-Up","name":"Chin-Up","primary":["lats"],"secondary":["biceps","forearms","middle back"],"equipment":"body only"},
{"id":"Close-Grip_Front_Lat_Pulldown","name":"Close-Grip Front Lat Pulldown","primary":["lats"],"secondary":["biceps","middle back","shoulders"],"equipment":"cable"},
{"id":"Dumbbell_Flyes","name":"Dumbbell Flyes","primary":["chest"],"secondary":[],"equipment":"dumbbell","part":"mid chest"},
{"id":"EZ-Bar_Curl","name":"EZ-Bar Curl","primary":["biceps"],"secondary":[],"equipment":"e-z curl bar"},
{"id":"Hammer_Curls","name":"Hammer Curls","primary":["biceps"],"secondary":[],"equipment":"dumbbell"},
{"id":"Hanging_Leg_Raise","name":"Hanging Leg Raise","primary":["abdominals"],"secondary":[],"equipment":"body only"},
{"id":"Incline_Dumbbell_Press","name":"Incline Dumbbell Press","primary":["chest"],"secondary":["shoulders","triceps"],"equipment":"dumbbell","part":"upper chest"},
{"id":"Leg_Press","name":"Leg Press","primary":["quadriceps"],"secondary":["calves","glutes","hamstrings"],"equipment":"machine"},
{"id":"Lying_Leg_Curls","name":"Lying Leg Curls","primary":["hamstrings"],"secondary":[],"equipment":"machine"},
{"id":"One_Arm_Lat_Pulldown","name":"One Arm Lat Pulldown","primary":["lats"],"secondary":["biceps","middle back"],"equipment":"cable"},
{"id":"One-Arm_Dumbbell_Row","name":"One-Arm Dumbbell Row","primary":["middle back"],"secondary":["biceps","lats","shoulders"],"equipment":"dumbbell"},
{"id":"Palms-Up_Barbell_Wrist_Curl_Over_A_Bench","name":"Palms-Up Barbell Wrist Curl Over A Bench","primary":["forearms"],"secondary":[],"equipment":"barbell"},
{"id":"Reverse_Flyes","name":"Reverse Flyes","primary":["shoulders"],"secondary":[],"equipment":"dumbbell","part":"rear delts"},
{"id":"Romanian_Deadlift","name":"Romanian Deadlift","primary":["hamstrings"],"secondary":["calves","glutes","lower back"],"equipment":"barbell"},
{"id":"Seated_Cable_Rows","name":"Seated Cable Rows","primary":["middle back"],"secondary":["biceps","lats","shoulders"],"equipment":"cable"},
{"id":"Side_Lateral_Raise","name":"Side Lateral Raise","primary":["shoulders"],"secondary":[],"equipment":"dumbbell","part":"side delts"},
{"id":"Standing_Calf_Raises","name":"Standing Calf Raises","primary":["calves"],"secondary":[],"equipment":"machine"},
{"id":"Standing_Military_Press","name":"Standing Military Press","primary":["shoulders"],"secondary":["triceps"],"equipment":"barbell","part":"front delts"},
{"id":"Thigh_Abductor","name":"Thigh Abductor","primary":["abductors"],"secondary":["glutes"],"equipment":"machine"},
{"id":"Thigh_Adductor","name":"Thigh Adductor","primary":["adductors"],"secondary":["glutes","hamstrings"],"equipment":"machine"},
{"id":"Triceps_Pushdown","name":"Triceps Pushdown","primary":["triceps"],"secondary":[],"equipment":"cable"},
{"id":"Triceps_Pushdown_-_Rope_Attachment","name":"Triceps Pushdown - Rope Attachment","primary":["triceps"],"secondary":[],"equipment":"cable"},
{"id":"Wide-Grip_Lat_Pulldown","name":"Wide-Grip Lat Pulldown","primary":["lats"],"secondary":["biceps","middle back","shoulders"],"equipment":"cable"},
{"id":"Wide-Grip_Pulldown_Behind_The_Neck","name":"Wide-Grip Pulldown Behind The Neck","primary":["lats"],"secondary":["biceps","middle back","shoulders"],"equipment":"cable"},
{"id":"Mixed_Grip_Chin","name":"Mixed Grip Chin","primary":["middle back"],"secondary":["biceps","lats"],"equipment":"other"}
]
''';
