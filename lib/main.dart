import 'package:flutter/material.dart';
import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'dart:typed_data';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pl_PL', null);
  
  await Hive.initFlutter();
  Hive.registerAdapter(EventAdapter());
  await Hive.openBox<Event>('events');
  
  runApp(const ProviderScope(child: TownSquareApp()));
}

// ==================== Hive Event Model ====================
@HiveType(typeId: 0)
class Event extends HiveObject {
  @HiveField(0) String title;
  @HiveField(1) String description;
  @HiveField(2) DateTime date;
  @HiveField(3) int timeHour;
  @HiveField(4) int timeMinute;
  @HiveField(5) Uint8List? imageBytes;
  @HiveField(6) String location;
  @HiveField(7) String categoryKey;
  @HiveField(8) double? latitude;
  @HiveField(9) double? longitude;

  Event({
    required this.title,
    required this.description,
    required this.date,
    required this.timeHour,
    required this.timeMinute,
    this.imageBytes,
    required this.location,
    required this.categoryKey,
    this.latitude,
    this.longitude,
  });

  TimeOfDay get time => TimeOfDay(hour: timeHour, minute: timeMinute);
  DateTime get fullDateTime => DateTime(date.year, date.month, date.day, timeHour, timeMinute);
}

class EventAdapter extends TypeAdapter<Event> {
  @override
  final int typeId = 0;

  @override
  Event read(BinaryReader reader) {
    return Event(
      title: reader.readString(),
      description: reader.readString(),
      date: DateTime.fromMillisecondsSinceEpoch(reader.readInt()),
      timeHour: reader.readInt(),
      timeMinute: reader.readInt(),
      imageBytes: reader.readBool() ? Uint8List.fromList(reader.readByteList()) : null,
      location: reader.readString(),
      categoryKey: reader.readString(),
      latitude: reader.readBool() ? reader.readDouble() : null,
      longitude: reader.readBool() ? reader.readDouble() : null,
    );
  }

  @override
  void write(BinaryWriter writer, Event obj) {
    writer.writeString(obj.title);
    writer.writeString(obj.description);
    writer.writeInt(obj.date.millisecondsSinceEpoch);
    writer.writeInt(obj.timeHour);
    writer.writeInt(obj.timeMinute);
    writer.writeBool(obj.imageBytes != null);
    if (obj.imageBytes != null) writer.writeByteList(obj.imageBytes!);
    writer.writeString(obj.location);
    writer.writeString(obj.categoryKey);
    writer.writeBool(obj.latitude != null);
    if (obj.latitude != null) writer.writeDouble(obj.latitude!);
    writer.writeBool(obj.longitude != null);
    if (obj.longitude != null) writer.writeDouble(obj.longitude!);
  }
}

// ==================== Providers ====================
final currentTabProvider = StateProvider<int>((ref) => 0);
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) => ThemeModeNotifier());
final eventsBoxProvider = Provider<Box<Event>>((ref) => Hive.box<Event>('events'));
final eventsProvider = StateNotifierProvider<EventsNotifier, List<Event>>((ref) {
  final box = ref.watch(eventsBoxProvider);
  return EventsNotifier(box);
});
final searchQueryProvider = StateProvider<String>((ref) => '');
final selectedCategoriesProvider = StateProvider<Set<EventCategory>>((ref) => {});
final sortModeProvider = StateProvider<String>((ref) => 'date');

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.light) { _loadTheme(); }
  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('theme_mode') ?? 'light';
    state = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }
  Future<void> toggleTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final newMode = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = newMode;
    await prefs.setString('theme_mode', newMode == ThemeMode.dark ? 'dark' : 'light');
  }
}

enum EventCategory {
  towarzyskie(key: 'towarzyskie', icon: Icons.people, label: 'Spotkanie towarzyskie', color: Colors.blue),
  kultura(key: 'kultura', icon: Icons.palette, label: 'Kultura i sztuka', color: Colors.purple),
  sport(key: 'sport', icon: Icons.sports, label: 'Sport i rekreacja', color: Colors.green),
  edukacja(key: 'edukacja', icon: Icons.school, label: 'Edukacja i warsztaty', color: Colors.orange),
  muzyka(key: 'muzyka', icon: Icons.music_note, label: 'Muzyka i koncerty', color: Colors.redAccent),
  inne(key: 'inne', icon: Icons.more_horiz, label: 'Inne', color: Colors.grey);

  final String key;
  final IconData icon;
  final String label;
  final Color color;
  const EventCategory({required this.key, required this.icon, required this.label, required this.color});
}

class EventsNotifier extends StateNotifier<List<Event>> {
  final Box<Event> _box;
  EventsNotifier(this._box) : super(_box.values.toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime)));

  void addEvent(Event event) {
    _box.add(event);
    state = _box.values.toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));
  }

  void updateEvent(int index, Event newEvent) {
    final key = _box.keyAt(index);
    _box.put(key, newEvent);
    state = _box.values.toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));
  }

  void deleteEvent(int index) {
    final key = _box.keyAt(index);
    _box.delete(key);
    state = _box.values.toList()..sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));
  }
}

const List<String> polishCities = [
  'Warszawa', 'Kraków', 'Gdańsk', 'Wrocław', 'Poznań', 'Łódź', 'Szczecin',
  'Bydgoszcz', 'Lublin', 'Katowice', 'Białystok', 'Gdynia', 'Częstochowa',
  'Radom', 'Sosnowiec', 'Toruń', 'Kielce', 'Gliwice', 'Zabrze', 'Olsztyn',
  'Zakopane', 'Sopot', 'Rzeszów', 'Opole', 'Kalisz', 'Elbląg'
];

// ==================== Main App ====================
class TownSquareApp extends ConsumerStatefulWidget {
  const TownSquareApp({super.key});
  @override
  ConsumerState<TownSquareApp> createState() => _TownSquareAppState();
}

class _TownSquareAppState extends ConsumerState<TownSquareApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _initRouter();
  }

  Future<void> _initRouter() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTab = prefs.getInt('current_tab') ?? 0;
    ref.read(currentTabProvider.notifier).state = savedTab;

    _router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, __) => const MainScreen()),
        GoRoute(path: '/create-event', builder: (_, __) => const CreateEventScreen(isEdit: false)),
        GoRoute(path: '/edit-event/:index', builder: (_, state) => CreateEventScreen(isEdit: true, editIndex: int.parse(state.pathParameters['index']!))),
        GoRoute(path: '/event-detail/:index', builder: (_, state) => EventDetailScreen(index: int.parse(state.pathParameters['index']!))),
      ],
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'TownSquare',
      debugShowCheckedModeBanner: false,
      theme: FlexThemeData.light(scheme: FlexScheme.deepBlue, useMaterial3: true, fontFamily: GoogleFonts.inter().fontFamily),
      darkTheme: FlexThemeData.dark(scheme: FlexScheme.deepBlue, useMaterial3: true, fontFamily: GoogleFonts.inter().fontFamily),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}

// ==================== MainScreen ====================
class MainScreen extends ConsumerWidget {
  const MainScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(currentTabProvider);
    final screens = [const HomeScreen(), const MapScreen(), const EventsScreen(), const ProfileScreen()];

    ref.listen(currentTabProvider, (prev, next) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('current_tab', next);
    });

    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero)
                  .animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey(currentIndex),
          child: screens[currentIndex],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (index) => ref.read(currentTabProvider.notifier).state = index,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Strona główna'),
          NavigationDestination(icon: Icon(Icons.map), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.event), label: 'Wydarzenia'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Profil'),
        ],
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TownSquare')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.map_outlined, size: 120, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 24),
            const Text('TownSquare', style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold)),
            const Text('Lokalne wydarzenia i spotkania w mieście', style: TextStyle(fontSize: 17)),
            const SizedBox(height: 50),
            FilledButton.icon(
              onPressed: () => context.push('/create-event'),
              icon: const Icon(Icons.add),
              label: const Text('Utwórz wydarzenie', style: TextStyle(fontSize: 18)),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== MapScreen ====================
class MapScreen extends ConsumerWidget {
  const MapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(eventsProvider);

    final markers = events
        .where((e) => e.latitude != null && e.longitude != null)
        .map((event) {
          final index = events.indexOf(event);
          return Marker(
            point: LatLng(event.latitude!, event.longitude!),
            child: GestureDetector(
              onTap: () => context.push('/event-detail/$index'),
              child: const Icon(Icons.location_pin, color: Colors.red, size: 50),
            ),
          );
        }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Mapa wydarzeń')),
      body: events.isEmpty || markers.isEmpty
          ? const Center(
              child: Text('Jeszcze nie ma wydarzeń z lokalizacją\nna mapie',
                  style: TextStyle(fontSize: 18), textAlign: TextAlign.center))
          : FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(52.2297, 21.0122),
                initialZoom: 6,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c'],
                  userAgentPackageName: 'town_square.app',
                ),
                MarkerLayer(markers: markers),
              ],
            ),
    );
  }
}

// ==================== ProfileScreen ====================
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final themeNotifier = ref.read(themeModeProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Ustawienia', style: TextStyle(fontSize: 24)),
            const SizedBox(height: 40),
            ListTile(
              title: const Text('Tryb ciemny'),
              trailing: Switch(value: themeMode == ThemeMode.dark, onChanged: (_) => themeNotifier.toggleTheme()),
            ),
            const SizedBox(height: 60),
            const Text('TownSquare v1.0', style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}

// ==================== EventsScreen ====================
class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  String _getRelativeTime(Event event) {
    final now = DateTime.now();
    final diff = event.fullDateTime.difference(now);

    if (diff.inDays == 0) return 'Dzisiaj ${event.timeHour}:${event.timeMinute.toString().padLeft(2, '0')}';
    if (diff.inDays == 1) return 'Jutro ${event.timeHour}:${event.timeMinute.toString().padLeft(2, '0')}';
    if (diff.inDays > 1 && diff.inDays <= 7) return 'Za ${diff.inDays} dni';
    return DateFormat('dd.MM.yyyy').format(event.date);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allEvents = ref.watch(eventsProvider);
    final searchQuery = ref.watch(searchQueryProvider);
    final selectedCats = ref.watch(selectedCategoriesProvider);
    final sortMode = ref.watch(sortModeProvider);

    var filteredEvents = allEvents.where((event) {
      final matchesSearch = searchQuery.isEmpty ||
          event.title.toLowerCase().contains(searchQuery.toLowerCase()) ||
          event.description.toLowerCase().contains(searchQuery.toLowerCase());
      final matchesCategory = selectedCats.isEmpty || selectedCats.any((cat) => cat.key == event.categoryKey);
      return matchesSearch && matchesCategory;
    }).toList();

    if (sortMode == 'date') {
      filteredEvents.sort((a, b) => a.fullDateTime.compareTo(b.fullDateTime));
    } else {
      filteredEvents.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    final bool hasActiveFilters = searchQuery.isNotEmpty || selectedCats.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lista wydarzeń'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            onSelected: (value) => ref.read(sortModeProvider.notifier).state = value,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'date', child: Text('Sortuj po dacie')),
              const PopupMenuItem(value: 'alphabet', child: Text('Sortuj alfabetycznie')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Szukaj wydarzeń...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                  onChanged: (value) => ref.read(searchQueryProvider.notifier).state = value,
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: EventCategory.values.map((cat) {
                      final isSelected = selectedCats.any((c) => c.key == cat.key);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(cat.label),
                          selected: isSelected,
                          avatar: Icon(cat.icon, color: isSelected ? Colors.white : cat.color),
                          showCheckmark: false,
                          selectedColor: cat.color,
                          labelStyle: TextStyle(color: isSelected ? Colors.white : cat.color),
                          onSelected: (_) {
                            final newSet = Set<EventCategory>.from(selectedCats);
                            if (isSelected) newSet.removeWhere((c) => c.key == cat.key);
                            else newSet.add(cat);
                            ref.read(selectedCategoriesProvider.notifier).state = newSet;
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                if (hasActiveFilters)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        ref.read(searchQueryProvider.notifier).state = '';
                        ref.read(selectedCategoriesProvider.notifier).state = {};
                      },
                      icon: const Icon(Icons.clear),
                      label: const Text('Wyczyść filtry'),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: filteredEvents.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(hasActiveFilters ? Icons.search_off : Icons.event_busy, size: 80, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(hasActiveFilters ? 'Brak wydarzeń spełniających kryteria' : 'Jeszcze nie ma wydarzeń',
                            style: const TextStyle(fontSize: 20)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filteredEvents.length,
                    itemBuilder: (context, index) {
                      final event = filteredEvents[index];
                      final originalIndex = allEvents.indexOf(event);

                      return AnimatedOpacity(
                        duration: Duration(milliseconds: 350 + (index * 40)),
                        opacity: 1.0,
                        child: SlideTransition(
                          position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
                              .animate(CurvedAnimation(parent: AlwaysStoppedAnimation(1), curve: Curves.easeOut)),
                          child: InkWell(
                            onTap: () => context.push('/event-detail/$originalIndex'),
                            borderRadius: BorderRadius.circular(16),
                            child: Card(
                              margin: const EdgeInsets.only(bottom: 16),
                              elevation: 3,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (event.imageBytes != null)
                                    ClipRRect(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                      child: Image.memory(event.imageBytes!, height: 140, width: double.infinity, fit: BoxFit.cover),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(EventCategory.values.firstWhere((c) => c.key == event.categoryKey).icon,
                                                color: EventCategory.values.firstWhere((c) => c.key == event.categoryKey).color),
                                            const SizedBox(width: 8),
                                            Text(
                                              EventCategory.values.firstWhere((c) => c.key == event.categoryKey).label,
                                              style: TextStyle(fontSize: 13, color: EventCategory.values.firstWhere((c) => c.key == event.categoryKey).color),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(event.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 8),
                                        Text(event.description, maxLines: 3, overflow: TextOverflow.ellipsis),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            const Icon(Icons.calendar_today, size: 18, color: Colors.grey),
                                            const SizedBox(width: 8),
                                            Text(_getRelativeTime(event), style: const TextStyle(fontWeight: FontWeight.w500)),
                                          ],
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.location_on, size: 18, color: Colors.grey),
                                              const SizedBox(width: 8),
                                              Text(event.location),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8, bottom: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        IconButton(icon: const Icon(Icons.edit, color: Colors.blue), onPressed: () => context.push('/edit-event/$originalIndex')),
                                        IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _showDeleteDialog(context, ref, originalIndex)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, WidgetRef ref, int index) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usunąć wydarzenie?'),
        content: const Text('Tej operacji nie można cofnąć.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anuluj')),
          TextButton(
            onPressed: () {
              ref.read(eventsProvider.notifier).deleteEvent(index);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wydarzenie usunięte')));
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
  }
}

// ==================== CreateEventScreen ====================
class CreateEventScreen extends ConsumerStatefulWidget {
  final bool isEdit;
  final int? editIndex;
  const CreateEventScreen({super.key, required this.isEdit, this.editIndex});
  @override
  ConsumerState<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends ConsumerState<CreateEventScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  Uint8List? _imageBytes;
  EventCategory _selectedCategory = EventCategory.towarzyskie;

  double? _selectedLat;
  double? _selectedLng;

  String? _locationError;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    if (widget.isEdit && widget.editIndex != null) {
      final events = ref.read(eventsProvider);
      if (widget.editIndex! < events.length) {
        final event = events[widget.editIndex!];
        _titleController.text = event.title;
        _descriptionController.text = event.description;
        _locationController.text = event.location;
        _selectedDate = event.date;
        _selectedTime = event.time;
        _imageBytes = event.imageBytes;
        _selectedCategory = EventCategory.values.firstWhere((c) => c.key == event.categoryKey, orElse: () => EventCategory.towarzyskie);
        _selectedLat = event.latitude;
        _selectedLng = event.longitude;
      }
    }
  }

  Future<void> _pickImage() async {
    final XFile? file = await _picker.pickImage(source: ImageSource.gallery);
    if (file != null) {
      final bytes = await file.readAsBytes();
      setState(() => _imageBytes = bytes);
    }
  }

  void _removeImage() => setState(() => _imageBytes = null);

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null) setState(() => _selectedDate = date);
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(context: context, initialTime: _selectedTime ?? TimeOfDay.now());
    if (time != null) setState(() => _selectedTime = time);
  }

  Future<void> _pickLocationOnMap() async {
    final result = await Navigator.push<Map<String, double>>(
      context,
      MaterialPageRoute(builder: (_) => const PickLocationMap()),
    );
    if (result != null) {
      setState(() {
        _selectedLat = result['lat'];
        _selectedLng = result['lng'];
        _locationController.text = "Wybrane na mapie";
      });
    }
  }

  bool _validateForm() {
    bool valid = true;
    setState(() => _locationError = null);

    if (_titleController.text.trim().isEmpty) {
      valid = false;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wpisz nazwę wydarzenia')));
    }
    if (_selectedDate == null || _selectedTime == null) {
      valid = false;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wybierz datę i godzinę')));
    }
    if (_locationController.text.trim().isEmpty) {
      setState(() => _locationError = 'Miasto / miejsce jest wymagane');
      valid = false;
    }
    return valid;
  }

  void _saveEvent() {
    if (!_validateForm()) return;

    final newEvent = Event(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      date: _selectedDate!,
      timeHour: _selectedTime!.hour,
      timeMinute: _selectedTime!.minute,
      imageBytes: _imageBytes,
      location: _locationController.text.trim(),
      categoryKey: _selectedCategory.key,
      latitude: _selectedLat,
      longitude: _selectedLng,
    );

    if (widget.isEdit && widget.editIndex != null) {
      ref.read(eventsProvider.notifier).updateEvent(widget.editIndex!, newEvent);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wydarzenie zaktualizowane')));
    } else {
      ref.read(eventsProvider.notifier).addEvent(newEvent);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wydarzenie zostało opublikowane!')));
    }
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.isEdit ? 'Edytuj wydarzenie' : 'Nowe wydarzenie')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Nazwa wydarzenia', border: OutlineInputBorder())),
            const SizedBox(height: 16),
            TextField(controller: _descriptionController, maxLines: 4, decoration: const InputDecoration(labelText: 'Opis wydarzenia', border: OutlineInputBorder())),
            const SizedBox(height: 24),

            Autocomplete<String>(
              optionsBuilder: (TextEditingValue textEditingValue) {
                if (textEditingValue.text.isEmpty) return const Iterable<String>.empty();
                return polishCities.where((city) => city.toLowerCase().contains(textEditingValue.text.toLowerCase()));
              },
              onSelected: (String selection) {
                _locationController.text = selection;
                setState(() => _locationError = null);
              },
              fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                controller.text = _locationController.text;
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration: InputDecoration(
                    labelText: 'Miasto / Miejsce *',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.location_on),
                    errorText: _locationError,
                  ),
                  onChanged: (value) {
                    _locationController.text = value;
                    if (_locationError != null) setState(() => _locationError = null);
                  },
                );
              },
            ),

            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _pickLocationOnMap,
              icon: const Icon(Icons.map),
              label: const Text('Wybierz miejsce na mapie'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
            ),

            const SizedBox(height: 24),
            const Text('Kategoria wydarzenia', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: EventCategory.values.map((cat) {
                final isSelected = _selectedCategory.key == cat.key;
                return FilterChip(
                  label: Text(cat.label),
                  selected: isSelected,
                  avatar: Icon(cat.icon, color: isSelected ? Colors.white : cat.color),
                  showCheckmark: false,
                  selectedColor: cat.color,
                  labelStyle: TextStyle(color: isSelected ? Colors.white : cat.color),
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            Row(
              children: [
                Expanded(child: OutlinedButton.icon(onPressed: _pickDate, icon: const Icon(Icons.calendar_today), label: Text(_selectedDate == null ? 'Wybierz datę' : '${_selectedDate!.day.toString().padLeft(2,'0')}.${_selectedDate!.month.toString().padLeft(2,'0')}.${_selectedDate!.year}'))),
                const SizedBox(width: 12),
                Expanded(child: OutlinedButton.icon(onPressed: _pickTime, icon: const Icon(Icons.access_time), label: Text(_selectedTime == null ? 'Wybierz godzinę' : '${_selectedTime!.hour}:${_selectedTime!.minute.toString().padLeft(2, '0')}'))),
              ],
            ),
            const SizedBox(height: 20),

            Row(
              children: [
                Expanded(child: OutlinedButton.icon(onPressed: _pickImage, icon: const Icon(Icons.photo_library), label: const Text('Dodaj / zmień zdjęcie'))),
                if (_imageBytes != null) IconButton(onPressed: _removeImage, icon: const Icon(Icons.delete, color: Colors.red)),
              ],
            ),
            if (_imageBytes != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_imageBytes!, height: 220, width: double.infinity, fit: BoxFit.contain)),
              ),

            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(onPressed: _saveEvent, child: Text(widget.isEdit ? 'Zapisz zmiany' : 'Opublikuj wydarzenie', style: const TextStyle(fontSize: 18))),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== PickLocationMap (исправленная версия) ====================
class PickLocationMap extends StatefulWidget {
  const PickLocationMap({super.key});
  @override
  State<PickLocationMap> createState() => _PickLocationMapState();
}

class _PickLocationMapState extends State<PickLocationMap> {
  LatLng _center = const LatLng(52.2297, 21.0122);
  LatLng? _selectedPosition;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wybierz miejsce'),
        actions: [
          if (_selectedPosition != null)
            TextButton(
              onPressed: () => Navigator.pop(context, {'lat': _selectedPosition!.latitude, 'lng': _selectedPosition!.longitude}),
              child: const Text('Zapisz', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: FlutterMap(
        options: MapOptions(
          initialCenter: _center,
          initialZoom: 10,
          onTap: (tapPosition, point) {
            setState(() => _selectedPosition = point);
          },
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
            subdomains: const ['a', 'b', 'c'],
            userAgentPackageName: 'town_square.app',
          ),
          if (_selectedPosition != null)
            MarkerLayer(
              markers: [
                Marker(
                  point: _selectedPosition!,
                  child: const Icon(Icons.location_pin, color: Colors.red, size: 45),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ==================== EventDetailScreen ====================
class EventDetailScreen extends ConsumerWidget {
  final int index;
  const EventDetailScreen({super.key, required this.index});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(eventsProvider)[index];
    final category = EventCategory.values.firstWhere(
      (c) => c.key == event.categoryKey,
      orElse: () => EventCategory.inne,
    );

    final bool hasCoordinates = event.latitude != null && event.longitude != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Szczegóły wydarzenia'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () {
              final shareText = '${event.title}\n\n${event.description}\n\nKiedy: ${DateFormat('EEEE, dd MMMM yyyy • HH:mm', 'pl_PL').format(event.fullDateTime)}\nGdzie: ${event.location}\n\nTownSquare';
              Share.share(shareText);
            },
          ),
          IconButton(icon: const Icon(Icons.edit), onPressed: () => context.push('/edit-event/$index')),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (event.imageBytes != null)
              Image.memory(event.imageBytes!, width: double.infinity, height: 320, fit: BoxFit.cover),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [Icon(category.icon, color: category.color, size: 32), const SizedBox(width: 12), Text(category.label, style: TextStyle(fontSize: 18, color: category.color, fontWeight: FontWeight.bold))]),
                  const SizedBox(height: 20),
                  Text(event.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),

                  Row(children: [const Icon(Icons.calendar_today, size: 22), const SizedBox(width: 12), Text(DateFormat('EEEE, dd MMMM yyyy • HH:mm', 'pl_PL').format(event.fullDateTime), style: const TextStyle(fontSize: 17))]),
                  const SizedBox(height: 12),

                  Row(children: [const Icon(Icons.location_on, size: 22), const SizedBox(width: 12), Expanded(child: Text(event.location, style: const TextStyle(fontSize: 17)))]),

                  const SizedBox(height: 24),

                  if (hasCoordinates) ...[
                    const Text('Lokalizacja na mapie', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 220,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: ViewLocationMap(lat: event.latitude!, lng: event.longitude!),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ViewLocationMap(lat: event.latitude!, lng: event.longitude!, isFullScreen: true))),
                        icon: const Icon(Icons.map),
                        label: const Text('Pokaż na pełnej mapie'),
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),
                  const Text('Opis', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  Text(event.description, style: const TextStyle(fontSize: 17, height: 1.6)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== ViewLocationMap ====================
class ViewLocationMap extends StatelessWidget {
  final double lat;
  final double lng;
  final bool isFullScreen;

  const ViewLocationMap({super.key, required this.lat, required this.lng, this.isFullScreen = false});

  @override
  Widget build(BuildContext context) {
    final map = FlutterMap(
      options: MapOptions(
        initialCenter: LatLng(lat, lng),
        initialZoom: isFullScreen ? 15 : 14,
        interactionOptions: InteractionOptions(flags: isFullScreen ? InteractiveFlag.all : InteractiveFlag.none),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c'],
          userAgentPackageName: 'town_square.app',
        ),
        MarkerLayer(
          markers: [
            Marker(point: LatLng(lat, lng), child: const Icon(Icons.location_pin, color: Colors.red, size: 50)),
          ],
        ),
      ],
    );

    if (isFullScreen) {
      return Scaffold(appBar: AppBar(title: const Text('Lokalizacja wydarzenia')), body: map);
    }
    return map;
  }
}