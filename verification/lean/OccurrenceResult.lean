import OccurrenceAgreement
import SuperResult

namespace Sigfactory.OccurrenceResult
open OccurrenceAgreement SuperResult

-- Pure suffixes only. The current body and its forwarding step are external.
theorem replayAt (body chain current indices ids old fresh t i j)
    (cert : continuation (continues body) chain current indices = some ids)
    (a : i ∈ indices) (b : j ∈ indices)
    (done : run body old (chain.drop (i+1)) = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh (chain.drop (j+1)) = some t := by
  have ok := ((continuationExact ..).mp cert).2
  rw [project _ _ _ _ (ok i a).2] at done
  rw [project _ _ _ _ (ok j b).2]
  exact replay _ _ _ _ _ done reads

#print axioms replayAt
end Sigfactory.OccurrenceResult
