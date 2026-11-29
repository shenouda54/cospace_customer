import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:cospace_customer/core/constants/app_colors.dart';
import 'package:cospace_customer/core/constants/app_sizes.dart';
import 'package:cospace_customer/core/services/firebase_service.dart';
import 'package:cospace_customer/features/auth/view_model/auth_cubit.dart';
import 'package:cospace_customer/features/auth/view_model/auth_state.dart';
import 'package:cospace_customer/features/reservation/model/booking_model.dart';
import 'package:cospace_customer/features/reservation/view_model/customer_bookings_cubit.dart';
import 'package:cospace_customer/features/reservation/view_model/customer_bookings_state.dart';
import 'package:cospace_customer/features/reservation/widgets/edit_booking_sheet.dart';

class MyBookingsScreen extends StatelessWidget {
  const MyBookingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Obtain logged-in customer ID from AuthCubit or FirebaseService
    final authState = context.read<AuthCubit>().state;
    String customerId = '';
    if (authState is AuthAuthenticated) {
      customerId = authState.user.uid;
    } else {
      customerId = FirebaseService.instance.currentUser?.uid ?? '';
    }

    return BlocProvider(
      create: (context) => CustomerBookingsCubit()..watchBookings(customerId),
      child: const _MyBookingsView(),
    );
  }
}

class _MyBookingsView extends StatelessWidget {
  const _MyBookingsView();

  void _confirmCancel(BuildContext context, BookingModel booking) {
    final cubit = context.read<CustomerBookingsCubit>();
    final authState = context.read<AuthCubit>().state;
    final customerName = authState is AuthAuthenticated
        ? authState.user.fullName
        : null;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الحجز'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('هل أنت متأكد من رغبتك في إلغاء حجز ${booking.venueName}؟'),
            SizedBox(height: 8.h),
            Text(
              'سيتم تطبيق Partial Update وتحديث حقل الحالة إلى ملغي فقط دون فقدان بيانات الحجز.',
              style: TextStyle(
                fontSize: 12.sp,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              cubit.cancelBooking(booking, customerName: customerName);
            },
            child: const Text('تأكيد الإلغاء'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface =
        isDark ? AppColors.darkOnSurface : AppColors.lightOnSurface;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حجوزاتي'),
        centerTitle: true,
      ),
      body: BlocConsumer<CustomerBookingsCubit, CustomerBookingsState>(
        listener: (context, state) {
          if (state.successMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.successMessage!),
                backgroundColor: Colors.green.shade700,
              ),
            );
          }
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
          if (state.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state.bookings.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.event_busy_outlined,
                    size: 64.sp,
                    color: onSurface.withValues(alpha: 0.4),
                  ),
                  SizedBox(height: AppSizes.v16),
                  Text(
                    'لا توجد حجوزات حتى الآن',
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w600,
                      color: onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: EdgeInsets.symmetric(
              horizontal: AppSizes.p16,
              vertical: AppSizes.v16,
            ),
            itemCount: state.bookings.length,
            separatorBuilder: (context, index) => SizedBox(height: AppSizes.v12),
            itemBuilder: (context, index) {
              final booking = state.bookings[index];
              final isCancelled = booking.isCancelled;

              return Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSizes.r16),
                  side: BorderSide(
                    color: isCancelled
                        ? Colors.red.withValues(alpha: 0.3)
                        : (isDark
                            ? AppColors.darkOutline.withValues(alpha: 0.2)
                            : AppColors.lightOutline.withValues(alpha: 0.5)),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(AppSizes.p16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Row: Venue Name & Status Chip
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              booking.venueName,
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.bold,
                                color: onSurface,
                                decoration: isCancelled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10.w,
                              vertical: 4.h,
                            ),
                            decoration: BoxDecoration(
                              color: isCancelled
                                  ? Colors.red.shade100
                                  : Colors.green.shade100,
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                            child: Text(
                              isCancelled ? 'ملغي' : 'مؤكد',
                              style: TextStyle(
                                fontSize: 12.sp,
                                fontWeight: FontWeight.bold,
                                color: isCancelled
                                    ? Colors.red.shade900
                                    : Colors.green.shade900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: AppSizes.v8),

                      // Details: Room, Seats, Date, Time Slot
                      Wrap(
                        spacing: 12.w,
                        runSpacing: 6.h,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.meeting_room,
                                  size: 16.sp,
                                  color: Theme.of(context).primaryColor),
                              SizedBox(width: 4.w),
                              Text(
                                'غرفة ${booking.roomNumber}',
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: onSurface.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.people_outline,
                                  size: 16.sp,
                                  color: Theme.of(context).primaryColor),
                              SizedBox(width: 4.w),
                              Text(
                                '${booking.seatsCount} مقاعد',
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: onSurface.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.calendar_today_outlined,
                                  size: 16.sp,
                                  color: Theme.of(context).primaryColor),
                              SizedBox(width: 4.w),
                              Text(
                                booking.date,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: onSurface.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.access_time,
                                  size: 16.sp,
                                  color: Theme.of(context).primaryColor),
                              SizedBox(width: 4.w),
                              Text(
                                booking.timeSlot,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: onSurface.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      if (!isCancelled) ...[
                        SizedBox(height: AppSizes.v12),
                        const Divider(),
                        SizedBox(height: AppSizes.v4),
                        // Actions: Edit and Cancel Buttons
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.red.shade700,
                              ),
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                              label: const Text('إلغاء الحجز'),
                              onPressed: () => _confirmCancel(context, booking),
                            ),
                            SizedBox(width: AppSizes.p8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).primaryColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppSizes.r8),
                                ),
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('تعديل الحجز'),
                              onPressed: () =>
                                  EditBookingSheet.show(context, booking),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
