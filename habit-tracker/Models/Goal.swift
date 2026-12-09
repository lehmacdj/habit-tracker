import Foundation
import SwiftData

struct NameHistoryEntry: Codable {
  var oldName: String
  var changedAt: Date
}

@Model
final class Goal {
  var id: UUID = UUID()
  var name: String = ""
  var sortOrder: Int = 0
  var createdAt: Date = Date()
  /// Legacy archive flag, retained for existing stores and for
  /// CloudKit records written by clients that predate
  /// `archivedAt`. Its name collides with SwiftData's lifecycle
  /// `isDeleted`, so reading it in Swift always yields false, and
  /// saving any change to a goal writes that false back to the
  /// store. Only predicates see the stored value: read it solely
  /// through `GoalArchive.adoptLegacyArchives(in:)`.
  var isDeleted: Bool = false
  var archivedAt: Date?
  var nameHistoryJSON: String = "[]"

  @Relationship(deleteRule: .cascade, inverse: \Completion.goal)
  var completions: [Completion]? = []

  init(name: String = "", sortOrder: Int = 0) {
    self.id = UUID()
    self.name = name
    self.sortOrder = sortOrder
    self.createdAt = Date()
  }

  var isArchived: Bool {
    archivedAt != nil
  }

  var nameHistory: [NameHistoryEntry] {
    get {
      guard let data = nameHistoryJSON.data(using: .utf8)
      else { return [] }
      return (try? JSONDecoder().decode(
        [NameHistoryEntry].self, from: data
      )) ?? []
    }
    set {
      if let data = try? JSONEncoder().encode(newValue) {
        nameHistoryJSON = String(data: data, encoding: .utf8)
          ?? "[]"
      }
    }
  }

  func rename(to newName: String) {
    var history = nameHistory
    history.append(NameHistoryEntry(
      oldName: name,
      changedAt: Date()
    ))
    nameHistory = history
    name = newName
  }
}
