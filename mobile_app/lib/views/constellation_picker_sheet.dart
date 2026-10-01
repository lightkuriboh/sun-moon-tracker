import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/ephemeris_models.dart';
import '../models/constellations_catalog.dart';

/// Modal bottom sheet that allows the user to browse, search, and toggle
/// which constellations to display on the AR camera and 3D compass sphere.
class ConstellationPickerSheet extends StatefulWidget {
  final Set<String> selectedConstellationIds;
  final List<ConstellationData>? calculatedConstellations;
  final ValueChanged<Set<String>> onSelectionChanged;

  const ConstellationPickerSheet({
    super.key,
    required this.selectedConstellationIds,
    this.calculatedConstellations,
    required this.onSelectionChanged,
  });

  static Future<Set<String>?> show({
    required BuildContext context,
    required Set<String> currentSelectedIds,
    List<ConstellationData>? calculatedConstellations,
    required ValueChanged<Set<String>> onSelectionChanged,
  }) {
    return showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ConstellationPickerSheet(
        selectedConstellationIds: currentSelectedIds,
        calculatedConstellations: calculatedConstellations,
        onSelectionChanged: onSelectionChanged,
      ),
    );
  }

  @override
  State<ConstellationPickerSheet> createState() => _ConstellationPickerSheetState();
}

class _ConstellationPickerSheetState extends State<ConstellationPickerSheet> {
  late Set<String> _selected;
  String _searchQuery = "";
  String _activeFilterCategory = "All";

  final List<String> _categories = const [
    "All",
    "Visible Now",
    "Navigation",
    "Zodiac",
    "Northern",
    "Southern",
  ];

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.selectedConstellationIds);
  }

  ConstellationData? _findCalculated(String id) {
    if (widget.calculatedConstellations == null) return null;
    for (final c in widget.calculatedConstellations!) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool _matchesCategory(ConstellationDef def, String cat) {
    if (cat == "All") return true;
    if (cat == "Visible Now") {
      final calc = _findCalculated(def.id);
      return calc != null && calc.isAnyStarAboveHorizon;
    }
    final lowerCat = def.category.toLowerCase();
    final lowerTarget = cat.toLowerCase();
    return lowerCat.contains(lowerTarget);
  }

  List<ConstellationDef> get _filteredList {
    return ConstellationCatalog.all.where((def) {
      // Search filter
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = def.name.toLowerCase().contains(q);
        final matchEnglish = def.englishName.toLowerCase().contains(q);
        final matchStar = def.stars.any((s) => s.name.toLowerCase().contains(q));
        if (!matchName && !matchEnglish && !matchStar) return false;
      }
      // Category filter
      return _matchesCategory(def, _activeFilterCategory);
    }).toList();
  }

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
    widget.onSelectionChanged(_selected);
  }

  void _selectAllFiltered() {
    setState(() {
      for (final c in _filteredList) {
        _selected.add(c.id);
      }
    });
    widget.onSelectionChanged(_selected);
  }

  void _clearAllFiltered() {
    setState(() {
      for (final c in _filteredList) {
        _selected.remove(c.id);
      }
    });
    widget.onSelectionChanged(_selected);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final maxSheetHeight = size.height * 0.85;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grab handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Color(0xFF38BDF8),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Choose Constellations",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            "${_selected.length} of ${ConstellationCatalog.all.length} active",
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(_selected),
                    ),
                  ],
                ),
              ),

              // Search Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: "Search constellation or star (e.g. Orion, Sirius)...",
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4), fontSize: 13),
                    prefixIcon: const Icon(Icons.search, color: Colors.white54, size: 18),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, color: Colors.white54, size: 16),
                            onPressed: () => setState(() => _searchQuery = ""),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF38BDF8), width: 1.5),
                    ),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
              ),

              // Category Pills & Preset Actions
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    ..._categories.map((cat) {
                      final isSelected = _activeFilterCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(cat),
                          selected: isSelected,
                          onSelected: (val) {
                            setState(() => _activeFilterCategory = cat);
                          },
                          labelStyle: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: isSelected ? Colors.black87 : Colors.white70,
                          ),
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          selectedColor: const Color(0xFF38BDF8),
                          checkmarkColor: Colors.black87,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          side: BorderSide(
                            color: isSelected ? const Color(0xFF38BDF8) : Colors.white12,
                          ),
                        ),
                      );
                    }),
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _selectAllFiltered,
                      child: const Text("Select All", style: TextStyle(fontSize: 12, color: Color(0xFF38BDF8))),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _clearAllFiltered,
                      child: const Text("Clear", style: TextStyle(fontSize: 12, color: Colors.white54)),
                    ),
                  ],
                ),
              ),

              const Divider(color: Colors.white10, height: 16),

              // Constellations List
              Expanded(
                child: _filteredList.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off, size: 40, color: Colors.white.withValues(alpha: 0.3)),
                            const SizedBox(height: 8),
                            Text(
                              "No constellations match \"$_searchQuery\"",
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 14),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        itemCount: _filteredList.length,
                        itemBuilder: (ctx, idx) {
                          final def = _filteredList[idx];
                          final isChecked = _selected.contains(def.id);
                          final calc = _findCalculated(def.id);
                          final isAbove = calc != null && calc.isAnyStarAboveHorizon;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: isChecked
                                  ? const Color(0xFF1E293B).withValues(alpha: 0.9)
                                  : Colors.white.withValues(alpha: 0.03),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isChecked
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.4)
                                    : Colors.white.withValues(alpha: 0.08),
                                width: isChecked ? 1.5 : 1,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _toggle(def.id),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    // Checkbox
                                    Checkbox(
                                      value: isChecked,
                                      activeColor: const Color(0xFF38BDF8),
                                      checkColor: Colors.black87,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      onChanged: (val) => _toggle(def.id),
                                    ),
                                    const SizedBox(width: 8),

                                    // Info
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                def.name,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                "(${def.englishName})",
                                                style: TextStyle(
                                                  color: Colors.white.withValues(alpha: 0.6),
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            def.description,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white.withValues(alpha: 0.65),
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              // Category Pill
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: Colors.white.withValues(alpha: 0.08),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  def.category,
                                                  style: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),

                                              // Visibility Pill
                                              if (calc != null)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: isAbove
                                                        ? const Color(0xFF10B981).withValues(alpha: 0.15)
                                                        : Colors.white.withValues(alpha: 0.05),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(
                                                      color: isAbove
                                                          ? const Color(0xFF10B981).withValues(alpha: 0.4)
                                                          : Colors.transparent,
                                                      width: 0.5,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        isAbove ? "🟢 Above horizon" : "⚪ Below horizon",
                                                        style: TextStyle(
                                                          color: isAbove
                                                              ? const Color(0xFF34D399)
                                                              : Colors.white38,
                                                          fontSize: 10,
                                                          fontWeight: FontWeight.w500,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        "${calc.centerAltitude >= 0 ? '+' : ''}${calc.centerAltitude.toStringAsFixed(0)}°",
                                                        style: TextStyle(
                                                          color: isAbove
                                                              ? const Color(0xFF34D399)
                                                              : Colors.white38,
                                                          fontSize: 10,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),

              // Bottom Action Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1120),
                  border: Border(
                    top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            "Display Settings",
                            style: TextStyle(color: Colors.white54, fontSize: 11),
                          ),
                          Text(
                            "${_selected.length} Selected",
                            style: const TextStyle(
                              color: Color(0xFF38BDF8),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF38BDF8),
                          foregroundColor: Colors.black,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text(
                          "Done",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        onPressed: () => Navigator.of(context).pop(_selected),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
