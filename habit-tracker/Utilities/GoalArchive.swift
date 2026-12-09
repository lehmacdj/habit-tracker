import CoreData
import Foundation
import OSLog
import SwiftData

/// Archiving hides a goal from the grid without discarding its
/// completions, so restoring one only has to make it visible
/// again and give it a slot in the goal ordering.
enum GoalArchive {
  @MainActor
  static func archive(
    _ goal: Goal,
    in modelContext: ModelContext
  ) throws {
    try modelContext.transaction {
      goal.archivedAt = Date()
    }
  }

  /// Restores an archived goal to the bottom of the grid.
  /// The active goals are renumbered so the restored goal can
  /// never collide with an existing sort order.
  @MainActor
  static func restore(
    _ goal: Goal,
    activeGoals: [Goal],
    in modelContext: ModelContext
  ) throws {
    try modelContext.transaction {
      let ordered = activeGoals
        .filter { $0.id != goal.id }
        .sorted { $0.sortOrder < $1.sortOrder }

      for (index, active) in ordered.enumerated() {
        active.sortOrder = index
      }

      goal.sortOrder = ordered.count
      goal.archivedAt = nil
      goal.isDeleted = false
    }
  }

  /// Gives goals archived only through the legacy `isDeleted`
  /// flag an `archivedAt`, which is what the rest of the app
  /// reads. Runs at launch and after each CloudKit import, since
  /// clients predating `archivedAt` can still sync such goals.
  static func adoptLegacyArchives(
    in modelContext: ModelContext
  ) throws {
    let legacy = try modelContext.fetch(
      FetchDescriptor<Goal>(
        predicate: #Predicate {
          $0.isDeleted && $0.archivedAt == nil
        }
      )
    )
    guard !legacy.isEmpty else { return }

    for goal in legacy {
      goal.archivedAt = Date()
      // Saving writes the getter's false over the stored flag;
      // reasserting it keeps the goal archived for older clients.
      goal.isDeleted = true
    }
    try modelContext.save()
  }

  /// Adopts legacy archives once now and again after every
  /// CloudKit import finishes, each time in a fresh context so
  /// it never saves unrelated pending edits.
  @MainActor
  static func adoptLegacyArchives(
    continuouslyIn container: ModelContainer
  ) {
    adoptLegacyArchives(inFreshContextOf: container)
    _ = NotificationCenter.default.addObserver(
      forName: NSPersistentCloudKitContainer.eventChangedNotification,
      object: nil,
      queue: .main
    ) { notification in
      guard let event = notification.userInfo?[
        NSPersistentCloudKitContainer.eventNotificationUserInfoKey
      ] as? NSPersistentCloudKitContainer.Event,
        event.type == .import, event.endDate != nil
      else { return }
      MainActor.assumeIsolated {
        adoptLegacyArchives(inFreshContextOf: container)
      }
    }
  }

  @MainActor
  private static func adoptLegacyArchives(
    inFreshContextOf container: ModelContainer
  ) {
    do {
      try adoptLegacyArchives(in: ModelContext(container))
    } catch {
      let nsError = error as NSError
      logger.error(
        """
        Could not mark legacy archived goals as archived: \
        \(nsError.localizedDescription, privacy: .public) \
        (\(nsError.domain, privacy: .public) \(nsError.code))
        """
      )
    }
  }

  private static let logger = Logger(
    subsystem: "is.devin.habit-tracker", category: "GoalArchive"
  )

  /// Archived goals ordered for display, with named goals
  /// sorted alphabetically ahead of untitled ones.
  @MainActor
  static func displayOrder(archived goals: [Goal]) -> [Goal] {
    goals.sorted { lhs, rhs in
      if lhs.name.isEmpty != rhs.name.isEmpty {
        return rhs.name.isEmpty
      }
      if lhs.name.isEmpty {
        return lhs.createdAt < rhs.createdAt
      }
      return lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        == .orderedAscending
    }
  }
}
