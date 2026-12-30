# Changelog

## Versioning policy

Two version numbers travel together and are deliberately independent:

- The **package version** (`pubspec.yaml`) follows semver over the Dart API.
- The **wire protocol version** (`cxpProtocolVersion`, currently `1.3`)
  follows the rule the transport enforces (`isCompatibleCxpVersion`): a major
  mismatch is refused, a minor difference is accepted.

The specification is a Working Draft with numbered revisions. A revision that
only registers vocabulary (element kinds, stream ids, metadata keys) changes
neither version on the wire; `cxpSpecificationRevision` says which revision
this release implements.

## 0.4.0

Implements CXP 1.3, specification revision 13. Wire version unchanged
(`cxpProtocolVersion` stays `1.3`): the revision adds three message kinds,
and a peer that does not know them answers `unknown_kind`, as it always had
to. Package **minor**, because the public API grows.

- `NotifyCursor` (`notify_cursor`, §9.12): where a peer's time cursor is, a
  `CxpTime` or null for no cursor, with an optional `designId` and an opaque
  `traceId`. It names no element, so it is never a selection.
  `cxpSubscribeToAll` now subscribes to it (with no element filter, the only
  form it can satisfy). `kCxpCursorMinInterval` is the 100 ms a sender
  coalesces to.
- `RequestSignalValues` (`request_signal_values`, §9.13) and
  `RequestSignalValuesAck` (§9.14): the values of 1 to 256 signals at one
  instant of a trace the receiver has open, each answered as a
  `CxpSignalValue` with a state (`CxpSignalState`: `known`, `x`, `z`,
  `unknown_path`, `ambiguous_path`, `unavailable`) and, when read, a value
  string in a radix (`CxpSignalRadix`: `binary`, `octal`, `hex`, `unsigned`,
  `signed`) and a width. Every bound and type rule of the specification is a
  `FormatException` on decode (answered `malformed_payload`) and an
  `ArgumentError` on construction; `cxpSignalValueProblem` checks a value
  against its radix, width and state. `RequestSignalValuesAck.answers`
  checks that an acknowledgement answers a request one for one.
- `CxpSignalValue.fromBits` encodes bits (`0`, `1`, `x`, `z`, and the
  nine-valued `L`, `H`, `U`, `W`, `-`) as §9.14.1 says, falling back to hex,
  then `unavailable`, past 1,024 characters.
- `matchCxpSignalPaths` and `cxpSplitSignalPath` (§9.13.2): the first segment
  of a path names the design top; every path of a request is read under one
  root, the request's or the one serving the most paths, and a tie is
  ambiguous, never a guess. A trailing bit or part select is resolved
  against the vector.
- `CxpProbe` answers a `request_signal_values` with `honored: false`.
- `CxpLinkSink.attachLinkedPeer` takes an optional `sendTracked`, the link's
  send that reports the `message_id` it used, and `CxpPeerConnector` passes
  `LocalCxpClient.sendTracked`, so a server can match the answer to a request
  sent over a link by `in_reply_to`. An implementer of `CxpLinkSink` adds
  the parameter (breaking for implementers only; callers are unchanged).
- `cxpSpecificationRevision` is 13.

## 0.3.0

Implements CXP 1.3, specification revision 12. Wire version unchanged
(`cxpProtocolVersion` stays `1.3`): the revision registers one optional
`metadata` key, and a peer that does not know it ignores it. Package
**minor**, because the public API grows.

- `cxpBringForwardMetadataKey` (`crux.bring_forward`): on a
  `request_highlight`, the sender has handed the foreground to the receiver
  for this one request. The value is an activation token for the
  receiver's window system, or empty when the sender's platform needs none.
  A receiver that does not know the key asks for attention as before.
- `cxpSpecificationRevision` is 12.

## 0.2.0

Implements CXP 1.3, specification revision 11. Wire version unchanged
(`cxpProtocolVersion` stays `1.3`): the new field is optional, and a peer
that does not know it ignores it. Package **minor**, because the public API
grows.

- `CxpTime`: the optional `time` field revision 11 adds to
  `request_highlight` and `notify_selection` (§9.3.3). A JSON string in the
  grammar of a `wavecrux://` link's `t`: a time with a unit, `fs`, `ps`,
  `ns`, `us` (`µs` and `μs` read as `us`), `ms` or `s`, with an optional
  fraction (`1500ns`, `1.5us`), or a bare whole number of ticks of the trace
  the receiver has open (`42`). Kept exact; `toTicks` converts to a trace's
  timescale with integer arithmetic, rounding half up. `CxpTime.parse`,
  `tryParse`, `seconds`, `picoseconds` and `ticks` build one; `toJson`
  writes the largest whole unit (`1.5us` is written `1500ns`).
- `RequestHighlight.time` and `NotifySelection.time`, decoded and encoded.
  A `time` that is not a string in the grammar (a JSON number, a negative
  value, a unit in another case, a fraction of a tick) is a
  `FormatException`, which a receiver answers `malformed_payload`; a unit is
  never guessed. JSON `null` reads as absent. On a retraction the field is
  neither sent nor read.
- `CxpProbe.showSignal`, `highlightNet`, `highlight` and `select` take
  `time:`; `CxpSelectionReceived.time` reports a peer's. `timePs:` still
  sends the revision 10 `crux.time_ps` metadata key; giving both is an
  `ArgumentError`.
- `cxpSpecificationRevision` is `11`.

## 0.1.0

First release. Implements CXP 1.3, specification revision 10.

- `showSignal(path, timePs:)` and the other highlight methods send the time
  under the registered `crux.time_ps` metadata key (`cxpTimePsMetadataKey`),
  which revision 10 of the specification registers: a non-negative integer
  number of picoseconds from the start of the simulation, which a waveform
  viewer answers by putting its cursor there and scrolling it into view. A
  negative `timePs` throws an `ArgumentError` before anything is sent.

- `CxpProbe`: a dial-only client. Finds the running apps through the manifest
  directory, connects with the 1.3 mutual authentication, and sends typed
  requests (`showSignal`, `highlightNet`, `highlightCell`, `openScope`,
  `highlight`, `openSource`, `select`, `clearSelection`), each answered with
  one `CxpProbeReply` per peer. Reports peers joining and leaving, selections
  and requests as `CxpProbeEvent`s. Honours the `cxp.accepts:<kind>`
  capability convention when choosing who to send to.
- The protocol layer it is built on, exported: element identity
  (`ElementId`, `ElementKind`), `PeerIdentity`, the envelope and every message
  kind, `LocalCxpClient`, `CxpDiscovery`, `CxpManifestWriter`,
  `CxpPeerConnector`, the authentication helpers, `CxpStreamCoordinate` and
  `cxpDesignIdForPath`.
- `CxpLinkSink`: the seam a listening peer plugs into the connector through.
- `cxpSpecificationRevision`, `LocalCxpClient.sendTracked` (sends and returns
  the message id an acknowledgement will name).
- A second entry point, `package:edacrux_cxp/edacrux_cxp_listener.dart`, with the framing and
  network-path helpers a program that listens for peers shares with the client.
- Examples: a plain Dart program and a ROHD simulation.

The protocol layer was extracted unchanged from the EDACrux suite's own
`crux_cxp` package, which now depends on this one, so the apps and this
package run the same code.
