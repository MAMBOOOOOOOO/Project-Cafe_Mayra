import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

/// Shared time-range picker input for branch operational hours
/// (`HH.mm - HH.mm WIB/WITA/WIT`).
class OperationalHoursField extends StatefulWidget {
  const OperationalHoursField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Jam Operasional',
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  static ({TimeOfDay open, TimeOfDay close, String zone}) parseHours(
    String raw,
  ) {
    final match = RegExp(
      r'(\d{1,2})[.:](\d{2})\s*[-–—]\s*(\d{1,2})[.:](\d{2})(?:\s+(WIB|WITA|WIT))?',
      caseSensitive: false,
    ).firstMatch(raw.trim());
    if (match == null) {
      return (
        open: const TimeOfDay(hour: 8, minute: 0),
        close: const TimeOfDay(hour: 22, minute: 0),
        zone: 'WIB',
      );
    }
    final openH = (int.tryParse(match.group(1)!) ?? 8).clamp(0, 23);
    final openM = (int.tryParse(match.group(2)!) ?? 0).clamp(0, 59);
    final closeH = (int.tryParse(match.group(3)!) ?? 22).clamp(0, 23);
    final closeM = (int.tryParse(match.group(4)!) ?? 0).clamp(0, 59);
    final zone = (match.group(5) ?? 'WIB').toUpperCase();
    return (
      open: TimeOfDay(hour: openH, minute: openM),
      close: TimeOfDay(hour: closeH, minute: closeM),
      zone: zone,
    );
  }

  static String formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}.${time.minute.toString().padLeft(2, '0')}';

  static String formatRange(TimeOfDay open, TimeOfDay close, String zone) =>
      '${formatTime(open)} - ${formatTime(close)} $zone';

  @override
  State<OperationalHoursField> createState() => _OperationalHoursFieldState();
}

class _OperationalHoursFieldState extends State<OperationalHoursField> {
  late TimeOfDay _open;
  late TimeOfDay _close;
  late String _zone;

  @override
  void initState() {
    super.initState();
    _syncFromValue(widget.value);
  }

  @override
  void didUpdateWidget(covariant OperationalHoursField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _syncFromValue(widget.value);
    }
  }

  void _syncFromValue(String raw) {
    final parsed = OperationalHoursField.parseHours(raw);
    _open = parsed.open;
    _close = parsed.close;
    _zone = parsed.zone;
  }

  void _emit() {
    widget.onChanged(OperationalHoursField.formatRange(_open, _close, _zone));
  }

  Future<void> _pickTime({required bool isOpen}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isOpen ? _open : _close,
      helpText: isOpen ? 'Pilih Jam Buka Cabang' : 'Pilih Jam Tutup Cabang',
      confirmText: 'Pilih',
      cancelText: 'Batal',
      builder: (ctx, child) {
        return MediaQuery(
          data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (isOpen) {
        _open = picked;
      } else {
        _close = picked;
      }
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: widget.label,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _TimeSlotButton(
              caption: 'Buka',
              timeLabel: OperationalHoursField.formatTime(_open),
              tooltip: 'Pilih jam buka',
              onTap: () => _pickTime(isOpen: true),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '-',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: PosColors.mutedText,
              ),
            ),
          ),
          Expanded(
            child: _TimeSlotButton(
              caption: 'Tutup',
              timeLabel: OperationalHoursField.formatTime(_close),
              tooltip: 'Pilih jam tutup',
              onTap: () => _pickTime(isOpen: false),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: PosColors.softCream,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PosColors.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _zone,
                isDense: true,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                ),
                items: const [
                  DropdownMenuItem(value: 'WIB', child: Text('WIB')),
                  DropdownMenuItem(value: 'WITA', child: Text('WITA')),
                  DropdownMenuItem(value: 'WIT', child: Text('WIT')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _zone = v);
                  _emit();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeSlotButton extends StatelessWidget {
  const _TimeSlotButton({
    required this.caption,
    required this.timeLabel,
    required this.tooltip,
    required this.onTap,
  });

  final String caption;
  final String timeLabel;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: PosColors.softCream,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: PosColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        caption,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: PosColors.mutedText,
                        ),
                      ),
                      Text(
                        timeLabel,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: PosColors.espresso,
                        ),
                      ),
                    ],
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
