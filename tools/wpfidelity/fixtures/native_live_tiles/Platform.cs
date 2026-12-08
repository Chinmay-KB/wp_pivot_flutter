// WinRT parts of the spike fixture: ContactStore (S1) and the 8.1 tile
// notification APIs (S3 peek, S4 queue and badge). Every call reports its
// outcome; an exception is a result, not a crash.
using System;
using System.IO;
using System.IO.IsolatedStorage;
using Windows.Data.Xml.Dom;
using Windows.Phone.PersonalInformation;
using Windows.UI.Notifications;

namespace LiveTilesReference
{
    static class Contacts
    {
        public const int Count = 9;

        public static async void Add(MainPage page)
        {
            page.Log("contacts_add", "call");
            try
            {
                var store = await ContactStore.CreateOrOpenAsync(ContactStoreSystemAccessMode.ReadWrite, ContactStoreApplicationAccessMode.ReadOnly);
                var added = 0;
                for (var i = 1; i <= Count; i++)
                {
                    var id = "marker" + i;
                    if (await store.FindContactByRemoteIdAsync(id) != null) continue;
                    var contact = new StoredContact(store) { RemoteId = id, GivenName = "Marker", FamilyName = "P" + i, DisplayName = "Marker P" + i };
                    using (var iso = IsolatedStorageFile.GetUserStoreForApplication())
                    using (var s = iso.OpenFile("Shared/ShellContent/people_" + i + ".png", FileMode.Open, FileAccess.Read))
                        await contact.SetDisplayPictureAsync(s.AsInputStream());
                    // People hides contacts without a phone number by default (S1); a fictitious 555 number keeps them visible.
                    var props = await contact.GetPropertiesAsync();
                    props[KnownContactProperties.MobileTelephone] = "+1 555 0100 00" + i;
                    await contact.SaveAsync();
                    added++;
                }
                page.Report("contacts_add", "ok added " + added + " of " + Count);
            }
            catch (Exception ex) { page.Report("contacts_add", "EXCEPTION " + ex.GetType().Name + " 0x" + ex.HResult.ToString("X8") + " " + ex.Message); }
        }

        public static async void Clear(MainPage page)
        {
            page.Log("contacts_clear", "call");
            try
            {
                var store = await ContactStore.CreateOrOpenAsync(ContactStoreSystemAccessMode.ReadWrite, ContactStoreApplicationAccessMode.ReadOnly);
                await store.DeleteAsync();
                page.Report("contacts_clear", "ok store deleted");
            }
            catch (Exception ex) { page.Report("contacts_clear", "EXCEPTION " + ex.GetType().Name + " 0x" + ex.HResult.ToString("X8") + " " + ex.Message); }
        }
    }

    static class WinRT
    {
        const string Img = "ms-appdata:///local/Shared/ShellContent/";

        static XmlDocument Xml(string s) { var d = new XmlDocument(); d.LoadXml(s); return d; }

        /// Five text notifications with the queue enabled (S4).
        public static string Queue()
        {
            var updater = TileUpdateManager.CreateTileUpdaterForApplication();
            updater.EnableNotificationQueue(true);
            for (var i = 1; i <= 5; i++)
            {
                var xml = "<tile><visual version='2'>" +
                    "<binding template='TileSquare150x150Text04' fallback='TileSquareText04'><text id='1'>Q" + i + " queue item " + i + "</text></binding>" +
                    "<binding template='TileWide310x150Text04' fallback='TileWideText04'><text id='1'>Q" + i + " queue item " + i + " wide</text></binding>" +
                    "</visual></tile>";
                var n = new TileNotification(Xml(xml)) { Tag = "q" + i };
                updater.Update(n);
            }
            return "queued 5; setting " + updater.Setting;
        }

        public static string Badge()
        {
            var updater = BadgeUpdateManager.CreateBadgeUpdaterForApplication();
            updater.Update(new BadgeNotification(Xml("<badge value='7'/>")));
            return "badge 7 sent";
        }

        /// Peek templates on the primary tile (S3): marker image plus text.
        public static string Peek()
        {
            var updater = TileUpdateManager.CreateTileUpdaterForApplication();
            updater.EnableNotificationQueue(false);
            var xml = "<tile><visual version='2'>" +
                "<binding template='TileSquare150x150PeekImageAndText01' fallback='TileSquarePeekImageAndText01'>" +
                "<image id='1' src='" + Img + "flip_front_m.png'/><text id='1'>PEEK</text><text id='2'>line two</text><text id='3'>line three</text><text id='4'>line four</text></binding>" +
                "<binding template='TileWide310x150PeekImage01' fallback='TileWidePeekImage01'>" +
                "<image id='1' src='" + Img + "flip_front_w.png'/><text id='1'>PEEK WIDE</text><text id='2'>body text</text></binding>" +
                "</visual></tile>";
            updater.Update(new TileNotification(Xml(xml)));
            return "peek sent; setting " + updater.Setting;
        }

        public static string Clear()
        {
            TileUpdateManager.CreateTileUpdaterForApplication().Clear();
            BadgeUpdateManager.CreateBadgeUpdaterForApplication().Clear();
            return "cleared tile and badge";
        }
    }
}
