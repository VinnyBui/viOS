import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/finance_month.dart';

/// Each category keeps one tile colour on every finance screen. Expenses
/// take the tile blues in order; bills, savings and debt take their
/// group's colour from the budget donut; income is teal.
class CategoryColors {
  CategoryColors(List<Category> categories)
    : _byId = {
        for (final (i, c)
            in categories.where((c) => c.group == BudgetGroup.expenses).indexed)
          c.id: NightColors.tiles[i % NightColors.tiles.length],
        for (final c in categories)
          if (c.group != BudgetGroup.expenses) c.id: groupColor(c.group),
      };

  final Map<String, Color> _byId;

  Color of(Category c) => _byId[c.id] ?? NightColors.rule;
}

/// A budget bar: grey until half is gone, then a warning step at 50% and 75%,
/// and seal red once it's over.
Color spendColor(int spent, int budget) {
  if (spent > budget) return AppColors.seal;
  if (budget == 0) return AppColors.inkSoft;
  final share = spent / budget;
  if (share >= 0.75) return ChartColors.bills;
  if (share >= 0.5) return AppColors.caution;
  return AppColors.inkSoft;
}

/// A group's tile colour: the same as its slice of the budget donut, so a
/// bill looks like a bill on every screen.
Color groupColor(BudgetGroup group) => switch (group) {
  BudgetGroup.income => NightColors.incomeTile,
  BudgetGroup.savings => ChartColors.savings,
  BudgetGroup.bills => ChartColors.bills,
  BudgetGroup.expenses => ChartColors.expenses,
  BudgetGroup.debt => ChartColors.debt,
};

IconData categoryIcon(CategoryIcon icon) => switch (icon) {
  CategoryIcon.charging => Icons.bolt,
  CategoryIcon.food => Icons.ramen_dining_outlined,
  CategoryIcon.care => Icons.water_drop_outlined,
  CategoryIcon.shopping => Icons.shopping_bag_outlined,
  // Not more_horiz: three dots read as a menu button.
  CategoryIcon.misc => Icons.category_outlined,
  CategoryIcon.groceries => Icons.local_grocery_store_outlined,
  CategoryIcon.transport => Icons.directions_car_outlined,
  CategoryIcon.home => Icons.home_outlined,
  CategoryIcon.health => Icons.medical_services_outlined,
  CategoryIcon.fun => Icons.movie_outlined,
  CategoryIcon.pay => Icons.arrow_upward,
  CategoryIcon.savings => Icons.savings_outlined,
  CategoryIcon.bill => Icons.receipt_long_outlined,
  CategoryIcon.loan => Icons.credit_card_outlined,
};

/// Each icon's name in the picker.
String categoryIconLabel(CategoryIcon icon) => switch (icon) {
  CategoryIcon.charging => 'Charging',
  CategoryIcon.food => 'Food',
  CategoryIcon.care => 'Personal care',
  CategoryIcon.shopping => 'Shopping',
  CategoryIcon.misc => 'Other',
  CategoryIcon.groceries => 'Groceries',
  CategoryIcon.transport => 'Transport',
  CategoryIcon.home => 'Home',
  CategoryIcon.health => 'Health',
  CategoryIcon.fun => 'Fun',
  CategoryIcon.pay => 'Pay',
  CategoryIcon.savings => 'Savings',
  CategoryIcon.bill => 'Bill',
  CategoryIcon.loan => 'Loan',
};

/// A category's coloured square with its icon. Decorative: the name next
/// to it is what screen readers hear.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.color,
    required this.icon,
    required this.iconColor,
    required this.size,
    this.radius = 12,
    this.outlined = false,
  });

  final Color color, iconColor;
  final IconData icon;
  final double size, radius;

  /// Drawn as a ring in [color] with a matching icon: something planned
  /// that hasn't happened yet.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: outlined ? null : color,
          border: outlined ? Border.all(color: color, width: 1.5) : null,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Icon(
          icon,
          size: size * 0.55,
          color: outlined ? color : iconColor,
        ),
      ),
    );
  }
}
