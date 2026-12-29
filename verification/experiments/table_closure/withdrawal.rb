# frozen_string_literal: true

require_relative "transitions"

# Track changes to exact answers. Matching strings alone never certify a
# slot or show that the same derivation survived.
module Withdrawal
  module_function

  def shape(answer)
    status, type = answer
    return status unless status == :typed
    return :partial if type.match?(/\b(?:untyped|void|top)\b|::(?:BasicObject|Object)\b/)
    :specified
  end

  def compare(full, withdrawn)
    (full.keys | withdrawn.keys).sort.map do |id|
      prior = full.fetch(id, [:absent])
      fresh = withdrawn.fetch(id, [:absent])
      movement = if prior.first == :absent
                   :introduced
                 elsif fresh.first == :absent
                   :removed
                 elsif prior == fresh
                   :unchanged
                 elsif prior.first == :typed && fresh.first == :typed
                   :different_type
                 else
                   :different_status
                 end
      { id: id, full: prior, withdrawn: fresh, shape: shape(prior), after: shape(fresh), movement: movement }
    end
  end

  def premises(file)
    rows = File.readlines(file).map { JSON.parse(_1) }
    ids = rows.map { _1.fetch("id") }
    raise "Empty or repeated premise" if ids.empty? || ids.uniq != ids
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  full, bare, roots, remaining, output = ARGV
  pairs = Withdrawal.compare(inventory(full), inventory(bare))
  lists = [roots, remaining].map { Withdrawal.premises(_1) }
  lists.each { |rows| p rows.map { _1.values_at("source", "status") }.tally }
  pairs.group_by { _1.fetch(:id)[0] }.each do |kind, rows|
    p [kind, rows.size, rows.map { _1[:shape] }.tally]
    p rows.reject { _1[:movement] == :unchanged }.map { _1.values_at(:shape, :after, :movement) }.tally
  end
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |io|
    io.puts JSON.generate(slots: pairs, full_roots: lists.first, withdrawn_roots: lists.last)
  end
end
