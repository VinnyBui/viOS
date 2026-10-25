import 'finance_month.dart';

/// One category as the plan has it for a month.
class PlanCategory {
  const PlanCategory({
    this.id,
    required this.group,
    required this.name,
    required this.icon,
    required this.amountCents,
    this.dueDay,
    this.removed = false,
  });

  /// Null until a new category is saved.
  final String? id;
  final BudgetGroup group;
  final String name;
  final CategoryIcon icon;
  final int amountCents;

  /// Day of the month a bill or debt payment is due.
  final int? dueDay;

  /// Leaves the plan from this month on. Only categories that already
  /// exist are kept around removed, so the save can say so.
  final bool removed;

  static const maxNameLength = 40;

  PlanCategory copyWith({
    String? name,
    CategoryIcon? icon,
    int? amountCents,
    int? Function()? dueDay,
    bool? removed,
  }) => PlanCategory(
    id: id,
    group: group,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    amountCents: amountCents ?? this.amountCents,
    dueDay: dueDay == null ? this.dueDay : dueDay(),
    removed: removed ?? this.removed,
  );
}

/// The month's plan: what comes in, and the job each dollar has.
class BudgetPlan {
  BudgetPlan({
    required DateTime month,
    required this.categories,
    DateTime? firstMonth,
  }) : month = DateTime(month.year, month.month),
       firstMonth = firstMonth == null
           ? null
           : DateTime(firstMonth.year, firstMonth.month);

  /// The first day of the month the plan applies from.
  final DateTime month;

  /// The earliest month any budget was saved for; null before the first
  /// save. Nothing earlier has a plan to look at.
  final DateTime? firstMonth;

  /// In each group's order, removed ones included.
  final List<PlanCategory> categories;

  /// The groups money goes out to, in the sheet's order.
  static const outGroups = [
    BudgetGroup.savings,
    BudgetGroup.bills,
    BudgetGroup.expenses,
    BudgetGroup.debt,
  ];

  List<PlanCategory> inGroup(BudgetGroup group) =>
      categories.where((c) => c.group == group && !c.removed).toList();

  int groupCents(BudgetGroup group) =>
      inGroup(group).fold(0, (s, c) => s + c.amountCents);

  int get incomeCents => groupCents(BudgetGroup.income);

  int get plannedCents => outGroups.fold(0, (s, g) => s + groupCents(g));

  /// Negative when more is planned than comes in.
  int get leftToAssignCents => incomeCents - plannedCents;

  bool get isEmpty => categories.every((c) => c.removed);
}

/// Category names match whatever their case: 'ApPlE' is 'Apple'. The save
/// matches the same way (lower(btrim(name))).
bool sameName(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// What one save sends for a category.
class PlanEdit {
  const PlanEdit({
    required this.category,
    required this.sortOrder,
    required this.detailsChanged,
    required this.budgetChanged,
  });

  final PlanCategory category;
  final int sortOrder;

  /// Name or order changed.
  final bool detailsChanged;

  /// Amount, due day or removed changed.
  final bool budgetChanged;
}

/// The categories [draft] changes compared with [saved], in draft order.
/// A category that was added and removed again before saving is dropped.
List<PlanEdit> planEdits(BudgetPlan saved, BudgetPlan draft) {
  final before = {
    for (final group in BudgetGroup.values)
      for (final (i, c)
          in saved.categories.where((c) => c.group == group).indexed)
        c.id: (category: c, sort: i + 1),
  };
  final edits = <PlanEdit>[];
  for (final group in BudgetGroup.values) {
    final inGroup = draft.categories.where((c) => c.group == group);
    for (final (i, c) in inGroup.indexed) {
      final sort = i + 1;
      final old = before[c.id];
      if (c.id == null || old == null) {
        if (c.removed) continue;
        edits.add(
          PlanEdit(
            category: c,
            sortOrder: sort,
            detailsChanged: true,
            budgetChanged: true,
          ),
        );
        continue;
      }
      final o = old.category;
      final details = o.name != c.name || o.icon != c.icon || old.sort != sort;
      final budget =
          o.amountCents != c.amountCents ||
          o.dueDay != c.dueDay ||
          o.removed != c.removed;
      if (details || budget) {
        edits.add(
          PlanEdit(
            category: c,
            sortOrder: sort,
            detailsChanged: details,
            budgetChanged: budget,
          ),
        );
      }
    }
  }
  return edits;
}
