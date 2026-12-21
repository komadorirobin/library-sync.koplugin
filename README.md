# Library Sync for KOReader

**Bring your server library to your e-reader, without downloading every book by hand.**

Library Sync downloads missing EPUB books and CBZ manga/comics from **Grimmory or
BookOrbit** into a local KOReader library. Choose a whole library or a smaller
shelf/collection, organize the files your way, and refresh them when server
metadata changes.

**Works with ordinary KOReader. Bookshelf, OrbitUI and SimpleUI are optional.**
You need a supported server and OPDS credentials, not a particular home screen,
Android device, folder layout or language.

[Download the latest release](https://github.com/komadorirobin/library-sync.koplugin/releases/latest)
| [Installation guide](INSTALL.md)
| [Report a problem](https://github.com/komadorirobin/library-sync.koplugin/issues)

## Is this for you?

Use Library Sync if you want to keep selected server books available locally,
avoid repeatedly downloading existing files, and control where new EPUB/CBZ files
are placed. The default mode downloads missing books; **Mirror and automatic
metadata refresh are opt-in**.

It is not a general-purpose client for every OPDS server, a manga downloader from
online reading sites, or a reading-progress/highlight synchronization service.
For BookOrbit progress sync, use its official KOReader plugin alongside Library
Sync. Neither plugin requires OrbitUI.

The plugin was previously distributed as `grimmory-sync.koplugin`. New installations should use `library-sync.koplugin`; existing `grimmory-sync.koplugin` installations remain supported for OTA updates and settings migration. Do not install both directories at the same time.

## Features

- Grimmory and BookOrbit server providers.
- Recursive local EPUB/CBZ scanning and fuzzy duplicate detection.
- Paginated OPDS catalogue support with Basic authentication.
- Downloads for books missing on the device.
- Optional mirror mode for moving books removed from the selected sync source to local trash.
- Safe, manifest-based metadata refresh for existing EPUB and CBZ files.
- Optional KOReader metadata and cover updates that keep book files and their hashes unchanged.
- Optional automatic metadata refresh at startup or on an interval.
- Configurable folders and [filename templates](#download-file-naming) with live previews, series numbering and collision checks.
- Bookshelf-compatible author image downloads and BookOrbit uploads.
- Automatic registration of downloaded EPUB and CBZ files in BookOrbit's local matching state.
- SimpleUI actions and recent-download history.
- Manual OTA updates from GitHub Releases.

## Server Support

| Feature | Grimmory | BookOrbit |
| --- | --- | --- |
| All-books OPDS sync | Yes | Yes |
| Restricted sync sources | Libraries, Shelves, and Magic Shelves | Libraries, Collections, and SmartScopes |
| Extra genres, tags, and Hardcover IDs | Grimmory API | BookOrbit API |
| Custom book covers | Full size with a server account, otherwise OPDS | Full size via OPDS |
| Bookshelf author images | Yes | Yes |
| Upload local Bookshelf author images | No | Yes |
| Reading progress and highlight sync | Not handled | Use BookOrbit's official KOReader plugin |

Library Sync complements BookOrbit's official KOReader plugin. Library Sync handles book delivery, local file organization, metadata replacement, and Bookshelf images. BookOrbit's plugin handles progress, reading sessions, ratings, and highlights.

When the BookOrbit plugin is installed, EPUB and CBZ files downloaded or replaced by Library Sync are also registered in BookOrbit's local file-matching state after the verified file has reached its final path. This does not open the book or change its reading status. For books downloaded with an older Library Sync release, run:

```text
Library Sync -> BookOrbit integration -> Register existing Library Sync books
```

The reconciliation reads Library Sync's manifest, hashes only files that are not already registered unchanged, and batches the BookOrbit state update. Exact BookOrbit book and file IDs from OPDS are preferred; older manifest entries can fall back to BookOrbit's match endpoint when necessary.

### BookOrbit downloads using Library Sync rules (0.7.6; opt-in)

An optional **OFF-by-default** setting under **Library Sync → BookOrbit integration →
Use Library Sync file rules for BookOrbit downloads** applies the existing folder
and file-naming profiles to new EPUB/CBZ downloads started in BookOrbit's own
catalogue. Single downloads, their destination preview and bulk downloads use
the same Library Sync rules. While enabled, change the folder/naming profile in
Library Sync, not the folder/name controls in BookOrbit's download sheet.

- Requires both plugins enabled, BookOrbit selected/configured in Library Sync,
  and matching server addresses. Other servers and non-EPUB/CBZ formats retain
  BookOrbit's normal routing.
- Reviewed against BookOrbit plugin **2.1.0** (server tag **3.6.0**) and **2.2.0**
  (server tag **3.7.0**). This is an in-memory compatibility adapter, not a
  modification to BookOrbit's installed files. Unknown plugin versions or
  detected hook conflicts block managed downloads rather than silently bypassing
  the rules. This is not a promise of compatibility with every future release.
- BookOrbit manages transfer verification, local linking and progress sync.
  Generated names have an extra check to prevent replacing an existing file. No server patch, additional web
  login, global KOReader download-folder change or new sync writer is introduced.
- Folder rules using genres/tags need those fields. Missing fields or invalid
  custom rules stop the managed download with an explanation; an empty genre/tag
  list supplied by the server is valid. Bulk manifests omit these fields, so
  category-dependent profiles fetch the current book's details, one book at a
  time inside the native bulk flow. Flat/author profiles with simple filenames need no extra calls.
- Server-file-name mode uses the selected file's advertised name/device-path
  basename. If none is available it asks you to choose another naming profile;
  it does not guess a path. Custom rules use the same helpers/category merging
  as Library Sync, with strict error and path checks.
- Existing books are not moved, and opening/reading status is not changed by
  the adapter. Downloads are not automatically enrolled in Library Sync's Mirror
  manifest; its normal scan/matching workflow remains separate.

English/Swedish controls and errors are included. Headless contracts pass with
the frozen official download, bulk, sheet and path-containment methods; network,
filesystem, widgets and actual transfers are mocked. Physical Bigme download,
restart, cancellation and resume tests remain outstanding. The feature is
experimental and disabled by default; updating Library Sync does not install or
modify the BookOrbit plugin.

**Svenska:** Funktionen ingår från 0.7.6, är experimentell och avstängd som
standard. Aktivera **Library Sync → BookOrbit integration → Använd Library Syncs
filregler för BookOrbit-nedladdningar**. Samma mapp- och filnamnsregler används då
för nya EPUB/CBZ-filer från samma BookOrbit-server, även i förhandsvisningen och
vid massnedladdning. BookOrbit sköter fortfarande själva hämtningen och kopplingen
till sin lässynk. Befintliga böcker flyttas inte och inga globala mappinställningar
ändras. Saknad metadata, regelproblem och okända pluginversioner ger ett tydligt
stopp i stället för en reservmapp. Inget servertillägg behövs. Verifiering på den
fysiska Bigmen återstår.

## Installation

**Storefront / AppStore:** search for **library-sync.koplugin** or **Library Sync**
and choose **komadorirobin**'s entry. Install the latest stable release. If asked
to choose an asset, select **library-sync.koplugin.zip** for a new installation.
Both stores discover the repository automatically; their README view uses this
page. Listing does not imply testing or endorsement by the store authors.

**Manual installation:** download **library-sync.koplugin.zip** from
[Releases](https://github.com/komadorirobin/library-sync.koplugin/releases/latest),
not GitHub's source archive. Extract the complete plugin directory to:

```text
<koreader>/plugins/library-sync.koplugin/
```

The directory must contain at least:

```text
_meta.lua
main.lua
providers/
```

Legacy upgrades may still live in `<koreader>/plugins/grimmory-sync.koplugin/`. That is supported, but new manual installs should use the Library Sync directory name.
For an existing legacy installation, prefer its built-in **Check for updates**;
it chooses the legacy ZIP automatically. Do not install the new directory beside it.

Restart KOReader. The plugin appears under:

```text
Menu -> Magnifying glass -> Library Sync
```

`<koreader>` means KOReader's user storage directory. `<library>` below means the local book directory configured in Library Sync.

## Configuration

Open:

```text
Menu -> Magnifying glass -> Library Sync -> Configure
```

Then configure:

1. `Library server`: Grimmory or BookOrbit.
2. `Server URL`: the server origin, for example `http://192.168.1.100:6060`. The full `/api/v1/opds` URL shown by BookOrbit is also accepted.
3. OPDS username and password.
4. Optional server account credentials for extra metadata and author images.
5. The local book path where KOReader may read and write files.

Existing installations are automatically treated as Grimmory installations. Their server URL, credentials, local path, routing profile, file naming, selected shelf, manifest, and history remain valid. When upgrading from older releases, existing Grimmory OPDS credentials are copied into the new API credential fields once so installations that used one shared login continue to work.

### Grimmory Credentials

Grimmory can use separate credentials for OPDS and its normal API:

- `Grimmory KOReader Sync username/password`: configure these under Grimmory's user settings. They are used for OPDS catalogue browsing and book downloads.
- `Grimmory account username/password`: optional normal Grimmory account credentials. They enable API metadata such as series, genres, tags, Hardcover IDs, original filenames, and Bookshelf author images.

If your Grimmory OPDS and account credentials are the same, enter the same values in both places. If Grimmory is exposed through a reverse proxy or tunnel that enforces HTTPS, use the public `https://` server URL in Library Sync.

### BookOrbit Credentials

BookOrbit uses two separate account types:

- `OPDS username/password`: create these under BookOrbit's OPDS settings. They are required for catalogue browsing and book downloads.
- `BookOrbit account username/password`: optional normal BookOrbit credentials. They enable API metadata such as genres, tags, Hardcover IDs, and Bookshelf author images.

Missing-book sync and basic metadata refresh work with OPDS credentials alone. Users who authenticate to BookOrbit exclusively through OIDC may need a local BookOrbit password before the optional API features can be used.

Library Sync normally downloads files through OPDS. If BookOrbit returns HTTP 409 for an advertised EPUB, Library Sync retries that file through BookOrbit's authenticated file API. This fallback requires the normal BookOrbit account credentials and permission to download books. Failed downloads are reported explicitly, and Mirror cleanup is skipped after an incomplete sync.

Credentials are stored as plain text in KOReader's platform-specific `settings/` directory. Use the plugin on a trusted device and network.

## Download Folder Profiles

`Download folder profile` controls where new books are stored below the local book path:

- `Library root`: place all EPUB and CBZ files directly in the library directory.
- `Author folders`: organize books under author-sort names.
- `Genre/series folders`: organize books by the first genre or tag, then series.
- `Custom rules file`: load custom Lua rules from `library_sync_path_rules.lua` or another configured path. Existing `grimmory_sync_path_rules.lua` paths remain valid when saved in settings.
- `Swedish genre example`: retain the bundled example for Swedish library tags.

New installations default to `Library root`. Existing installations without a saved profile retain the earlier Swedish example behavior to avoid moving an established library layout.

Custom rules may match `genre`/`genres`, `tag`/`tags`, `author`/`authors`, or use a custom `when(book, helpers)` function. Server API genres and tags require the optional account credentials. See [examples/path_rules.lua](examples/path_rules.lua).

## Download File Naming

Open **Library Sync → Download file naming**. The selected profile applies to new downloads. Existing files keep their names and folders. New installations start with **Server file name**. Older installations without a saved profile keep the original Library Sync default.

| Profile | Example or behavior |
| --- | --- |
| Server file name | Uses the original filename when available. BookOrbit can supply it in the download response. The fallback is the title and author. |
| Library Sync default | `West, Ada - Dawn.cbz` |
| Calibre title-authors | `Dawn - Ada West.cbz` |
| Manga | `Atlas - 02 - Dawn.cbz` |
| Book series | `Atlas - 02 - Dawn - Ada West.epub` |
| Standalone books | `Dawn - West, Ada.epub` |
| Edit filename template… | Build your own pattern with the on-screen buttons or keyboard. |
| Custom rules file | Use the same Lua file as the folder rules, with any folder profile. |

### Build a template in KOReader

1. Choose **Edit filename template…** and insert fields wherever you want them. The available fields are `{title}`, `{author}`, `{author_sort}`, `{series}` and `{series_index}`.
2. Check the live preview. Tap it to switch between a numbered comic and a standalone book. Both examples use sample data.
3. Tap **Series number** to cycle through `1`, `01`, `001` and `0001`. The same setting is available in the naming menu. This sets the minimum width of the whole number. At the default width of two, `1.0` becomes `01`, `2.50` becomes `02.5` and `120` stays `120`.
4. Choose **Save and use** to activate your template. **Cancel** discards your edits.

Separate optional parts with ` - ` (a hyphen with a space on each side). For example, `{series_index} - {title} - {author}` produces `02 - Dawn - Ada West.cbz` or `Spring - Sam Wood.epub` when the book has no series number. The series and number must be present in the metadata. Library Sync adds the selected file's extension and replaces path separators in names with hyphens.

### Use a Lua rules file

Select **Custom rules file path** to locate a trusted Lua file. Library Sync reads the rules once per sync. A matching entry in `rules` with a `filename` takes priority over the top-level `filename`. Folder and filename rules are evaluated independently. See [the full example](examples/path_rules.lua).

```lua
return {
    filename = function(book, h)
        return h.join_nonempty(" - ", h.pad(book.series_index), book.title, book.author)
    end,
}
```

The helper `h.pad(value)` uses the menu setting. Pass an explicit width such as `h.pad(value, 3)` to override it. Lua string templates such as `filename = "{title} - {author}"` use the raw series number and replace missing fields with empty text. In a filename, `{author}` follows the feed and `{author_sort}` puts the surname first. Rules can use OPDS fields without account API credentials. BookOrbit bulk downloads fetch missing categories for genre/tag filters. Set `needs_categories = true` on the returned table if a filename callback needs genres or tags.

### Collisions and existing files

For the new profiles, Library Sync checks the complete destination, including folders and extension, before downloading. `A/01.cbz` and `B/01.cbz` can coexist. If two different books would use the same path, the sync stops and lists the conflicting books. Add a series or title field, or choose separate folders. A missing or invalid rule or an empty name also stops the sync.

Library Sync recognizes tracked books by their server, sync source, book identity and format, even after a profile change. It leaves an occupied destination with a different or unknown identity untouched. The three original naming profiles retain their broader filename matching. BookOrbit's own bulk downloader can assign a unique name when two books in one batch would collide.

Thanks to [Martin Ried](https://github.com/MartinRied/library-sync.koplugin) for the Lua filename rules and series-number formatting.

## Sync Sources

Open `Select sync source` to restrict both missing-book sync and metadata refresh.

Grimmory exposes:

- All books
- Libraries
- Shelves
- Magic Shelves

BookOrbit exposes:

- All books
- Libraries
- Collections
- SmartScopes

Select `All books (default)` before a full-library refresh.

### Mirror Selected Sync Source

`Mirror selected sync source` is off by default. When enabled, `Sync missing books` still downloads missing books, then moves manifest-tracked local EPUB and CBZ files that are no longer present in the selected sync source to:

```text
<library>/.library-sync-trash/
```

It also moves older manifest-tracked duplicate files when multiple local paths point to the same stable server book ID. The current download-profile path is kept when available; otherwise the most recently tracked copy is kept. Other local files are left untouched, and the currently open book is skipped. The trash folder is ignored by future local scans.

Library Sync matches manifest-tracked books by stable server ID before comparing filenames. Changing a BookOrbit title, subtitle, volume formatting, or source filename therefore does not make an existing tracked book appear missing. Metadata refresh keeps the existing local path.

Mirror cleanup only starts after every OPDS page has loaded successfully and the server's advertised catalogue total has been verified. Unsupported entries such as PDF books count as present on the server, so they protect matching tracked files from cleanup, but Library Sync does not download them. A failed, incomplete, or unverifiable catalogue aborts the sync before downloads or local moves. Large cleanup queues require a second confirmation showing the local count, received server count, and exact number of files to move.

Each new cleanup run uses one timestamped trash batch. To recover books, use:

```text
Library Sync -> Restore books from Mirror trash
```

The restore action also supports older trash layouts containing many timestamp folders. It restores the newest available copy to each original relative path, skips older backup copies, and never overwrites an existing destination file.

## Usage

To download missing books:

```text
Menu -> Magnifying glass -> Library Sync -> Sync missing books
```

To refresh books you already have, run

```text
Menu -> Magnifying glass -> Library Sync -> Refresh existing metadata
```

The currently open book is skipped. To refresh one EPUB or CBZ file, long-press it in KOReader's file browser and choose `Refresh server metadata`. To refresh the open book, use `Refresh open book metadata`. Library Sync asks before closing it.

### Update KOReader metadata without replacing book files

Turn on **Library Sync → KOReader metadata → Write server metadata to KOReader**.
This option is off by default. Run **Refresh existing metadata** once to apply
it to books already on your device. Both manual and automatic refresh then
update KOReader's `custom_metadata.lua` without downloading or replacing any
book files. This preserves the file hashes used for progress sync.

**Sync missing books** also checks every matched local book and applies the
metadata after each successful download. Grimmory and BookOrbit supply the
title, authors, series, series number and language when available. KOReader
gets one author per line. File naming and matching still use the first author.
Enable **Include categories as keywords** separately to import OPDS categories
and API categories, genres and tags. Summaries are ignored so a shortened
server description never replaces the full description.

Library Sync remembers the values it wrote. A field you edit in KOReader
takes precedence on later syncs. Missing server fields leave existing values
alone. Turning either option off leaves previously saved values in place.
Use **Book information → Edit** in KOReader to change or reset them.

### Use server covers

Turn on **Library Sync → KOReader metadata → Use server covers**, then run
**Refresh existing metadata** to update books already on your device.
**Sync missing books** also checks matched books and saves a cover after
each successful download. The option is off by default and works independently
of text metadata. With either option enabled, refresh leaves EPUB and CBZ
files intact.

- **Grimmory** uses the full-size image when you configure a Grimmory account.
  OPDS alone supplies a thumbnail. Adding an account later upgrades the
  thumbnail on the next refresh.
- **BookOrbit** supplies full-size covers through OPDS. Library Sync checks
  the cover version when available. Otherwise it asks the server whether the
  image has changed using its ETag.

Library Sync saves a KOReader custom cover and a small checksum record in
the book's metadata folder. It leaves existing manual covers alone and stops
updating an image if you replace it yourself. To resume syncing that book,
reset its custom cover in KOReader and run a refresh. Turning cover sync
off leaves saved covers in place. If the server has no cover or the image
cannot be read, your existing cover stays in place.

### Replace changed book files (default)

With both **Write server metadata to KOReader** and **Use server covers** off, the first metadata refresh records the current state in `library_sync_manifest.lua` and may refresh previously untracked books once. Later runs skip unchanged books. Replacements are downloaded to a temporary file, checked for non-zero size, and moved into place only after the existing file has been backed up. Existing `grimmory_sync_manifest.lua` files are read as migration fallbacks.

When configured API metadata cannot be loaded completely, metadata refresh stops before replacing local files instead of comparing a degraded OPDS-only state with previously enriched signatures. An unusually large manual refresh queue requires a second confirmation with exact counts.

Description comparisons use normalized text, so a server switching between equivalent HTML and plain-text descriptions does not replace otherwise unchanged book files. Actual description text changes are still detected.

## SimpleUI Actions

SimpleUI users can add these actions from the `System Actions` picker:

- `Library Sync: Sync missing books`
- `Library Sync: Refresh existing metadata`
- `Library Sync: Refresh open book metadata`

The internal action and event IDs retain their historical `grimmory_*` names for compatibility.

## Automatic Metadata Refresh

Automatic refresh is off by default. Available options are:

- `Check at startup`
- `Check interval`
- `Use OPDS updated timestamp as refresh trigger`

The timestamp trigger and large-queue protection apply only to file replacement. Automatic refresh stops before an unusually large replacement. Run a manual refresh to inspect and confirm that queue.

Automatic checks scan the local library and contact the server, so they consume more battery than manual-only use. Timers stop while KOReader is suspended and restart on resume.

The stable signature compares title, author, series, categories, description, and available Hardcover identifiers. The optional OPDS timestamp trigger may catch server-side file rewrites, but it may also react to rescans or internal server updates that were not direct metadata edits.

## Bookshelf Integration

Library Sync can write author images for the separate Bookshelf plugin to:

```text
<library>/.bookshelf-images/authors/
```

Enable it under:

```text
Library Sync -> Bookshelf integration -> Sync Bookshelf author images during metadata refresh
```

Existing images are skipped. Grimmory uses its author media API, and BookOrbit uses its paginated authors API and full author-image endpoint. These API-backed image features require the optional normal server account credentials.

When moving from Grimmory to BookOrbit, existing local Bookshelf images can also be uploaded manually under:

```text
Library Sync -> Bookshelf integration -> Upload local author images to BookOrbit
```

The upload reads the same local image directory, matches exact author names, sort names, and Bookshelf slugs, and only fills authors that do not already have a BookOrbit image. Ambiguous matches are skipped and reported. The BookOrbit account must have permission to edit metadata.

## OTA Updates

Use `Library Sync -> Check for updates`. The release contains both `library-sync.koplugin.zip` for new installs and `grimmory-sync.koplugin.zip` for legacy OTA installs. The updater selects the ZIP that matches the current plugin directory.

## Storage and Compatibility

Settings, history, and metadata manifests are stored in KOReader's platform-specific `settings/` directory as `library_sync_*` files. Existing Android-root `grimmory_sync_*` files and older `booklore_sync_*` files remain readable migration fallbacks.

Custom rules should remain outside the plugin directory so OTA updates cannot overwrite them.

## Troubleshooting

See [DEBUG.md](DEBUG.md) and [INSTALL.md](INSTALL.md). KOReader logs are normally available at:

```text
<koreader>/crash.log
```

Search for the retained internal log tag:

```text
[GrimmorySync]
```

## License

MIT
