import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import '../../../core/constants/business_categories.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CategorySelectionWidget extends StatefulWidget {
  final String? selectedCategoryId;
  final Function(String) onCategorySelected;

  const CategorySelectionWidget({
    super.key,
    this.selectedCategoryId,
    required this.onCategorySelected,
  });

  @override
  State<CategorySelectionWidget> createState() =>
      _CategorySelectionWidgetState();
}

class _CategorySelectionWidgetState extends State<CategorySelectionWidget> {
  String? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.selectedCategoryId;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '¿Qué tipo de negocio ofreces?',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Selecciona la categoría que mejor describe tu negocio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral600),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: BusinessCategories.all.length,
            itemBuilder: (context, index) {
              final category = BusinessCategories.all[index];
              final isSelected = _selectedCategoryId == category.id;

              return _CategoryCard(
                category: category,
                isSelected: isSelected,
                isDark: isDark,
                onTap: () {
                  setState(() {
                    _selectedCategoryId = category.id;
                  });
                  widget.onCategorySelected(category.id);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final BusinessCategory category;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.category,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected
              ? CkColors.info400.withValues(alpha: 0.1)
              : (isDark ? CkBnk.bnk2 : CkColors.neutral0),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? CkColors.info400
                : (isDark ? CkColors.white10 : CkColors.neutral300),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: CkColors.info400.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon — the model ships an IconData, not a string emoji.
              Icon(
                category.icon,
                size: 32,
                color: isSelected
                    ? CkColors.info400
                    : (isDark ? CkColors.neutral0 : CkColors.black87),
              ),
              const SizedBox(height: 12),

              // Category Name
              Text(
                category.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? CkColors.info400
                      : (isDark ? CkColors.neutral0 : CkColors.black87),
                ),
              ),

              // Group tag
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (isDark ? CkColors.white10 : CkColors.neutral200),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  category.group,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 9,
                    color: CkColors.neutral600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              // Checkmark if selected
              if (isSelected) ...[
                const SizedBox(height: 8),
                const Icon(
                  HugeIcons.strokeRoundedCheckmarkCircle01,
                  color: CkColors.info400,
                  size: 20,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
