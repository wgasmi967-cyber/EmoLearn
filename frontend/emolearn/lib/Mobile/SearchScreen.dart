import 'package:flutter/material.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}
/*Container(
            height: 54,
            decoration: BoxDecoration(
              color: _C.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: _C.onSurface.withOpacity(0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const TextField(
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.search,
                  color: _C.onSurfaceVariant,
                  size: 22,
                ),
                hintText: 'Search for your next skill...',
                hintStyle: TextStyle(color: _C.onSurfaceVariant, fontSize: 14),
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),*/ 
class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final List<String> _defaultSuggestions = const [
    'Math',
    'Spanish',
    'Logic Formel',
    'Geometry',
    'C/C++',
    'Developement',
    'Java',
    'JavaScript'
  ];
  List<String> _currentSuggestions = [];
  bool _suppressNextFilter = false;

  @override
  void initState() {
    super.initState();
    _currentSuggestions = List.from(_defaultSuggestions);
  }

  void _filterSuggestions(String query) {
    if (_suppressNextFilter) {
      _suppressNextFilter = false;
      return;
    }

    setState(() {
      if (query.isEmpty || query.length < 1) {
        // Show all default suggestions when less than 3 letters
        _currentSuggestions = List.from(_defaultSuggestions);
      } else {
        // Show only suggestions that start with the query (case-insensitive)
        _currentSuggestions = _defaultSuggestions
            .where((s) => s.toLowerCase().startsWith(query.toLowerCase()))
            .toList();
      }
    });
  }

  void _onSuggestionClicked(String suggestion) {
    // Clear suggestions immediately (they all disappear)
    setState(() {
      _currentSuggestions = [];
    });

    // Set the text without triggering the filter again
    _suppressNextFilter = true;
    _searchController.text = suggestion;

    // Move cursor to the end
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: suggestion.length),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Search'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Search input field
            Container(
              height: 54,
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withOpacity(0.5),
                    spreadRadius: 2,
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _filterSuggestions,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search, color: Colors.black, size: 22),
                  hintText: 'Search for your next course...',
                  hintStyle: TextStyle(color: Colors.grey, fontSize: 14),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Suggestions area: blank when empty, wrap layout otherwise
            Expanded(
              child: _currentSuggestions.isEmpty
                  ? const SizedBox.shrink() // Blank area
                  : SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _currentSuggestions.map((suggestion) {
                          return ElevatedButton(
                            onPressed: () => _onSuggestionClicked(suggestion),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.grey.shade100,
                              foregroundColor: Colors.black87,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                            ),
                            child: Text(suggestion),
                          );
                        }).toList(),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
