namespace Sigfactory.CableServers

/-- The gate admits a cached server or an empty slot. -/
def read {Server : Type} (cached : Option Server) (fresh : Server) : Server :=
  cached.getD fresh

theorem stable {Server : Type} (cached : Option Server) (first second : Server) :
    read (some (read cached first)) second = read cached first := by
  rfl

def agrees (rows : List String) (signature : String) :=
  let first := read none "server"
  decide (rows = [first, if read (some first) "different" = first then "same" else "different"] ∧
    signature = "() -> ::ActionCable::Server::Base")

theorem agrees_sound (rows : List String) (signature : String) (h : agrees rows signature = true) :
    rows = ["server", "same"] := by
  simp [agrees, read] at h
  exact h.1

end Sigfactory.CableServers
