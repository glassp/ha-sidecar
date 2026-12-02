import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_controller.dart';
import '../../platform/kiosk_platform.dart';
import '../design.dart';
import '../timers.dart';
import 'section_page.dart';

List<String> _dayNames() => [
  for (final d in ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'])
    'day.$d'.tr(),
];

String _two(int v) => v.toString().padLeft(2, '0');

String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// `sleep_assistant` -> `sleep assistant`.
String _manager(AlarmSpec a) => a.managedBy.replaceAll('_', ' ');

/// Alarms that will ring come first, soonest first; the rest (off, passed) after them by time of day.
int compareAlarms(AlarmSpec a, AlarmSpec b) {
  final an = a.next, bn = b.next;
  if (an != null && bn != null) return an.compareTo(bn);
  if (an != null) return -1;
  if (bn != null) return 1;
  return (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
}

class AlarmsPage extends StatelessWidget {
  const AlarmsPage({super.key, required this.controller});
  final AppController controller;

  Future<void> _removePast(List<AlarmSpec> passed) async {
    for (final a in passed) {
      await controller.platform.removeAlarm(a.id, byUser: true);
    }
    await controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final all = [...controller.alarms]..sort(compareAlarms);
        final managed = all.where((a) => a.managed).length;
        final showManaged = controller.showManagedAlarms;
        final alarms = showManaged
            ? all
            : all.where((a) => !a.managed).toList();
        final passed = alarms.where((a) => a.expired).toList();
        final t = Theme.of(context);
        return AppPage(
          title: 'alarms.title'.tr(),
          actions: [searchAction(context, controller)],
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => editAlarm(context, controller, null),
            icon: const Icon(Icons.add_alarm),
            label: Text('alarms.add'.tr()),
          ),
          children: [
            HelpText('alarms.intro'.tr()),
            TimersSection(controller: controller),
            const SizedBox(height: 16),
            _MuteCard(controller: controller),
            const SizedBox(height: 8),
            if (all.isEmpty) ...[
              const SizedBox(height: 64),
              Icon(
                Icons.alarm_off,
                size: 56,
                color: t.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'alarms.empty_title'.tr(),
                textAlign: TextAlign.center,
                style: t.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'alarms.empty_desc'.tr(),
                textAlign: TextAlign.center,
                style: t.textTheme.bodyMedium,
              ),
            ] else ...[
              if (managed > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilterChip(
                    avatar: showManaged ? null : const Icon(Icons.sync),
                    label: Text(
                      showManaged
                          ? 'alarms.show_managed'.tr()
                          : 'alarms.show_managed_hidden'.tr(args: ['$managed']),
                    ),
                    selected: showManaged,
                    onSelected: controller.setShowManagedAlarms,
                  ),
                ),
              const SizedBox(height: 8),
              if (alarms.isNotEmpty)
                GroupCard(
                  children: [
                    for (final a in alarms)
                      _AlarmTile(controller: controller, alarm: a),
                  ],
                ),
              if (passed.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _removePast(passed),
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: Text('alarms.remove_past'.tr()),
                  ),
                ),
              if (alarms.isNotEmpty) HelpText('alarms.swipe_hint'.tr()),
            ],
          ],
        );
      },
    );
  }
}

/// One alarm in the list: tap to edit, swipe to delete (with undo), long-press to skip a repeating one.
class _AlarmTile extends StatelessWidget {
  const _AlarmTile({required this.controller, required this.alarm});
  final AppController controller;
  final AlarmSpec alarm;

  Future<void> _delete(BuildContext context) async {
    final a = alarm;
    final messenger = ScaffoldMessenger.of(context);
    await controller.platform.removeAlarm(a.id, byUser: true);
    await controller.refresh();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('alarms.deleted'.tr()),
          action: SnackBarAction(
            label: 'common.undo'.tr(),
            onPressed: () async {
              await controller.platform.upsertAlarm(a);
              await controller.refresh();
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final a = alarm;
    final t = Theme.of(context);
    final dim = !a.enabled || a.expired;
    final muted = t.colorScheme.onSurfaceVariant;
    return Dismissible(
      key: ValueKey(a.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Semantic.bad,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) => _delete(context),
      child: InkWell(
        onTap: () => editAlarm(context, controller, a),
        onLongPress: a.days.isEmpty
            ? null
            : () async {
                await controller.platform.skipNextAlarm(a.id);
                await controller.refresh();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_two(a.hour)}:${_two(a.minute)}',
                      style: t.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w300,
                        color: dim ? muted : null,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (a.managed) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              a.editedAt > 0 ? Icons.edit_note : Icons.sync,
                              size: 16,
                              color: muted,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            [
                              if (a.label.isNotEmpty) a.label,
                              a.days.isEmpty
                                  ? (a.date != null
                                        ? _onDate(a.date!)
                                        : 'alarms.once'.tr())
                                  : (a.days.length == 7
                                        ? 'alarms.every_day'.tr()
                                        : a.days
                                              .map((d) => _dayNames()[d - 1])
                                              .join(' ')),
                              if (a.expired) 'alarms.passed'.tr(),
                              if (a.skipNext) 'alarms.skipping'.tr(),
                              if (a.managed)
                                (a.editedAt > 0
                                        ? 'alarms.edited'
                                        : 'alarms.managed')
                                    .tr(namedArgs: {'by': _manager(a)}),
                            ].join(' · '),
                            style: t.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Switch(
                value: a.enabled,
                onChanged: a.expired
                    ? null
                    : (v) async {
                        await controller.platform.upsertAlarm(
                          a.editedByUser(enabled: v),
                        );
                        await controller.refresh();
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The moment a dated one-shot rings, or null without a (valid) date.
DateTime? _oneShotAt(TimeOfDay time, String? date) {
  final d = date == null ? null : DateTime.tryParse(date);
  if (d == null) return null;
  return DateTime(d.year, d.month, d.day, time.hour, time.minute);
}

Future<void> editAlarm(
  BuildContext context,
  AppController c,
  AlarmSpec? existing,
) async {
  var time = TimeOfDay(
    hour: existing?.hour ?? TimeOfDay.now().hour,
    minute: existing?.minute ?? TimeOfDay.now().minute,
  );
  final label = TextEditingController(text: existing?.label ?? '');
  final days = {...?existing?.days};
  var snooze = existing?.snoozeMinutes ?? 9;
  String? date = days.isEmpty ? existing?.date : null;

  bool isPast() {
    final at = days.isEmpty ? _oneShotAt(time, date) : null;
    return at != null && !at.isAfter(DateTime.now());
  }

  /// When it rings, so a one-shot does not surprise anyone.
  String hint() {
    if (days.isNotEmpty) return 'alarms.repeats_days'.tr();
    if (date != null) {
      return isPast()
          ? 'alarms.date_passed'.tr()
          : 'alarms.rings_on'.tr(args: [_onDate(date!)]);
    }
    final now = DateTime.now();
    final today = DateTime(
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    return today.isAfter(now)
        ? 'alarms.rings_today'.tr()
        : 'alarms.rings_tomorrow'.tr();
  }

  Future<void> pickDate(BuildContext ctx, StateSetter setState) async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final last = first.add(const Duration(days: 365));
    var initial = date == null ? first : (DateTime.tryParse(date!) ?? first);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: ctx,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => date = _iso(picked));
  }

  final save = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                existing == null ? 'alarms.new'.tr() : 'alarms.edit'.tr(),
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              if (existing != null && existing.managed) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.sync,
                      size: 18,
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'alarms.managed_hint'.tr(
                          namedArgs: {'by': _manager(existing)},
                        ),
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: ctx,
                    initialTime: time,
                  );
                  if (picked != null) setState(() => time = picked);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '${_two(time.hour)}:${_two(time.minute)}',
                    style: Theme.of(ctx).textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: label,
                decoration: InputDecoration(
                  labelText: 'alarms.label'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'alarms.repeat'.tr(),
                style: Theme.of(ctx).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (var i = 1; i <= 7; i++)
                    FilterChip(
                      label: Text(_dayNames()[i - 1]),
                      selected: days.contains(i),
                      onSelected: (v) => setState(() {
                        if (v) {
                          days.add(i);
                          date = null;
                        } else {
                          days.remove(i);
                        }
                      }),
                    ),
                ],
              ),
              if (days.isEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(
                    date == null ? 'alarms.pick_date'.tr() : _onDate(date!),
                  ),
                  trailing: date == null
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'alarms.clear_date'.tr(),
                          onPressed: () => setState(() => date = null),
                        ),
                  onTap: () => pickDate(ctx, setState),
                )
              else
                const SizedBox(height: 4),
              Text(
                hint(),
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: isPast() ? Theme.of(ctx).colorScheme.error : null,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text('alarms.snooze'.tr())),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 5, label: Text('5 min')),
                      ButtonSegment(value: 9, label: Text('9 min')),
                      ButtonSegment(value: 15, label: Text('15 min')),
                    ],
                    selected: {snooze},
                    onSelectionChanged: (v) => setState(() => snooze = v.first),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('common.cancel'.tr()),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      // a dated alarm in the past would never ring: the red hint says why nothing happens
                      if (isPast()) {
                        setState(() {});
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
                    child: Text('common.save'.tr()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (save == true) {
    final sortedDays = days.toList()..sort();
    await c.platform.upsertAlarm(
      existing != null
          ? existing.editedByUser(
              hour: time.hour,
              minute: time.minute,
              days: sortedDays,
              label: label.text.trim(),
              enabled: true,
              snoozeMinutes: snooze,
              date: date,
              clearDate: date == null,
            )
          : AlarmSpec(
              id: DateTime.now().microsecondsSinceEpoch.toString(),
              hour: time.hour,
              minute: time.minute,
              days: sortedDays,
              label: label.text.trim(),
              enabled: true,
              snoozeMinutes: snooze,
              date: sortedDays.isEmpty ? date : null,
            ),
    );
    await c.refresh();
  }
}

/// Silences every alarm for a while (e.g. while away) without deleting them; HA can do the same.
class _MuteCard extends StatelessWidget {
  const _MuteCard({required this.controller});
  final AppController controller;

  Future<void> _toggle(BuildContext context, bool on) async {
    final p = controller.platform;
    if (!on) {
      await p.setAlarmsMuted();
    } else {
      final choice = await showModalBottomSheet<Duration?>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('alarms.mute_for'.tr()),
                titleTextStyle: Theme.of(ctx).textTheme.titleMedium,
              ),
              ListTile(
                title: Text('alarms.mute_day'.tr()),
                onTap: () => Navigator.pop(ctx, const Duration(days: 1)),
              ),
              ListTile(
                title: Text('alarms.mute_week'.tr()),
                onTap: () => Navigator.pop(ctx, const Duration(days: 7)),
              ),
              ListTile(
                title: Text('alarms.mute_forever'.tr()),
                onTap: () => Navigator.pop(ctx, Duration.zero),
              ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      await p.setAlarmsMuted(
        until: choice == Duration.zero ? null : DateTime.now().add(choice),
        forever: choice == Duration.zero,
      );
    }
    await controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = controller.status;
    final until = s.alarmsMutedUntil;
    return GroupCard(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_paused_outlined),
          title: Text('alarms.mute'.tr()),
          subtitle: Text(
            !s.alarmsMuted
                ? 'alarms.mute_desc'.tr()
                : until == null
                ? 'alarms.muted_forever'.tr()
                : 'alarms.muted_until'.tr(
                    args: [
                      DateFormat.MMMEd(context.locale.toString())
                          .add_Hm()
                          .format(DateTime.fromMillisecondsSinceEpoch(until)),
                    ],
                  ),
          ),
          value: s.alarmsMuted,
          onChanged: (v) => _toggle(context, v),
        ),
      ],
    );
  }
}

/// "Fri 27/11" / "Fr 27.11." for a one-shot on a fixed day; with the year when it is not this year.
String _onDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final args = {
    'weekday': _dayNames()[d.weekday - 1],
    'day': '${d.day}',
    'month': '${d.month}',
  };
  if (d.year != DateTime.now().year) {
    return 'alarms.on_date_year'.tr(namedArgs: {...args, 'year': '${d.year}'});
  }
  return 'alarms.on_date'.tr(namedArgs: args);
}
