# frozen_string_literal: true

require_relative "constructor_veto"
require_relative "../lean/selector_replay"

# Synthetic source only. Keep all constants inside an anonymous module.
source = <<~RUBY
  module A
    module M; end
  end
  module Hook
    def initialize = @value = :hook
  end
  module B
    M = Hook
  end
  class C
    attr_reader :value
  end
  target = C
  target.include(B::M)
  C.new.value
RUBY
raise unless Module.new.module_eval(source) == :hook
puts "Alias probe verdict: #{ConstructorVeto.new({ 'probe' => source }).reason}"

SelectorReplay.verify([<<~LEAN])
  import ConstructorRecheck
  open Sigfactory.DispatchEffects Sigfactory.ConstructorRecheck
  def region := ["host", "A::M"]
  def host : Row := ⟨"host", false, ["A::M"]⟩
  def plain : Row := ⟨"A::M", false, []⟩
  def rebound : Row := ⟨"host", false, ["Hook"]⟩
  #guard closed [host, plain] region
  #guard !check region ["host"] [rebound, plain]
  #guard !check region ["A::M"] [host]
  #guard !check region ["A::M"] [host, plain, ⟨"A::M", true, []⟩]
  #guard check region ["host"] [⟨"host", false, []⟩, plain]
  #guard check region ["outside"] [host, plain, ⟨"outside", true, []⟩]
  -- Omitting a changed resolution violates coverage and gives a stale hit.
  #guard check region [] [rebound, plain]
  #guard !closed [rebound, plain] region
LEAN
puts "Eight recheck controls passed"
