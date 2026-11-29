import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:cospace_customer/core/constants/app_colors.dart';
import 'package:cospace_customer/core/constants/app_constants.dart';
import 'package:cospace_customer/core/constants/app_sizes.dart';
import 'package:cospace_customer/features/auth/view_model/auth_cubit.dart';
import 'package:cospace_customer/features/auth/view_model/auth_state.dart';
import 'package:cospace_customer/features/reservation/model/booking_model.dart';
import 'package:cospace_customer/features/reservation/view_model/customer_bookings_cubit.dart';
import 'package:cospace_customer/features/reservation/view_model/customer_bookings_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class EditBookingSheet extends StatefulWidget {
  final BookingModel booking;

  const EditBookingSheet({super.key, required this.booking});

  static Future<void> show(BuildContext context, BookingModel booking) {
    final cubit = context.read<CustomerBookingsCubit>();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BlocProvider.value(
        value: cubit,
        child: EditBookingSheet(booking: booking),
      ),
    );
  }

  @override
  State<EditBookingSheet> createState() => _EditBookingSheetState();
}

class _EditBookingSheetState extends State<EditBookingSheet> {
  late int _seatsCount;
  late String _selectedDate;
  late String _selectedTimeSlot;
  bool _isRescheduling = false;

  @override
  void initState() {
    super.initState();
    _seatsCount = widget.booking.seatsCount;
    _selectedDate = widget.booking.date;
    _selectedTimeSlot = widget.booking.timeSlot;
  }

  bool get _hasSeatsChanged => _seatsCount != widget.booking.seatsCount;
  bool get _hasSlotChanged =>
      _selectedDate != widget.booking.date ||
      _selectedTimeSlot != widget.booking.timeSlot;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_selectedDate) ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  void _onSave(BuildContext context) {
    final cubit = context.read<CustomerBookingsCubit>();
    final nav = Navigator.of(context);
    final authState = context.read<AuthCubit>().state;
    final customerName = authState is AuthAuthenticated
        ? authState.user.fullName
        : null;

    if (_hasSlotChanged) {
      // Reschedule slot atomically
      cubit
          .reschedule(
        oldBooking: widget.booking,
        newDate: _selectedDate,
        newTimeSlot: _selectedTimeSlot,
        newSeats: _seatsCount,
        customerName: customerName,
      )
          .then((_) {
        if (mounted) nav.pop();
      });
    } else if (_hasSeatsChanged) {
      // Pure Partial Update: sending ONLY seatsCount
      cubit
          .updateSeatsCount(
        booking: widget.booking,
        newSeats: _seatsCount,
        customerName: customerName,
      )
          .then((_) {
        if (mounted) nav.pop();
      });
    } else {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final onSurface =
        isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface;

    return BlocConsumer<CustomerBookingsCubit, CustomerBookingsState>(
      listener: (context, state) {
        if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.errorMessage!),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      },
      builder: (context, state) {
        final isLoading = state.actionStatus == BookingActionStatus.loading;

        return Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppSizes.r24)),
          ),
          padding: EdgeInsets.only(
            left: AppSizes.p20,
            right: AppSizes.p20,
            top: AppSizes.v20,
            bottom: MediaQuery.of(context).viewInsets.bottom + AppSizes.v24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header Handle
                Center(
                  child: Container(
                    width: 40.w,
                    height: 4.h,
                    margin: EdgeInsets.only(bottom: AppSizes.v16),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),

                // Title
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'تعديل الحجز (Partial Update)',
                      style: TextStyle(
                        fontSize: 18.sp,
                        fontWeight: FontWeight.bold,
                        color: onSurface,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                SizedBox(height: AppSizes.v12),

                // Venue & Room Summary Card
                Container(
                  padding: EdgeInsets.all(AppSizes.p12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurfaceContainerHighest : AppColors.lightSurfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppSizes.r12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.meeting_room_outlined, color: Theme.of(context).primaryColor, size: 28.sp),
                      SizedBox(width: AppSizes.p12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.booking.venueName,
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.bold,
                                color: onSurface,
                              ),
                            ),
                            Text(
                              'غرفة رقم ${widget.booking.roomNumber}',
                              style: TextStyle(
                                fontSize: 13.sp,
                                color: onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: AppSizes.v20),

                // 1. Edit Seats Count (Pure Partial Update)
                Text(
                  'عدد المقاعد / الضيوف (Partial Update للحقل فقط):',
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                  ),
                ),
                SizedBox(height: AppSizes.v8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.remove),
                      onPressed: _seatsCount > AppConstants.minSeatsPerRoom
                          ? () => setState(() => _seatsCount--)
                          : null,
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: AppSizes.p24),
                      child: Text(
                        '$_seatsCount مقاعد',
                        style: TextStyle(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.bold,
                          color: onSurface,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add),
                      onPressed: _seatsCount < AppConstants.maxSeatsPerRoom
                          ? () => setState(() => _seatsCount++)
                          : null,
                    ),
                  ],
                ),
                SizedBox(height: AppSizes.v16),

                // Divider
                Divider(color: onSurface.withValues(alpha: 0.1)),
                SizedBox(height: AppSizes.v12),

                // 2. Reschedule Date & Time
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'تعديل موعد الحجز (Reschedule)',
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    Switch(
                      value: _isRescheduling,
                      onChanged: (val) {
                        setState(() {
                          _isRescheduling = val;
                          if (!val) {
                            _selectedDate = widget.booking.date;
                            _selectedTimeSlot = widget.booking.timeSlot;
                          }
                        });
                      },
                    ),
                  ],
                ),

                if (_isRescheduling) ...[
                  SizedBox(height: AppSizes.v12),
                  // Date Picker Button
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.r12),
                      side: BorderSide(
                        color: onSurface.withValues(alpha: 0.2),
                      ),
                    ),
                    leading: const Icon(Icons.calendar_today_outlined),
                    title: Text('تاريخ الحجز: $_selectedDate'),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: _pickDate,
                  ),
                  SizedBox(height: AppSizes.v16),

                  Text(
                    'الفترة الزمنية:',
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                  SizedBox(height: AppSizes.v8),
                  Wrap(
                    spacing: 8.w,
                    runSpacing: 8.h,
                    children: AppConstants.dailyFixedTimeSlots.map((slot) {
                      final isSelected = slot == _selectedTimeSlot;
                      return ChoiceChip(
                        label: Text(slot),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _selectedTimeSlot = slot);
                          }
                        },
                      );
                    }).toList(),
                  ),
                ],

                SizedBox(height: AppSizes.v24),

                // Save Button
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.r12),
                    ),
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: (_hasSeatsChanged || _hasSlotChanged) && !isLoading
                      ? () => _onSave(context)
                      : null,
                  child: isLoading
                      ? SizedBox(
                          height: 20.h,
                          width: 20.h,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _hasSlotChanged
                              ? 'تأكيد نقل الموعد'
                              : 'تحديث عدد المقاعد (Partial Update)',
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
