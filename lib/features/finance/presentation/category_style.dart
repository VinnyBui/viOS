import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/finance_month.dart';

/// Each category keeps one tile colour on every finance screen. Expenses
/// take the glow colours in order; income is teal; everything else that
/// goes out (bills, savings, debt) shares the quiet lavender.
class CategoryColors {
  CategoryColors(List<Category> categories)
    : _byId = {
        for (final (i, c)
            in categories.where((c) => c.group == BudgetGroup.expenses).indexed)
          c.id: NightColors.tiles[i % NightColors.tiles.length],
        for (final c in categories)
          if (c.group == BudgetGroup.income)
            c.id: NightColors.incomeTile
          else if (c.group != BudgetGroup.expenses)
            c.id: AppColors.outline,
      };

  final Map<String, Color> _byId;

  Color of(Category c) => _byId[c.id] ?? NightColors.rule;
}

IconData categoryIcon(CategoryIcon icon) => switch (icon) {
  CategoryIcon.charging => Icons.bolt,
  CategoryIcon.food => Icons.ramen_dining_outlined,
  CategoryIcon.care => Icons.water_drop_outlined,
  CategoryIcon.shopping => Icons.shopping_bag_outlined,
  CategoryIcon.misc => Icons.more_horiz,
  CategoryIcon.pay => Icons.arrow_upward,
  CategoryIcon.savings => Icons.savings_outlined,
  CategoryIcon.bill => Icons.receipt_long_outlined,
  CategoryIcon.loan => Icons.credit_card_outlined,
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
  });

  final Color color, iconColor;
  final IconData icon;
  final double size, radius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Icon(icon, size: size * 0.55, color: iconColor),
      ),
    );
  }
}
