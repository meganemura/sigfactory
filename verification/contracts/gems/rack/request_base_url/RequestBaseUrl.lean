namespace Sigfactory.RequestBaseUrl

/-- Inputs are the texts after Ruby interpolation converts each component. -/
def origin (scheme authority : String) := scheme ++ "://" ++ authority

theorem has_separator (scheme authority : String) :
    (origin scheme authority).length = scheme.length + 3 + authority.length := by
  simp [origin]
  decide

def examples := [origin "http" "example.org", origin "https" "example.org:8443"]

def agrees (seen : List String) (written : String) : Bool :=
  decide (seen = examples ∧ written = "::String")

theorem agrees_sound (seen : List String) (written : String) (h : agrees seen written = true) :
    seen = examples ∧ written = "::String" := by
  simpa [agrees] using h

end Sigfactory.RequestBaseUrl
