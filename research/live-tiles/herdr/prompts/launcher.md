# Pane `launcher`: #133

Issue: #133. Owned paths: D:/wpwork/wp-launcher (separate repo).

Continue the Android launcher:
- live data adapters: notification counts and the queue (`NotificationListenerService`), `ContactsContract` photos for People, `MediaStore` for Photos;
- adopt live tiles as they merge on master;
- profile frame cost.

You are off the critical path. Never change wp_pivot_flutter from here: file an issue instead.

`WpTile.size` (#139) now places the edit buttons for small and wide tiles,
so the resize button no longer lands off screen on a full-width wide tile.
Drop the workaround in your widget test.
