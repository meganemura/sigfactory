# frozen_string_literal: true

require_relative "ivar_guard_sites"
require "digest"

# Record provenance for the exact input bytes and byte coordinates. The Prism match
# and the mapping of the successful branch to .present are trusted.
source = File.binread(ARGV.fetch(0))
sites = IvarGuardSites.inspect_source(source, ARGV.drop(1).map(&:to_sym))
abort "no immediate reads" unless sites.value?(:immediate)
puts "import IvarReadGuard", "open Sigfactory.IvarReadGuard Sigfactory.IvarCopy"
puts "-- source sha256 #{Digest::SHA256.hexdigest(source)}"
sites.each do |(line, column, _), kind|
  next unless kind == :immediate

  puts <<~LEAN
    theorem read_#{line}_#{column} (x y : Tag) (h : Runs [.present] x y) : y ≠ .missing :=
      joinSafe [[.present]] (by decide) (by simp) h
  LEAN
end
