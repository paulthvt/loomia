/// Everything a people call can fail with. Screens react to exactly these two,
/// as they do to `AuthFailure`.
enum PeopleFailure implements Exception { network, unknown }

/// An undo the server refused because the person changed since the tick
/// (#372): not a failure to report, nothing was changed.
class UndoStale implements Exception {
  const UndoStale();
}

/// A change to her current step the server refused because her step moved
/// on since (ticked, skipped or postponed on another device, #607): not a
/// failure to report; the caller reads the book again.
class StepMoved implements Exception {
  const StepMoved();
}

/// Closing an event the server already has as done (closed on another
/// device, #621): not a failure to report; the caller reads the events again.
class EventDone implements Exception {
  const EventDone();
}
