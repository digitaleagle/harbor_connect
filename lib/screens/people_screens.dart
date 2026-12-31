import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lbc_harbor_connect/models/next_up_list.dart';
import 'package:lbc_harbor_connect/screens/scheduled_services_list_screen.dart';
import 'package:uuid/uuid.dart';
import '../models/user_profile.dart';
import '../models/services_setup.dart';
import '../services/database_service.dart';
import 'link_user_screens.dart';
import 'settings_screens.dart';

// autoDispose for the same reason as usersProvider
final membersProvider = StreamProvider.autoDispose<List<Member>>((ref) {
  return ref.watch(databaseServiceProvider).getMembers();
});

final rolesProvider = StreamProvider<List<Role>>((ref) {
  return ref.watch(databaseServiceProvider).getRoles();
});

class PeopleSearchPage extends ConsumerWidget {
  const PeopleSearchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membersAsync = ref.watch(membersProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text("People Search"),
      ),
      body: membersAsync.when(
        data: (members) => members.isEmpty
            ? const Center(child: Text("No members found."))
            : ListView.builder(
                itemCount: members.length,
                itemBuilder: (context, index) {
                  final member = members[index];
                  return ListTile(
                    title: Text(
                      '${member.firstName} ${member.lastName}',
                      style: TextStyle(
                        color: member.active ? null : Colors.grey,
                        decoration: member.active ? null : TextDecoration.lineThrough,
                      ),
                    ),
                    subtitle: Text(
                      member.userUid ?? 'No User ID',
                      style: TextStyle(
                        color: member.active ? null : Colors.grey.shade400,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      context.push('/people/details', extra: member);
                    },
                  );
                },
              ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text("Error: $err")),
      ),
    );
  }
}

class NextUpListScreen extends ConsumerStatefulWidget {
  final bool isDialog;
  // Starting values for the filters. Null shows everyone.
  final String? initialPositionGuid;
  final String? initialServiceTypeGuid;
  const NextUpListScreen({
    this.isDialog = false,
    this.initialPositionGuid,
    this.initialServiceTypeGuid,
    super.key,
  });

  @override
  ConsumerState<NextUpListScreen> createState() => _NextUpListScreenState();
}

class _NextUpListScreenState extends ConsumerState<NextUpListScreen> {
  String? _selectedPositionGuid;
  String? _selectedServiceTypeGuid;

  @override
  void initState() {
    super.initState();
    _selectedPositionGuid = widget.initialPositionGuid;
    _selectedServiceTypeGuid = widget.initialServiceTypeGuid;
  }

  Widget _buildFilter({
    required String label,
    required String allLabel,
    required String? value,
    required Map<String, String> options, // Map<Guid, Name>
    required ValueChanged<String?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: options.containsKey(value) ? value : null,
          isExpanded: true,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(allLabel, overflow: TextOverflow.ellipsis),
            ),
            ...options.entries.map((option) => DropdownMenuItem<String?>(
                  value: option.key,
                  child: Text(option.value, overflow: TextOverflow.ellipsis),
                )),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(membersProvider);
    final scheduledServicesAsync = ref.watch(scheduledServicesProvider);
    final positionsAsync = ref.watch(positionsProvider);
    final serviceTypesAsync = ref.watch(serviceTypesProvider);

    NextUpList list = NextUpList();
    list.load(membersAsync, scheduledServicesAsync);

    final filteredItems = list.list.where((item) {
      final matchesPosition = _selectedPositionGuid == null ||
          item.member.positionGuids.contains(_selectedPositionGuid);
      final matchesServiceType = _selectedServiceTypeGuid == null ||
          item.member.serviceTypeGuids.contains(_selectedServiceTypeGuid);
      return matchesPosition && matchesServiceType;
    }).toList();

    Widget body;
    if (list.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.isDialog ? 0 : 16.0, vertical: 8.0),
            child: Row(
              children: [
                Expanded(
                  child: positionsAsync.when(
                    data: (positions) => _buildFilter(
                      label: "Position",
                      allLabel: "All Positions",
                      value: _selectedPositionGuid,
                      options: {
                        for (var p in positions)
                          // Keep an inactive position in the list while it's the one selected
                          if (p.active || p.guid == _selectedPositionGuid) p.guid: p.positionName,
                      },
                      onChanged: (value) => setState(() => _selectedPositionGuid = value),
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (err, stack) => Text("Error loading positions: $err"),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: serviceTypesAsync.when(
                    data: (serviceTypes) => _buildFilter(
                      label: "Service Type",
                      allLabel: "All Service Types",
                      value: _selectedServiceTypeGuid,
                      options: {for (var t in serviceTypes) t.guid: t.serviceName},
                      onChanged: (value) => setState(() => _selectedServiceTypeGuid = value),
                    ),
                    loading: () => const SizedBox.shrink(),
                    error: (err, stack) => Text("Error loading service types: $err"),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: filteredItems.isEmpty
                ? Center(
                    child: Text(
                      _selectedPositionGuid == null && _selectedServiceTypeGuid == null
                          ? "No members found."
                          : "No members match these filters. Choose \"All\" to see more people.",
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: widget.isDialog,
                    itemCount: filteredItems.length,
                    itemBuilder: (context, index) {
                      final item = filteredItems[index];
                      return ListTile(
                        title: Text('${item.member.firstName} ${item.member.lastName}'),
                        subtitle: Text(item.lastServedDate == null
                            ? "Never assigned"
                            : "Last assigned: ${DateFormat("EEE, MMM d, y 'at' h:mm a").format(item.lastServedDate!)}"),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          if (widget.isDialog) {
                            Navigator.pop(context, item.member);
                          } else {
                            context.push('/people/details', extra: item.member);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      );
    }

    if (widget.isDialog) {
      return body;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Next Up List"),
      ),
      body: body,
    );
  }
}

class ScaffoldWithNavBar extends StatelessWidget {
  final Widget child;
  const ScaffoldWithNavBar({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final String location = GoRouterState.of(context).matchedLocation;
    int currentIndex = 0;
    if (location.startsWith('/people/import')) {
      currentIndex = 1;
    } else if (location.startsWith('/people/details')) {
      currentIndex = 2;
    }

    return Scaffold(
      body: child,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) {
          if (index == 0) context.go('/people/search');
          if (index == 1) context.go('/people/import');
          if (index == 2) context.go('/people/details');
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
          BottomNavigationBarItem(icon: Icon(Icons.upload_file), label: 'Import'),
          BottomNavigationBarItem(icon: Icon(Icons.person_add), label: 'Add Member'),
        ],
      ),
    );
  }
}

class ImportPeopleScreen extends StatefulWidget {
  const ImportPeopleScreen({super.key});

  @override
  State<ImportPeopleScreen> createState() => _ImportPeopleScreenState();
}

class _ImportPeopleScreenState extends State<ImportPeopleScreen> {
  final TextEditingController _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _handleImport() {
    final String enteredText = _textController.text.trim();

    if (enteredText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter some text before importing.')),
      );
      return;
    }

    print('Importing data: $enteredText');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Data'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: 'Paste or type your data here...',
                    alignLabelWithHint: true,
                    border: const OutlineInputBorder(),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Theme.of(context).primaryColor, width: 2),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _handleImport,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Import',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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

class MemberDetailsScreen extends ConsumerStatefulWidget {
  final Member? member;
  final UserProfile? newUser; // The login to create a new member for. Closes the screen once saved.
  const MemberDetailsScreen({this.member, this.newUser, super.key});

  @override
  ConsumerState<MemberDetailsScreen> createState() => _MemberDetailsScreenState();
}

class _MemberDetailsScreenState extends ConsumerState<MemberDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  late TextEditingController _familyGuidController;
  late TextEditingController _userUidController;
  late TextEditingController _cellPhoneController;
  List<String> _selectedRoleGuids = [];
  List<String> _selectedPositionGuids = [];
  List<String> _selectedServiceTypeGuids = [];
  bool _isActive = true;

  @override
  void initState() {
    super.initState();
    final (newFirstName, newLastName) = widget.newUser?.nameParts ?? ('', '');
    _firstNameController = TextEditingController(text: widget.member?.firstName ?? newFirstName);
    _lastNameController = TextEditingController(text: widget.member?.lastName ?? newLastName);
    _familyGuidController = TextEditingController(text: widget.member?.familyGuid ?? '');
    _userUidController = TextEditingController(text: widget.member?.userUid ?? widget.newUser?.uid ?? '');
    _cellPhoneController = TextEditingController(text: widget.member?.cellPhone ?? '');
    _selectedRoleGuids = List.from(widget.member?.roleGuids ?? []);
    _selectedPositionGuids = List.from(widget.member?.positionGuids ?? []);
    _selectedServiceTypeGuids = List.from(widget.member?.serviceTypeGuids ?? []);
    _isActive = widget.member?.active ?? true;
  }

  @override
  void didUpdateWidget(MemberDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.member != oldWidget.member) {
      _firstNameController.text = widget.member?.firstName ?? '';
      _lastNameController.text = widget.member?.lastName ?? '';
      _familyGuidController.text = widget.member?.familyGuid ?? '';
      _userUidController.text = widget.member?.userUid ?? '';
      _cellPhoneController.text = widget.member?.cellPhone ?? '';
      _selectedRoleGuids = List.from(widget.member?.roleGuids ?? []);
      _selectedPositionGuids = List.from(widget.member?.positionGuids ?? []);
      _selectedServiceTypeGuids = List.from(widget.member?.serviceTypeGuids ?? []);
      _isActive = widget.member?.active ?? true;
    }
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _familyGuidController.dispose();
    _userUidController.dispose();
    _cellPhoneController.dispose();
    super.dispose();
  }

  Future<void> _chooseUser() async {
    final user = await showDialog<UserProfile>(
      context: context,
      builder: (context) => UserPickerDialog(
        memberGuid: widget.member?.guid,
        selectedUid: _userUidController.text.trim(),
      ),
    );
    if (user != null && mounted) _userUidController.text = user.uid;
  }

  Future<void> _saveMember() async {
    if (_formKey.currentState!.validate()) {
      final member = Member(
        guid: widget.member?.guid ?? const Uuid().v4(),
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        familyGuid: _familyGuidController.text.trim().isEmpty ? null : _familyGuidController.text.trim(),
        userUid: _userUidController.text.trim().isEmpty ? null : _userUidController.text.trim(),
        cellPhone: _cellPhoneController.text.trim().isEmpty ? null : _cellPhoneController.text.trim(),
        roleGuids: _selectedRoleGuids,
        positionGuids: _selectedPositionGuids,
        serviceTypeGuids: _selectedServiceTypeGuids,
        active: _isActive,
      );

      try {
        await ref.read(databaseServiceProvider).saveMember(member);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Member saved successfully')),
          );
          if (widget.newUser != null) {
            context.pop(true);
          } else if (widget.member == null) {
            _firstNameController.clear();
            _lastNameController.clear();
            _familyGuidController.clear();
            _userUidController.clear();
            _cellPhoneController.clear();
            // Start the next member fresh, so roles and other choices don't carry over
            setState(() {
              _selectedRoleGuids = [];
              _selectedPositionGuids = [];
              _selectedServiceTypeGuids = [];
              _isActive = true;
            });
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to save member: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.member == null ? 'Add Member' : 'Member Details'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _firstNameController,
                decoration: const InputDecoration(labelText: 'First Name'),
                validator: (value) => value == null || value.isEmpty ? 'Please enter first name' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _lastNameController,
                decoration: const InputDecoration(labelText: 'Last Name'),
                validator: (value) => value == null || value.isEmpty ? 'Please enter last name' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _familyGuidController,
                decoration: const InputDecoration(labelText: 'Family GUID (Optional)'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _userUidController,
                decoration: InputDecoration(
                  labelText: 'User UID (Optional)',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.person_search),
                    tooltip: 'Choose a user',
                    onPressed: _chooseUser,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _cellPhoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Cell Phone (Optional)'),
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                title: const Text('Active'),
                value: _isActive,
                onChanged: (bool value) {
                  setState(() {
                    _isActive = value;
                  });
                },
              ),
              const SizedBox(height: 24),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Roles',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              ref.watch(rolesProvider).when(
                    data: (roles) {
                      if (roles.isEmpty) return const Text("No roles defined.");
                      return Column(
                        children: roles.map((role) {
                          return CheckboxListTile(
                            title: Text(role.roleName),
                            value: _selectedRoleGuids.contains(role.guid),
                            onChanged: (bool? value) {
                              setState(() {
                                if (value == true) {
                                  _selectedRoleGuids.add(role.guid);
                                } else {
                                  _selectedRoleGuids.remove(role.guid);
                                }
                              });
                            },
                          );
                        }).toList(),
                      );
                    },
                    loading: () => const CircularProgressIndicator(),
                    error: (err, stack) => Text("Error loading roles: $err"),
                  ),
              const SizedBox(height: 24),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Positions',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              ref.watch(positionsProvider).when(
                    data: (allPositions) {
                      // Inactive positions are hidden, but stay in _selectedPositionGuids if already selected
                      final positions = allPositions.where((p) => p.active).toList();
                      if (positions.isEmpty) return const Text("No positions defined.");
                      return Column(
                        children: positions.map((position) {
                          return CheckboxListTile(
                            title: Text(position.positionName),
                            value: _selectedPositionGuids.contains(position.guid),
                            onChanged: (bool? value) {
                              setState(() {
                                if (value == true) {
                                  _selectedPositionGuids.add(position.guid);
                                } else {
                                  _selectedPositionGuids.remove(position.guid);
                                }
                              });
                            },
                          );
                        }).toList(),
                      );
                    },
                    loading: () => const CircularProgressIndicator(),
                    error: (err, stack) => Text("Error loading positions: $err"),
                  ),
              const SizedBox(height: 24),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Service Types',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 8),
              ref.watch(serviceTypesProvider).when(
                    data: (serviceTypes) {
                      if (serviceTypes.isEmpty) return const Text("No service types defined.");
                      return Column(
                        children: serviceTypes.map((serviceType) {
                          return CheckboxListTile(
                            title: Text(serviceType.serviceName),
                            subtitle: Text("${serviceType.dayOfTheWeek} at ${serviceType.serviceTime}"),
                            value: _selectedServiceTypeGuids.contains(serviceType.guid),
                            onChanged: (bool? value) {
                              setState(() {
                                if (value == true) {
                                  _selectedServiceTypeGuids.add(serviceType.guid);
                                } else {
                                  _selectedServiceTypeGuids.remove(serviceType.guid);
                                }
                              });
                            },
                          );
                        }).toList(),
                      );
                    },
                    loading: () => const CircularProgressIndicator(),
                    error: (err, stack) => Text("Error loading service types: $err"),
                  ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saveMember,
                  child: const Text('Save Member'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
