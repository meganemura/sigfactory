/- What Turbo's helpers that write an element give, for every way through
   their bodies.

   A call on the tag builder for an element that HTML does not name runs
   `method_missing`, which gives what `tag_string` gives: a buffer that
   `html_safe` makes of the text. Each helper ends with such a call, the
   refresh through the helper of an action. -/
namespace Sigfactory.TurboElements

inductive Value where
  | buffer | other
  deriving DecidableEq

/-- The tag builder, for an element with or without a block. -/
def element (_block : Bool) : Value := .buffer

/-- `turbo_frame_tag`. -/
def frame (block : Bool) : Value := element block

/-- `turbo_stream_action_tag`: the element with the target, with the
    targets, or with neither. -/
def action (target targets : Bool) : Value :=
  if target then element false else if targets then element false else element false

/-- `turbo_stream_refresh_tag` hands the action `refresh` on, with no target. -/
def refresh : Value := action false false

/-- `turbo_stream_from`, where the streams are not blank. -/
def source : Value := element false

theorem frame_gives_a_buffer (block : Bool) : frame block = .buffer := rfl

theorem action_gives_a_buffer (target targets : Bool) : action target targets = .buffer := by
  cases target <;> cases targets <;> rfl

theorem refresh_gives_a_buffer : refresh = .buffer := rfl

theorem source_gives_a_buffer : source = .buffer := rfl

def frames : List Value := [frame false, frame false, frame false, frame true]

def actions : List Value := [action true false, action false true, action false false, action true false]

def agrees (seenFrames seenActions : List Value) (seenRefresh seenSource : Value) : Bool :=
  seenFrames == frames && seenActions == actions && seenRefresh == refresh && seenSource == source

theorem agrees_sound (seenFrames seenActions : List Value) (seenRefresh seenSource : Value)
    (h : agrees seenFrames seenActions seenRefresh seenSource = true) :
    seenFrames = frames ∧ seenActions = actions ∧ seenRefresh = refresh ∧ seenSource = source := by
  simpa [agrees, and_assoc] using h

end Sigfactory.TurboElements
