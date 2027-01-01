namespace Sigfactory.RequestAuthority

/-- Action Dispatch has already selected the port suffix at interpolation. -/
def authority (host suffix : String) := host ++ suffix

theorem host_preserved (host suffix : String) :
    (authority host suffix).length = host.length + suffix.length := by
  simp [authority]

def examples := [authority "example.org" "", authority "example.org" ":8443", authority "[::1]" ":8080"]

def agrees (seen : List String) (written : String) : Bool :=
  decide (seen = examples ∧ written = "::String")

theorem agrees_sound (seen : List String) (written : String) (h : agrees seen written = true) :
    seen = examples ∧ written = "::String" := by
  simpa [agrees] using h

end Sigfactory.RequestAuthority
