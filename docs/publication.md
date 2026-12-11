# Document publication

`toolframe-llms-txt` is the standalone Toolframe provider for serving the
selected set of `llms.document` resources. The provider owns the public
`/llms.txt` index and the linked `/llms/{owner}/{document}.md` documents; it
serves document text supplied in `OwnedResource.content` and never opens a
package path or scans a filesystem at request time.

Each `prepare` call validates and stages a complete immutable document set for
its epoch. Staging and aborting leave the current HTTP responses unchanged.
`commit` atomically selects one staged epoch, replacing the index and its
documents together. A later epoch can contain fewer or no documents, which
withdraws entries from the live provider. Other staged epochs remain available
until they are committed or aborted.

Set `intro` in `[plugins.llms-txt.config]` in `toolframe.toml` to add text
before the links in `/llms.txt`. The links are sorted by owner and document ID.
The default introduction is empty.

`TOOLFRAME_PLUGIN__LLMS_TXT__INTRO` in Core's environment overrides the TOML
value when Core supports `x-toolframe-env` and the provider marks `intro`.
Set the variable to an empty string to clear the introduction and keep the
published links. Unset it to use the TOML value again.
