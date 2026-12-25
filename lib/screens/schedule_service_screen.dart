import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lbc_harbor_connect/services/database_service.dart';
import 'package:uuid/uuid.dart';
import 'settings_screens.dart';
import 'people_screens.dart';
import '../models/services_setup.dart';
import '../models/user_profile.dart';
import '../models/service.dart';

class ScheduleServiceScreen extends ConsumerStatefulWidget {
  final ServiceInstance? serviceInstance;
  const ScheduleServiceScreen({this.serviceInstance, super.key});

  @override
  ConsumerState<ScheduleServiceScreen> createState() => _ScheduleServiceScreenState();
}

class _ScheduleServiceScreenState extends ConsumerState<ScheduleServiceScreen> {
  ServiceType? _selectedServiceType;
  int? _selectedYear;
  int? _selectedMonth;
  int? _selectedDay;
  final Map<String, Member> _assignedMembers = {};
  final Set<String> _extraPositionGuids = {}; // Added to this service only
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.serviceInstance != null) {
      _selectedYear = widget.serviceInstance!.date.year;
      _selectedMonth = widget.serviceInstance!.date.month;
      _selectedDay = widget.serviceInstance!.date.day;
      _extraPositionGuids.addAll(widget.serviceInstance!.extraPositionGuids);
      // Note: We need to load _selectedServiceType and _assignedMembers,
      // but those require data from providers which might not be ready yet.
      // We'll handle that in didChangeDependencies or by watching providers in build.
    }
  }

  final List<int> _years = [
    DateTime.now().year,
    DateTime.now().year + 1,
  ];

  final List<String> _months = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
  ];

  int _getDayOfWeekInt(String dayName) {
    switch (dayName.toLowerCase()) {
      case 'monday': return DateTime.monday;
      case 'tuesday': return DateTime.tuesday;
      case 'wednesday': return DateTime.wednesday;
      case 'thursday': return DateTime.thursday;
      case 'friday': return DateTime.friday;
      case 'saturday': return DateTime.saturday;
      case 'sunday': return DateTime.sunday;
      default: return 0;
    }
  }

  List<int> _getAvailableDays() {
    if (_selectedYear == null || _selectedMonth == null || _selectedServiceType == null) {
      return [];
    }

    final int targetDayOfWeek = _getDayOfWeekInt(_selectedServiceType!.dayOfTheWeek);
    if (targetDayOfWeek == 0) return [];

    List<int> matchingDays = [];
    int daysInMonth = DateUtils.getDaysInMonth(_selectedYear!, _selectedMonth!);

    for (int i = 1; i <= daysInMonth; i++) {
      DateTime date = DateTime(_selectedYear!, _selectedMonth!, i);
      if (date.weekday == targetDayOfWeek) {
        matchingDays.add(i);
      }
    }
    return matchingDays;
  }

  DateTime _getNextAvailableDate(String dayName) {
    int targetDay = _getDayOfWeekInt(dayName);
    if (targetDay == 0) return DateTime.now();

    DateTime now = DateTime.now();
    // Start searching from tomorrow
    DateTime date = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));

    while (date.weekday != targetDay) {
      date = date.add(const Duration(days: 1));
    }
    return date;
  }

  Future<void> _saveSchedule() async {
    if (_selectedServiceType == null ||
        _selectedYear == null ||
        _selectedMonth == null ||
        _selectedDay == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please complete all selections before saving.")),
      );
      return;
    }

    final Map<String, String> assignments = _assignedMembers.map(
      (posGuid, member) => MapEntry(posGuid, member.guid),
    );

    // parse the hour and minute out of the time string
    //   this is all done to allow sorting the services by time when loading
    RegExp regEx = RegExp(r'\d+(?=:)');
    Iterable<RegExpMatch> matches = regEx.allMatches(_selectedServiceType!.serviceTime);
    int hour = 0;
    if(matches.isNotEmpty) {
      hour = matches.first.group(0) != null ? int.parse(matches.first.group(0)!) : 0;
    }
    regEx = RegExp(r':\s*(\d+)');
    matches = regEx.allMatches(_selectedServiceType!.serviceTime);
    int minute = 0;
    if(matches.isNotEmpty) {
      minute = matches.first.group(1) != null ? int.parse(matches.first.group(1)!) : 0;
    }
    regEx = RegExp(r'[ap]$');
    matches = regEx.allMatches(_selectedServiceType!.serviceTime);
    if(matches.isNotEmpty) {
      if(matches.first.group(0) != null && matches.first.group(0)! == "p") {
        hour += 12;
      }
    }

    final serviceInstance = ServiceInstance(
      guid: widget.serviceInstance?.guid ?? const Uuid().v4(),
      serviceTypeGuid: _selectedServiceType!.guid,
      date: DateTime(_selectedYear!, _selectedMonth!, _selectedDay!, hour, minute),
      assignments: assignments,
      extraPositionGuids: _extraPositionGuids.toList(),
    );

    print("Service Instance: ${serviceInstance.date} -- ${serviceInstance.guid}");

    try {
      await ref.read(databaseServiceProvider).saveServiceInstance(serviceInstance);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Service scheduled successfully!")),
        );
        // Optionally reset or navigate back
        setState(() {
          _selectedServiceType = null;
          _selectedYear = null;
          _selectedMonth = null;
          _selectedDay = null;
          _assignedMembers.clear();
          // When editing, the same service is still open, so it keeps its extra positions
          if (widget.serviceInstance == null) _extraPositionGuids.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error saving schedule: $e")),
        );
      }
    }
  }

  void _showMemberSelectionDialog(Position position) {
    showDialog<Member>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Assign to ${position.positionName}"),
          content: SizedBox(
            width: double.maxFinite,
            child: NextUpListScreen(
              isDialog: true,
              initialPositionGuid: position.guid,
              initialServiceTypeGuid: _selectedServiceType?.guid,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),
          ],
        );
      },
    ).then((selectedMember) {
      if (selectedMember != null) {
        setState(() {
          _assignedMembers[position.guid] = selectedMember;
        });
      }
    });
  }

  void _showAddPositionDialog(List<Position> availablePositions) {
    showDialog<Position>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Add Position"),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: availablePositions.length,
              itemBuilder: (context, index) {
                final position = availablePositions[index];
                return ListTile(
                  title: Text(position.positionName),
                  subtitle: Text("Team: ${position.team}"),
                  onTap: () => Navigator.pop(context, position),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Cancel"),
            ),
          ],
        );
      },
    ).then((selectedPosition) {
      if (selectedPosition != null && mounted) {
        setState(() {
          _extraPositionGuids.add(selectedPosition.guid);
        });
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final serviceTypesAsync = ref.watch(serviceTypesProvider);
    final positionsAsync = ref.watch(positionsProvider);
    final membersAsync = ref.watch(membersProvider);

    // Initial load from widget.serviceInstance if not already done
    if (widget.serviceInstance != null && _selectedServiceType == null) {
      serviceTypesAsync.whenData((types) {
        final type = types.firstWhere((t) => t.guid == widget.serviceInstance!.serviceTypeGuid);
        setState(() {
          _selectedServiceType = type;
        });
      });

      membersAsync.whenData((members) {
        final Map<String, Member> newAssignments = {};
        widget.serviceInstance!.assignments.forEach((posGuid, memberGuid) {
          final member = members.firstWhere((m) => m.guid == memberGuid);
          newAssignments[posGuid] = member;
        });
        setState(() {
          _assignedMembers.addAll(newAssignments);
        });
      });
    }

    final availableDays = _getAvailableDays();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Schedule Service"),
      ),
      body: Scrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
            serviceTypesAsync.when(
              data: (serviceTypes) {
                return DropdownButtonFormField<ServiceType>(
                  initialValue: _selectedServiceType,
                  hint: const Text("Select Service Type"),
                  items: serviceTypes.map((type) {
                    return DropdownMenuItem<ServiceType>(
                      value: type,
                      child: Text(type.serviceName),
                    );
                  }).toList(),
                  onChanged: (ServiceType? newValue) {
                    setState(() {
                      _selectedServiceType = newValue;
                      _assignedMembers.clear();
                      _extraPositionGuids.clear();
                      if (newValue != null) {
                        final nextDate = _getNextAvailableDate(newValue.dayOfTheWeek);
                        _selectedYear = nextDate.year;
                        _selectedMonth = nextDate.month;
                        _selectedDay = nextDate.day;
                      } else {
                        _selectedYear = null;
                        _selectedMonth = null;
                        _selectedDay = null;
                      }
                    });
                  },
                  decoration: const InputDecoration(
                    labelText: "Service Type",
                    border: OutlineInputBorder(),
                  ),
                );
              },
              loading: () => const CircularProgressIndicator(),
              error: (err, stack) => Text("Error loading services: $err"),
            ),
            const SizedBox(height: 20),
            if (_selectedServiceType != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Selected: ${_selectedServiceType!.serviceName}",
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text("Day: ${_selectedServiceType!.dayOfTheWeek}"),
                      Text("Time: ${_selectedServiceType!.serviceTime}"),
                    ],
                  ),
                ),
              ),
            if (_selectedServiceType != null) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedYear,
                      hint: const Text("Year"),
                      items: _years.map((year) {
                        return DropdownMenuItem<int>(
                          value: year,
                          child: Text(year.toString()),
                        );
                      }).toList(),
                      onChanged: (int? newValue) {
                        setState(() {
                          _selectedYear = newValue;
                          _selectedDay = null; // Reset day when year changes
                          _assignedMembers.clear();
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: "Year",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedMonth,
                      hint: const Text("Month"),
                      items: List.generate(12, (index) {
                        return DropdownMenuItem<int>(
                          value: index + 1,
                          child: Text(_months[index]),
                        );
                      }),
                      onChanged: (int? newValue) {
                        setState(() {
                          _selectedMonth = newValue;
                          _selectedDay = null; // Reset day when month changes
                          _assignedMembers.clear();
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: "Month",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedDay,
                      hint: const Text("Day"),
                      items: availableDays.map((day) {
                        return DropdownMenuItem<int>(
                          value: day,
                          child: Text(day.toString()),
                        );
                      }).toList(),
                      onChanged: (int? newValue) {
                        setState(() {
                          _selectedDay = newValue;
                          _assignedMembers.clear();
                        });
                      },
                      decoration: const InputDecoration(
                        labelText: "Day",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (_selectedDay != null) ...[
                const Divider(),
                const SizedBox(height: 10),
                positionsAsync.when(
                  data: (positions) {
                    final typePositionGuids = _selectedServiceType!.positionGuids;
                    bool isExtra(Position p) =>
                        _extraPositionGuids.contains(p.guid) && !typePositionGuids.contains(p.guid);

                    final filteredPositions = [
                      ...positions.where((p) => typePositionGuids.contains(p.guid)),
                      ...positions.where(isExtra),
                    ]
                        // Keep an inactive position when someone is already assigned to it
                        .where((p) => p.active || _assignedMembers.containsKey(p.guid))
                        .toList();

                    final availablePositions = positions
                        .where((p) => p.active && !typePositionGuids.contains(p.guid) && !isExtra(p))
                        .toList()
                      ..sort((a, b) => a.positionName.compareTo(b.positionName));

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text("Required Positions", style: Theme.of(context).textTheme.titleMedium),
                            TextButton(
                              onPressed: () {
                                final buffer = StringBuffer();
                                buffer.writeln("Service: ${_selectedServiceType?.serviceName ?? ''}");
                                buffer.writeln("Date: ${_months[_selectedMonth! - 1]} $_selectedDay, $_selectedYear");
                                buffer.writeln("");
                                buffer.writeln("Positions & Assignments:");
                                for (var pos in filteredPositions) {
                                  final assignedMember = _assignedMembers[pos.guid];
                                  final memberName = assignedMember != null
                                      ? "${assignedMember.firstName} ${assignedMember.lastName}"
                                      : "Unassigned";
                                  buffer.writeln("- ${pos.positionName}: $memberName");
                                }
                                context.push('/print-schedule', extra: buffer.toString());
                              },
                              child: const Text("Print Schedule"),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        filteredPositions.isEmpty
                            ? const Text("No active positions for this service type.")
                            : ListView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: filteredPositions.length,
                                itemBuilder: (context, index) {
                                  final pos = filteredPositions[index];
                                  final assignedMember = _assignedMembers[pos.guid];

                                  return Card(
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    child: ListTile(
                                      title: Text(pos.positionName),
                                      subtitle: Text(assignedMember != null
                                          ? "Assigned: ${assignedMember.firstName} ${assignedMember.lastName}"
                                          : "Team: ${pos.team}"),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          assignedMember != null
                                              ? const Icon(Icons.check_circle, color: Colors.green)
                                              : const Icon(Icons.person_add_outlined),
                                          if (isExtra(pos))
                                            IconButton(
                                              icon: const Icon(Icons.close),
                                              tooltip: "Remove from this service",
                                              onPressed: () {
                                                setState(() {
                                                  _extraPositionGuids.remove(pos.guid);
                                                  _assignedMembers.remove(pos.guid);
                                                });
                                              },
                                            ),
                                        ],
                                      ),
                                      onTap: () => _showMemberSelectionDialog(pos),
                                    ),
                                  );
                                },
                              ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: availablePositions.isEmpty
                              ? null
                              : () => _showAddPositionDialog(availablePositions),
                          icon: const Icon(Icons.add),
                          label: const Text("Add Position"),
                        ),
                      ],
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, stack) => Text("Error loading positions: $err"),
                ),
              ],
            ],
          ],
        ),
      ),
    ),
      bottomNavigationBar: _selectedDay != null
          ? Padding(
              padding: const EdgeInsets.all(16.0),
              child: ElevatedButton(
                onPressed: _saveSchedule,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: const Text("Save Schedule"),
              ),
            )
          : null,
    );
  }
}
