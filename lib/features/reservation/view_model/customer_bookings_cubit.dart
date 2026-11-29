import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cospace_customer/core/services/vendor_notification_dispatcher.dart';
import 'package:cospace_customer/features/reservation/model/booking_model.dart';
import 'package:cospace_customer/features/reservation/model/reservation_repository.dart';
import 'package:cospace_customer/features/reservation/view_model/customer_bookings_state.dart';

/// Cubit managing a customer's personal bookings, cancellation, and partial updates.
class CustomerBookingsCubit extends Cubit<CustomerBookingsState> {
  final ReservationRepository _repository;
  final VendorNotificationDispatcher _notificationDispatcher;
  StreamSubscription<List<BookingModel>>? _subscription;

  CustomerBookingsCubit({
    ReservationRepository? repository,
    VendorNotificationDispatcher? notificationDispatcher,
  })  : _repository = repository ?? ReservationRepository(),
        _notificationDispatcher =
            notificationDispatcher ?? VendorNotificationDispatcher.instance,
        super(const CustomerBookingsState());

  /// Starts listening to real-time bookings for the logged-in customer.
  void watchBookings(String customerId) {
    if (customerId.isEmpty) {
      emit(state.copyWith(isLoading: false, bookings: const []));
      return;
    }
    _subscription?.cancel();
    emit(state.copyWith(isLoading: true));
    _subscription = _repository.watchCustomerBookings(customerId: customerId).listen(
      (bookings) {
        emit(state.copyWith(
          bookings: bookings,
          isLoading: false,
        ));
      },
      onError: (e) {
        emit(state.copyWith(
          isLoading: false,
          errorMessage: 'فشل تحميل الحجوزات: $e',
        ));
      },
    );
  }

  /// Cancels booking via Partial Update and notifies vendor.
  Future<void> cancelBooking(
    BookingModel booking, {
    String? customerName,
  }) async {
    emit(state.copyWith(
      actionStatus: BookingActionStatus.loading,
      clearMessages: true,
    ));
    try {
      await _repository.cancelBooking(booking.id);

      // Dispatch cancellation alert to Vendor app
      await _notificationDispatcher.dispatchCancellationNotification(
        venueId: booking.venueId,
        venueName: booking.venueName,
        customerName: customerName ?? booking.customerId,
        roomNumber: booking.roomNumber,
        reservationDate: booking.date,
        timeSlot: booking.timeSlot,
      );

      emit(state.copyWith(
        actionStatus: BookingActionStatus.success,
        successMessage: 'تم إلغاء الحجز بنجاح',
      ));
    } catch (e) {
      emit(state.copyWith(
        actionStatus: BookingActionStatus.failure,
        errorMessage: 'فشل إلغاء الحجز: $e',
      ));
    }
  }

  /// Updates seats count via Partial Update and notifies vendor.
  Future<void> updateSeatsCount({
    required BookingModel booking,
    required int newSeats,
    String? customerName,
  }) async {
    emit(state.copyWith(
      actionStatus: BookingActionStatus.loading,
      clearMessages: true,
    ));
    try {
      await _repository.updateBookingSeats(
        bookingId: booking.id,
        newSeatsCount: newSeats,
      );

      // Dispatch seats update alert to Vendor app
      await _notificationDispatcher.dispatchSeatsUpdateNotification(
        venueId: booking.venueId,
        venueName: booking.venueName,
        customerName: customerName ?? booking.customerId,
        roomNumber: booking.roomNumber,
        oldSeats: booking.seatsCount,
        newSeats: newSeats,
        reservationDate: booking.date,
        timeSlot: booking.timeSlot,
      );

      emit(state.copyWith(
        actionStatus: BookingActionStatus.success,
        successMessage: 'تم تعديل عدد المقاعد بنجاح',
      ));
    } catch (e) {
      emit(state.copyWith(
        actionStatus: BookingActionStatus.failure,
        errorMessage: 'فشل تعديل المقاعد: $e',
      ));
    }
  }

  /// Reschedules booking to new date & slot atomically and notifies vendor.
  Future<void> reschedule({
    required BookingModel oldBooking,
    required String newDate,
    required String newTimeSlot,
    int? newSeats,
    String? customerName,
  }) async {
    emit(state.copyWith(
      actionStatus: BookingActionStatus.loading,
      clearMessages: true,
    ));
    try {
      await _repository.rescheduleBooking(
        oldBooking: oldBooking,
        newDate: newDate,
        newTimeSlot: newTimeSlot,
        newSeatsCount: newSeats,
      );

      // Dispatch reschedule alert to Vendor app
      await _notificationDispatcher.dispatchRescheduleNotification(
        venueId: oldBooking.venueId,
        venueName: oldBooking.venueName,
        customerName: customerName ?? oldBooking.customerId,
        roomNumber: oldBooking.roomNumber,
        oldDate: oldBooking.date,
        newDate: newDate,
        oldTimeSlot: oldBooking.timeSlot,
        newTimeSlot: newTimeSlot,
      );

      emit(state.copyWith(
        actionStatus: BookingActionStatus.success,
        successMessage: 'تم تعديل ميعاد الحجز بنجاح',
      ));
    } on SlotAlreadyBookedException {
      emit(state.copyWith(
        actionStatus: BookingActionStatus.failure,
        errorMessage: 'هذا الميعاد محجوز بالفعل! يرجى اختيار موعد آخر.',
      ));
    } catch (e) {
      emit(state.copyWith(
        actionStatus: BookingActionStatus.failure,
        errorMessage: 'فشل تعديل الحجز: $e',
      ));
    }
  }

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
