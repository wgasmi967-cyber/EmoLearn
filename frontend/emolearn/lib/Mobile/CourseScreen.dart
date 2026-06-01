import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/course_category.dart';
import 'Component/Component.dart';
import 'Course/AllCoursesScreen.dart';
import 'Course/ClassroomScreen.dart';
import 'Course/FavoriteCoursesScreen.dart';
import 'Course/NewCoursesScreen.dart';
import 'Course/PopularCoursesScreen.dart';
import 'Pages/UploadCourse.dart';

class CourseScreen extends StatefulWidget {
  const CourseScreen({super.key});

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  int _selectedIndex = 0;
  CourseCategory? _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  Widget _activeTab() {
    switch (_selectedIndex) {
      case 0:
        return AllCoursesScreen(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
        );
      case 1:
        return FavoriteCoursesScreen(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
        );
      case 2:
        return ClassroomScreen(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
        );
      case 3:
        return NewCoursesScreen(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
        );
      case 4:
        return PopularCoursesScreen(
          searchQuery: _searchQuery,
          selectedCategory: _selectedCategory,
        );
      default:
        return const SizedBox();
    }
  }

  void _toggleCategory(CourseCategory category) {
    setState(() {
      _selectedCategory = _selectedCategory == category ? null : category;
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    final tabs = <String>[
      languageProvider.translate('all'),
      languageProvider.translate('favorite'),
      languageProvider.translate('classroom'),
      languageProvider.translate('new'),
      languageProvider.translate('popular'),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          languageProvider.translate('courses'),
          style: const TextStyle(
            color: Color(0xFF141B34),
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const UploadCourse()),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(right: 16, top: 10, bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: appColors.accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: appColors.accentColor.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.upload_outlined,
                    color: appColors.accentColor,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    languageProvider.translate('upload'),
                    style: TextStyle(
                      color: appColors.accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SearchBar(
                      languageProvider: languageProvider,
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() => _searchQuery = value);
                      },
                    ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Browse by category',
                                style: TextStyle(
                                  color: Color(0xFF141B34),
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Tap a category to filter all course tabs. Tap again to clear.',
                                style: TextStyle(
                                  color: Color(0xFF667085),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedCategory != null)
                          TextButton(
                            onPressed: () {
                              setState(() => _selectedCategory = null);
                            },
                            child: const Text(
                              'Clear',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 136,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kCourseCategories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final category = kCourseCategories[index];
                          return _CourseCategoryCard(
                            category: category,
                            selected: _selectedCategory == category,
                            onTap: () => _toggleCategory(category),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Choose your course',
                      style: TextStyle(
                        color: Color(0xFF141B34),
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedTabsHeaderDelegate(
                backgroundColor: const Color(0xFFF7F8FC),
                child: SizedBox(
                  height: 38,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: tabs.length,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _TabButton(
                        text: tabs[index],
                        isSelected: _selectedIndex == index,
                        index: index,
                        onSelected: (value) {
                          setState(() => _selectedIndex = value);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ];
        },
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey<String>(
                '${_selectedIndex}_${_selectedCategory?.key ?? 'all'}',
              ),
              child: _activeTab(),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinnedTabsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final Color backgroundColor;

  const _PinnedTabsHeaderDelegate({
    required this.child,
    required this.backgroundColor,
  });

  @override
  double get minExtent => 60;

  @override
  double get maxExtent => 60;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(
      color: backgroundColor,
      elevation: overlapsContent ? 2 : 0,
      shadowColor: const Color(0xFF111827).withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedTabsHeaderDelegate oldDelegate) {
    return child != oldDelegate.child ||
        backgroundColor != oldDelegate.backgroundColor;
  }
}

class _CourseCategoryVisuals {
  final IconData icon;
  final List<Color> gradient;
  final Color glow;

  const _CourseCategoryVisuals({
    required this.icon,
    required this.gradient,
    required this.glow,
  });
}

class _CourseCategoryCard extends StatelessWidget {
  final CourseCategory category;
  final bool selected;
  final VoidCallback onTap;

  const _CourseCategoryCard({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  _CourseCategoryVisuals get _visuals {
    switch (category) {
      case CourseCategory.language:
        return const _CourseCategoryVisuals(
          icon: Icons.translate_rounded,
          gradient: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
          glow: Color(0xFF6366F1),
        );
      case CourseCategory.science:
        return const _CourseCategoryVisuals(
          icon: Icons.science_rounded,
          gradient: [Color(0xFF0EA5E9), Color(0xFF22D3EE)],
          glow: Color(0xFF0EA5E9),
        );
      case CourseCategory.art:
        return const _CourseCategoryVisuals(
          icon: Icons.palette_rounded,
          gradient: [Color(0xFFEC4899), Color(0xFFF97316)],
          glow: Color(0xFFEC4899),
        );
      case CourseCategory.technology:
        return const _CourseCategoryVisuals(
          icon: Icons.memory_rounded,
          gradient: [Color(0xFF10B981), Color(0xFF14B8A6)],
          glow: Color(0xFF10B981),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final visuals = _visuals;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: 156,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: selected
              ? visuals.gradient
              : visuals.gradient
                    .map((color) => color.withValues(alpha: 0.14))
                    .toList(),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: selected
              ? Colors.transparent
              : visuals.glow.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: selected
                ? visuals.glow.withValues(alpha: 0.28)
                : const Color(0xFF111827).withValues(alpha: 0.06),
            blurRadius: selected ? 18 : 10,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.18)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    visuals.icon,
                    color: selected ? Colors.white : visuals.glow,
                  ),
                ),
                const Spacer(),
                Text(
                  category.label,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFF141B34),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  category.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.84)
                        : const Color(0xFF667085),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String text;
  final bool isSelected;
  final int index;
  final void Function(int) onSelected;

  const _TabButton({
    required this.text,
    required this.isSelected,
    required this.index,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;

    return ElevatedButton(
      onPressed: () => onSelected(index),
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(70, 36)),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 16),
        ),
        backgroundColor: WidgetStateProperty.all(
          isSelected ? appColors.primaryColor : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.all(
          isSelected ? Colors.white : const Color(0xFF141B34),
        ),
        elevation: WidgetStateProperty.all(0),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
        side: WidgetStateProperty.all(
          BorderSide(
            color: isSelected ? Colors.transparent : const Color(0xFFE7EAF2),
          ),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final AppLanguageProvider languageProvider;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchBar({
    required this.languageProvider,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF111827).withValues(alpha: 0.06),
            spreadRadius: 1,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          const Icon(Icons.search_rounded, color: Color(0xFF98A2B3)),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: languageProvider.translate('search_hint'),
                border: InputBorder.none,
                hintStyle: const TextStyle(color: Color(0xFF98A2B3)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
