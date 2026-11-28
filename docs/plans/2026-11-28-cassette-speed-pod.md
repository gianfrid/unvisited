# Cassette theme: the recording speed readout gets a recessed window

Implements: — (follow-up: "also the speed indicator while recording
should have a background in the cassette theme" — revised per feedback:
a recessed dark LCD-style window, not a surface pill)

## What

While recording, the top bar's centered speed segment
(`RecordingSpeedSegment`) floats as bare text in the cassette style —
that style's toolbar is a bare `Row` of deck keys with no panel behind
them, so the number sits directly on the map tiles. In the standard
style it already rides the `FloatingToolbar` surface pill. Fix: in
cassette mode only, wrap the segment in a recessed window — a
`Container` (key `speed-pod`) painted with the scrubber's groove tones
(`CassetteScrubberTones`: `groove` fill, drawn `grooveBorder` edge,
rounded corners — same recessed recipe as the scrubber, no inset
shadow since this SDK's `BoxShadow` has no `inset`) — so it reads as
an LCD readout
between the deck keys. The `ListenableBuilder` stays inside, so a 1 Hz
fix repaints only the number, never the window. The standard style is
untouched. Contrast of the number (`scheme.onSurface`) on the groove is
already pinned ≥ 3:1 by the cassette contrast test (the capstan thumb
uses the same pairing).

## Steps

1. `lib/ui/map_actions.dart` (`RecordingSpeedSegment.build`): when
   `model.buttonStyle == 'cassette'`, return the existing `SizedBox`
   wrapped in the recessed-window `Container` (key `speed-pod`);
   otherwise return it bare as today. Doc-comment update.
2. `test/cassette_style_test.dart`: new test — cassette style + a
   running session: `speed-pod` exists, is an ancestor of
   `recording-speed`, and its decoration is the groove fill with a
   drawn border; standard style + a running session: `speed-pod` finds
   nothing.
3. `flutter analyze` clean, `flutter test` green, commit the plan file
   together with the change.
