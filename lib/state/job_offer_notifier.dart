
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/job_offer_repository.dart';
import '../models/job_offer.dart';

// ======================================================
// FINPLAN - JOB OFFER RIVERPOD STATE MANAGEMENT
// ======================================================
//
// Mengelola:
// - Memuat tawaran kerja
// - Menambahkan tawaran
// - Memperbarui tawaran
// - Mengarsipkan tawaran
// - Memulihkan tawaran
// - Menghapus tawaran
// - Memeringkat tawaran
//
// Menggunakan Riverpod Notifier.
// Tidak menggunakan ChangeNotifier atau setState.
//
// Repository tetap menggunakan format penyimpanan lama.
// ======================================================

// ======================================================
// REPOSITORY PROVIDER
// ======================================================

final jobOfferRepositoryProvider =
    Provider<JobOfferRepository>((ref) {
  return JobOfferRepository();
});

// ======================================================
// JOB OFFERS STATE
// ======================================================

class JobOffersState {
  const JobOffersState({
    this.offers = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.hasLoaded = false,
    this.errorMessage,
  });

  final List<JobOffer> offers;
  final bool isLoading;
  final bool isSaving;
  final bool hasLoaded;
  final String? errorMessage;

  bool get isBusy => isLoading || isSaving;

  bool get hasError => errorMessage != null;

  // ====================================================
  // LIST TAWARAN
  // ====================================================

  List<JobOffer> get allOffers {
    return List<JobOffer>.unmodifiable(offers);
  }

  List<JobOffer> get activeOffers {
    return List<JobOffer>.unmodifiable(
      offers.where((offer) => !offer.isArchived),
    );
  }

  List<JobOffer> get archivedOffers {
    return List<JobOffer>.unmodifiable(
      offers.where((offer) => offer.isArchived),
    );
  }

  // ====================================================
  // COUNTERS
  // ====================================================

  int get totalOffers => offers.length;

  int get activeCount {
    return offers.where(
      (offer) => !offer.isArchived,
    ).length;
  }

  int get archivedCount {
    return offers.where(
      (offer) => offer.isArchived,
    ).length;
  }

  int get evaluatedOffersCount {
    return offers.where((offer) {
      return !offer.isArchived &&
          offer.worthScore != null;
    }).length;
  }

  bool get hasActiveOffers => activeCount > 0;

  bool get hasArchivedOffers => archivedCount > 0;

  // ====================================================
  // RANKING
  // ====================================================

  List<JobOffer> get rankedActiveOffers {
    return List<JobOffer>.unmodifiable(
      JobOffer.rankOffers(activeOffers),
    );
  }

  List<JobOffer> get rankedAllOffers {
    return List<JobOffer>.unmodifiable(
      JobOffer.rankOffers(allOffers),
    );
  }

  JobOffer? get bestRatedOffer {
    for (final offer in rankedActiveOffers) {
      if (offer.worthScore != null) {
        return offer;
      }
    }

    return null;
  }

  double? get averageWorthScore {
    final evaluated = activeOffers.where(
      (offer) => offer.worthScore != null,
    );

    var total = 0.0;
    var count = 0;

    for (final offer in evaluated) {
      total += offer.worthScore!;
      count++;
    }

    if (count == 0) return null;

    return total / count;
  }

  // ====================================================
  // FIND & FILTER
  // ====================================================

  JobOffer? findOfferById(String id) {
    for (final offer in offers) {
      if (offer.id == id) {
        return offer;
      }
    }

    return null;
  }

  List<JobOffer> offersByCompany(
    String company, {
    bool includeArchived = false,
  }) {
    final query = company.trim().toLowerCase();

    final source = includeArchived
        ? allOffers
        : activeOffers;

    if (query.isEmpty) return source;

    return List<JobOffer>.unmodifiable(
      source.where(
        (offer) => offer.company
            .toLowerCase()
            .contains(query),
      ),
    );
  }

  List<JobOffer> offersByVerdict(
    JobWorthVerdict verdict, {
    bool includeArchived = false,
  }) {
    final source = includeArchived
        ? allOffers
        : activeOffers;

    return List<JobOffer>.unmodifiable(
      source.where(
        (offer) => offer.worthVerdict == verdict,
      ),
    );
  }

  // ====================================================
  // COPY WITH
  // ====================================================

  JobOffersState copyWith({
    List<JobOffer>? offers,
    bool? isLoading,
    bool? isSaving,
    bool? hasLoaded,
    String? errorMessage,
    bool clearError = false,
  }) {
    return JobOffersState(
      offers: offers == null
          ? this.offers
          : List<JobOffer>.unmodifiable(offers),
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      hasLoaded: hasLoaded ?? this.hasLoaded,
      errorMessage: clearError
          ? null
          : errorMessage ?? this.errorMessage,
    );
  }
}

// ======================================================
// RIVERPOD PROVIDER
// ======================================================

final jobOffersProvider =
    NotifierProvider<JobOffersNotifier, JobOffersState>(
  JobOffersNotifier.new,
);

// ======================================================
// JOB OFFERS NOTIFIER
// ======================================================

class JobOffersNotifier extends Notifier<JobOffersState> {
  Future<void> _operationQueue = Future<void>.value();

  bool _disposed = false;

  JobOfferRepository get _repository {
    return ref.read(jobOfferRepositoryProvider);
  }

  @override
  JobOffersState build() {
    _disposed = false;

    ref.onDispose(() {
      _disposed = true;
    });

    return const JobOffersState();
  }

  // ====================================================
  // SERIALIZED OPERATIONS
  // ====================================================

  Future<T> _runExclusive<T>(
    Future<T> Function() operation,
  ) {
    final completer = Completer<T>();

    _operationQueue = _operationQueue.then((_) async {
      try {
        final result = await operation();

        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  // ====================================================
  // ERROR HANDLING
  // ====================================================

  String _describeError(Object error) {
    if (error is JobOfferRepositoryException) {
      return error.message;
    }

    if (error is ArgumentError) {
      return error.message?.toString() ??
          'Data tawaran kerja tidak valid.';
    }

    if (error is StateError) {
      return error.message;
    }

    return 'Terjadi kesalahan saat memproses '
        'tawaran kerja: $error';
  }

  void clearError() {
    if (_disposed) return;

    state = state.copyWith(clearError: true);
  }

  // ====================================================
  // INITIALIZE
  // ====================================================

  Future<bool> initialize() {
    return loadOffers();
  }

  // ====================================================
  // LOAD OFFERS
  // ====================================================

  Future<bool> loadOffers() {
    return _runExclusive(() async {
      if (_disposed) return false;

      state = state.copyWith(
        isLoading: true,
        clearError: true,
      );

      try {
        final offers = await _repository.loadOffers(
          includeArchived: true,
        );

        if (_disposed) return false;

        state = state.copyWith(
          offers: offers,
          hasLoaded: true,
          clearError: true,
        );

        return true;
      } catch (error) {
        if (!_disposed) {
          state = state.copyWith(
            errorMessage: _describeError(error),
          );
        }

        return false;
      } finally {
        if (!_disposed) {
          state = state.copyWith(
            isLoading: false,
          );
        }
      }
    });
  }

  // ====================================================
  // REFRESH
  // ====================================================

  Future<bool> refresh() {
    return loadOffers();
  }

  // ====================================================
  // MUTATION HELPER
  // ====================================================

  Future<bool> _performMutation(
    Future<void> Function() operation,
  ) {
    return _runExclusive(() async {
      if (_disposed) return false;

      state = state.copyWith(
        isSaving: true,
        clearError: true,
      );

      try {
        await operation();

        // Muat ulang dari repository agar seluruh
        // perubahan dan arsip selalu sinkron.
        final refreshed = await _repository.loadOffers(
          includeArchived: true,
        );

        if (_disposed) return false;

        state = state.copyWith(
          offers: refreshed,
          hasLoaded: true,
          clearError: true,
        );

        return true;
      } catch (error) {
        if (!_disposed) {
          state = state.copyWith(
            errorMessage: _describeError(error),
          );
        }

        return false;
      } finally {
        if (!_disposed) {
          state = state.copyWith(
            isSaving: false,
          );
        }
      }
    });
  }

  // ====================================================
  // CREATE
  // ====================================================

  Future<bool> createOffer(JobOffer offer) {
    return _performMutation(() async {
      await _repository.createOffer(offer);
    });
  }

  // ====================================================
  // UPDATE
  // ====================================================

  Future<bool> updateOffer(JobOffer offer) {
    return _performMutation(() async {
      await _repository.updateOffer(offer);
    });
  }

  // ====================================================
  // SAVE OR UPDATE
  // ====================================================

  Future<bool> saveOffer(JobOffer offer) {
    return _performMutation(() async {
      await _repository.saveOffer(offer);
    });
  }

  // ====================================================
  // ARCHIVE
  // ====================================================

  Future<bool> archiveOffer(String id) {
    return _performMutation(() async {
      await _repository.archiveOffer(id);
    });
  }

  // ====================================================
  // RESTORE
  // ====================================================

  Future<bool> restoreOffer(String id) {
    return _performMutation(() async {
      await _repository.restoreOffer(id);
    });
  }

  // ====================================================
  // DELETE
  // ====================================================

  Future<bool> deleteOffer(String id) {
    return _performMutation(() async {
      final deleted = await _repository.deleteOffer(id);

      if (!deleted) {
        throw StateError(
          'Tawaran kerja yang ingin dihapus '
          'tidak ditemukan.',
        );
      }
    });
  }

  // ====================================================
  // FIND OFFER
  // ====================================================

  JobOffer? findOfferById(String id) {
    return state.findOfferById(id);
  }

  // ====================================================
  // FILTER HELPERS
  // ====================================================

  List<JobOffer> offersByCompany(
    String company, {
    bool includeArchived = false,
  }) {
    return state.offersByCompany(
      company,
      includeArchived: includeArchived,
    );
  }

  List<JobOffer> offersByVerdict(
    JobWorthVerdict verdict, {
    bool includeArchived = false,
  }) {
    return state.offersByVerdict(
      verdict,
      includeArchived: includeArchived,
    );
  }
}
