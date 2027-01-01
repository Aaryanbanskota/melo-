import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Sleek 3-column Month / Day / Year scroll-wheel picker that computes age (1–120).
class BirthdayAgePicker extends StatefulWidget {
  const BirthdayAgePicker({
    super.key,
    required this.onAgeChanged,
    this.initialAge = 20,
  });

  final ValueChanged<int> onAgeChanged;
  final int initialAge;

  @override
  State<BirthdayAgePicker> createState() => _BirthdayAgePickerState();
}

class _BirthdayAgePickerState extends State<BirthdayAgePicker> {
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late final int _currentYear;
  late final List<int> _years;
  late int _selectedMonth; // 1..12
  late int _selectedDay; // 1..31
  late int _selectedYear;

  late final FixedExtentScrollController _monthCtrl;
  late final FixedExtentScrollController _dayCtrl;
  late final FixedExtentScrollController _yearCtrl;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _currentYear = now.year;
    _years = List<int>.generate(120, (i) => _currentYear - 1 - i);

    final clampedAge = widget.initialAge.clamp(1, 120);
    _selectedYear = (_currentYear - clampedAge).clamp(
      _years.last,
      _years.first,
    );
    _selectedMonth = now.month;
    _selectedDay = now.day.clamp(1, _daysInMonth(_selectedYear, _selectedMonth));

    _monthCtrl = FixedExtentScrollController(initialItem: _selectedMonth - 1);
    _dayCtrl = FixedExtentScrollController(initialItem: _selectedDay - 1);
    _yearCtrl = FixedExtentScrollController(
      initialItem: _years.indexOf(_selectedYear).clamp(0, _years.length - 1),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onAgeChanged(_computeAge());
    });
  }

  @override
  void dispose() {
    _monthCtrl.dispose();
    _dayCtrl.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  int _computeAge() {
    final now = DateTime.now();
    var age = now.year - _selectedYear;
    if (now.month < _selectedMonth ||
        (now.month == _selectedMonth && now.day < _selectedDay)) {
      age--;
    }
    return age.clamp(1, 120);
  }

  void _notify() {
    final maxDay = _daysInMonth(_selectedYear, _selectedMonth);
    if (_selectedDay > maxDay) {
      _selectedDay = maxDay;
      _dayCtrl.jumpToItem(_selectedDay - 1);
    }
    setState(() {});
    widget.onAgeChanged(_computeAge());
  }

  @override
  Widget build(BuildContext context) {
    final maxDays = _daysInMonth(_selectedYear, _selectedMonth);
    final age = _computeAge();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 150,
          decoration: BoxDecoration(
            color: const Color(0xFF2A2A2A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF3A3A3A)),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: CupertinoPicker(
                  scrollController: _monthCtrl,
                  itemExtent: 38,
                  onSelectedItemChanged: (idx) {
                    _selectedMonth = idx + 1;
                    _notify();
                  },
                  children: _months
                      .map(
                        (m) => Center(
                          child: Text(
                            m,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              Expanded(
                flex: 2,
                child: CupertinoPicker(
                  scrollController: _dayCtrl,
                  itemExtent: 38,
                  onSelectedItemChanged: (idx) {
                    _selectedDay = idx + 1;
                    _notify();
                  },
                  children: List.generate(
                    maxDays,
                    (i) => Center(
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: CupertinoPicker(
                  scrollController: _yearCtrl,
                  itemExtent: 38,
                  onSelectedItemChanged: (idx) {
                    _selectedYear = _years[idx];
                    _notify();
                  },
                  children: _years
                      .map(
                        (y) => Center(
                          child: Text(
                            '$y',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF1DB954).withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Age: $age years old',
              style: const TextStyle(
                color: Color(0xFF1DB954),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
