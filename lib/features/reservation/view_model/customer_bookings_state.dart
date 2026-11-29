import 'package:equatable/equatable.dart';
import 'package:cospace_customer/features/reservation/model/booking_model.dart';

enum BookingActionStatus { initial, loading, success, failure }

class CustomerBookingsState extends Equatable {
  final List<BookingModel> bookings;
  final bool isLoading;
  final BookingActionStatus actionStatus;
  final String? errorMessage;
  final String? successMessage;

  const CustomerBookingsState({
    this.bookings = const [],
    this.isLoading = true,
    this.actionStatus = BookingActionStatus.initial,
    this.errorMessage,
    this.successMessage,
  });

  CustomerBookingsState copyWith({
    List<BookingModel>? bookings,
    bool? isLoading,
    BookingActionStatus? actionStatus,
    String? errorMessage,
    String? successMessage,
    bool clearMessages = false,
  }) {
    return CustomerBookingsState(
      bookings: bookings ?? this.bookings,
      isLoading: isLoading ?? this.isLoading,
      actionStatus: actionStatus ?? this.actionStatus,
      errorMessage: clearMessages ? null : (errorMessage ?? this.errorMessage),
      successMessage:
          clearMessages ? null : (successMessage ?? this.successMessage),
    );
  }

  @override
  List<Object?> get props => [
        bookings,
        isLoading,
        actionStatus,
        errorMessage,
        successMessage,
      ];
}
