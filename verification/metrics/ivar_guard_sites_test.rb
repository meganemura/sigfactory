# frozen_string_literal: true

require_relative "ivar_guard_sites"

{
  "if @a then @a.value = x end" => :immediate,
  "@a && @a.f" => :immediate,
  "@b && @a.f" => :unknown,
  "if @a then reset; @a.f end" => :unknown,
  "if @a then @a = nil; @a.f end" => :unknown,
  "if @a then later { @a.f } end" => :unknown,
  "if @a then x else @a.f end" => :unknown,
  "if @a then f(reset, @a.f) end" => :unknown,
  "unless @a then @a.f end" => :unknown,
  "@a&.f" => :safe_navigation
}.each do |src, kind|
  raise src unless IvarGuardSites.inspect_source(src, [:@a]).values == [kind]
end
