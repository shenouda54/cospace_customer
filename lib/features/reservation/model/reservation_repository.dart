import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cospace_customer/core/constants/app_constants.dart';
import 'package:cospace_customer/core/services/firebase_service.dart';
import 'package:cospace_customer/features/reservation/model/booking_model.dart';

/// Thrown when the same room, date, and time slot is already booked.
class SlotAlreadyBookedException implements Exception {
  const SlotAlreadyBookedException();
}

/// Reads and writes the shared `bookings` collection.
class ReservationRepository {
  ReservationRepository({FirebaseService? firebase})
      : _firebase = firebase ?? FirebaseService.instance;

  final FirebaseService _firebase;
  static final List<BookingModel> _localBookings = [];

  /// Books a room with a transaction so two customers cannot take the same slot.
  Future<void> bookRoomInRealTime(BookingModel booking) async {
    if (booking.customerId.isEmpty) {
      throw ArgumentError('Customer must be logged in.');
    }
    if (booking.seatsCount < AppConstants.minSeatsPerRoom ||
        booking.seatsCount > AppConstants.maxSeatsPerRoom) {
      throw ArgumentError('Invalid seat count.');
    }
    if (!AppConstants.dailyFixedTimeSlots.contains(booking.timeSlot)) {
      throw ArgumentError('Invalid time slot.');
    }
    if (booking.roomNumber < 1) {
      throw ArgumentError('Invalid room number.');
    }

    final lockId = booking.uniqueSlotLockId;

    if (!_firebase.isInitialized) {
      final taken = _localBookings.any((item) => item.uniqueSlotLockId == lockId);
      if (taken) throw const SlotAlreadyBookedException();
      _localBookings.add(
        BookingModel(
          id: lockId,
          venueId: booking.venueId,
          venueName: booking.venueName,
          customerId: booking.customerId,
          roomNumber: booking.roomNumber,
          seatsCount: booking.seatsCount,
          date: booking.date,
          timeSlot: booking.timeSlot,
          createdAt: DateTime.now(),
        ),
      );
      return;
    }

    final docRef = _firebase.bookingsRef.doc(lockId);
    await _firebase.firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (snapshot.exists) {
        final data = snapshot.data();
        final status = data?['status'] as String? ?? 'confirmed';
        if (status != 'cancelled') {
          throw const SlotAlreadyBookedException();
        }
      }
      transaction.set(docRef, {
        ...booking.toJson(),
        'id': lockId,
        'status': 'confirmed',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Live bookings for one venue. Date and room are filtered by the cubit.
  Stream<List<BookingModel>> watchVenueBookings({required String venueId}) {
    if (!_firebase.isInitialized) {
      final matches =
          _localBookings.where((item) => item.venueId == venueId).toList();
      return Stream.value(matches);
    }

    return _firebase.bookingsRef
        .where('venueId', isEqualTo: venueId)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => BookingModel.fromJson({...doc.data(), 'id': doc.id}),
              )
              .toList(),
        );
  }

  /// Live bookings for a specific customer, sorted descending by creation time.
  Stream<List<BookingModel>> watchCustomerBookings({required String customerId}) {
    if (!_firebase.isInitialized) {
      final matches = _localBookings
          .where((item) => item.customerId == customerId)
          .toList()
        ..sort((a, b) {
          final aDate = a.createdAt ?? DateTime(2000);
          final bDate = b.createdAt ?? DateTime(2000);
          return bDate.compareTo(aDate);
        });
      return Stream.value(matches);
    }

    return _firebase.bookingsRef
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => BookingModel.fromJson({...doc.data(), 'id': doc.id}))
          .toList();
      list.sort((a, b) {
        final aDate = a.createdAt ?? DateTime(2000);
        final bDate = b.createdAt ?? DateTime(2000);
        return bDate.compareTo(aDate);
      });
      return list;
    });
  }

  /// Cancels a booking using a Partial Update (updating ONLY the status field).
  Future<void> cancelBooking(String bookingId) async {
    if (!_firebase.isInitialized) {
      final index = _localBookings
          .indexWhere((b) => b.id == bookingId || b.uniqueSlotLockId == bookingId);
      if (index != -1) {
        _localBookings[index] =
            _localBookings[index].copyWith(status: 'cancelled');
      }
      return;
    }

    // Partial Update: sends only status & cancelledAt timestamp
    await _firebase.bookingsRef.doc(bookingId).update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
  }

  /// Updates booking seats using a Partial Update (updating ONLY seatsCount).
  Future<void> updateBookingSeats({
    required String bookingId,
    required int newSeatsCount,
  }) async {
    if (newSeatsCount < AppConstants.minSeatsPerRoom ||
        newSeatsCount > AppConstants.maxSeatsPerRoom) {
      throw ArgumentError('Invalid seat count.');
    }

    if (!_firebase.isInitialized) {
      final index = _localBookings
          .indexWhere((b) => b.id == bookingId || b.uniqueSlotLockId == bookingId);
      if (index != -1) {
        _localBookings[index] =
            _localBookings[index].copyWith(seatsCount: newSeatsCount);
      }
      return;
    }

    // Partial Update: sends only seatsCount & updatedAt timestamp
    await _firebase.bookingsRef.doc(bookingId).update({
      'seatsCount': newSeatsCount,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Reschedules a booking atomically to a new date/time slot.
  Future<void> rescheduleBooking({
    required BookingModel oldBooking,
    required String newDate,
    required String newTimeSlot,
    int? newRoomNumber,
    int? newSeatsCount,
  }) async {
    final targetRoom = newRoomNumber ?? oldBooking.roomNumber;
    final targetSeats = newSeatsCount ?? oldBooking.seatsCount;
    final newLockId =
        '${oldBooking.venueId}_room${targetRoom}_${newDate}_$newTimeSlot';

    if (targetSeats < AppConstants.minSeatsPerRoom ||
        targetSeats > AppConstants.maxSeatsPerRoom) {
      throw ArgumentError('Invalid seat count.');
    }
    if (!AppConstants.dailyFixedTimeSlots.contains(newTimeSlot)) {
      throw ArgumentError('Invalid time slot.');
    }

    if (!_firebase.isInitialized) {
      final taken = _localBookings.any((b) =>
          b.uniqueSlotLockId == newLockId &&
          !b.isCancelled &&
          b.id != oldBooking.id);
      if (taken) throw const SlotAlreadyBookedException();

      _localBookings.removeWhere((b) =>
          b.id == oldBooking.id || b.uniqueSlotLockId == oldBooking.uniqueSlotLockId);
      _localBookings.add(
        oldBooking.copyWith(
          id: newLockId,
          roomNumber: targetRoom,
          seatsCount: targetSeats,
          date: newDate,
          timeSlot: newTimeSlot,
          status: 'confirmed',
        ),
      );
      return;
    }

    final oldDocId =
        oldBooking.id.isNotEmpty ? oldBooking.id : oldBooking.uniqueSlotLockId;
    final oldDocRef = _firebase.bookingsRef.doc(oldDocId);
    final newDocRef = _firebase.bookingsRef.doc(newLockId);

    await _firebase.firestore.runTransaction((transaction) async {
      final newSnapshot = await transaction.get(newDocRef);
      if (newSnapshot.exists && oldDocRef.path != newDocRef.path) {
        final status = newSnapshot.data()?['status'] as String? ?? 'confirmed';
        if (status != 'cancelled') {
          throw const SlotAlreadyBookedException();
        }
      }

      if (oldDocRef.path != newDocRef.path) {
        transaction.delete(oldDocRef);
      }

      transaction.set(newDocRef, {
        'id': newLockId,
        'venueId': oldBooking.venueId,
        'venueName': oldBooking.venueName,
        'customerId': oldBooking.customerId,
        'roomNumber': targetRoom,
        'seatsCount': targetSeats,
        'date': newDate,
        'timeSlot': newTimeSlot,
        'status': 'confirmed',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
