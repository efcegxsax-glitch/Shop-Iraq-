# جزيرتي الدراسية

Open More → دراستي → جزيرتي الدراسية while signed in. The island starts private. Time follows Baghdad unless a weather button is selected for this session. Drag to orbit, pinch to zoom and double-tap to reset.

## Integration

* Deploy the authenticated callable `studyIsland` in the same Firebase project and region as the app **before** releasing the Flutter update. Deploy just that function after review. There is no data migration, billing integration, or client write permission to add.
* Keep direct client reads and writes to `studyIslands` denied. The service reads completed `studyLog` intervals from the last 300 entries, limits each to its credited duration and 12 hours, merges overlaps, and retains the highest total seen. This inherits the app's existing trust in the student's recorded sessions and wallet. No minutes are inferred from screen time.
* The cumulative milestones in minutes are 30, 90, 180, 300 and 600. The six one-time decoration prices are maintained on the server and returned with the island. Moving an owned item in and out of display is free.
* The callable reuses a persistent purchase ID across retries. The matching debit and receipt are committed together on the user's account. Preserve `users/{uid}/islandTickets` on profile updates. The leaderboard copy is best effort. Server-side prices, friendship in both directions, blocking and the host's sharing preference are checked on each request.
* A visit returns a read-only snapshot of visible decorations and construction stage. A sharing change takes effect on the next request. No social notifications are sent.

## Checks

Run `node --test functions/test/study_island.test.js` at the repo root, then `flutter test test/study_island_test.dart` in flutter_app. Before rollout in staging use two disposable accounts to check completed timer sessions, a mobile network retry, a purchase and a blocked visit against the deployed callable. Check direct database access is denied to the island subtree and confirm wallet changes survive relaunch.
